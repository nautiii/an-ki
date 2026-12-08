import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bnf_catalog.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:an_ki/features/books/data/decitre_covers.dart';
import 'package:an_ki/features/books/data/google_books_catalog.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/edition.dart';
import 'package:an_ki/features/books/domain/next_volume_status.dart';
import 'package:an_ki/features/books/domain/release_check.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/series_key.dart';
import 'package:an_ki/features/books/domain/shelf.dart';
import 'package:an_ki/features/books/providers/shelf_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Vérifie à la BnF, puis chez Google Books quand la BnF ne date pas le tome
/// ([needsGoogleCheck]), ce qu'on sait du prochain tome des séries (D14),
/// cherché sous le nom de la série puis sous ses anciens noms, avec son
/// édition à la BnF ([catalogQueriesOf]), tant que rien ne décrit ce tome, et
/// le garde sur la série (`next`), pour qu'il se lise hors ligne, avec la
/// couverture de ce tome ([coverCandidates] : BnF, Decitre, puis Google),
/// téléchargée dans le cache du téléphone.
///
/// - [checkStale] : à l'ouverture de l'étagère, en silence, les séries dues
///   ([entriesToCheck]) ; la première erreur de réseau arrête la passe.
/// - [checkSeries] : « tirer pour actualiser » sur une série ; l'état publie
///   `AsyncLoading`, puis `AsyncData` ou `AsyncError` ([BookFailure] pour la
///   recherche BnF, `ShelfFailure` pour l'écriture).
///
/// Google Books ne fait que compléter : son échec (quota, réseau) laisse ce
/// que dit la BnF s'écrire, sans erreur publiée.
///
/// Une série est revérifiée dès que son prochain numéro change (un tome
/// acheté fait passer au suivant) : une passe repart alors d'elle-même.
class ReleaseCheck extends AsyncNotifier<void> {
  /// Vrai pendant une passe de [checkStale].
  bool _checking = false;

  /// Vrai quand une passe a été demandée pendant une autre : elle en refait
  /// une à sa fin.
  bool _again = false;

  /// Séries déjà vérifiées par cette instance, avec le numéro cherché : une
  /// écriture refusée (hors ligne, règles) ne relance pas la recherche à
  /// chaque retour dans l'app, mais un numéro qui a bougé la rend due.
  final _checked = <(String, int)>{};

  @override
  FutureOr<void> build() {
    // Une autre session repart de zéro.
    ref.watch(currentUidProvider);
    _checked.clear();
    ref
      ..listen(bookSeriesProvider, (_, _) {})
      ..listen(bookVolumesProvider, (_, _) {})
      ..listen(shelfProvider, (previous, next) {
        final before = previous?.value;
        final after = next.value;
        if (before == null || after == null) return;
        final numbers = {
          for (final entry in before.entries)
            entry.series.id: upcomingVolumeNumber(entry),
        };
        final moved = after.entries.any(
          (entry) =>
              numbers.containsKey(entry.series.id) &&
              numbers[entry.series.id] != upcomingVolumeNumber(entry),
        );
        if (moved) unawaited(checkStale());
      });
  }

  /// Vérifie les séries dues, une recherche à la fois, et écrit ce qui a
  /// changé sans l'attendre. Une seule passe à la fois (un appel pendant une
  /// passe en demande une autre à sa fin) ; une étagère illisible, ou la
  /// première erreur d'un catalogue, l'arrête sans rien écrire de plus. Les
  /// échecs d'écriture sont tus : rien n'a été demandé.
  Future<void> checkStale() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    if (_checking) {
      _again = true;
      return;
    }
    _checking = true;
    try {
      do {
        _again = false;
        if (!await _pass(uid)) break;
      } while (_again && ref.mounted && ref.read(currentUidProvider) == uid);
    } finally {
      _checking = false;
    }
  }

  /// Une passe de [checkStale] ; faux quand elle s'est arrêtée (étagère
  /// illisible, erreur de catalogue, notifier libéré, autre compte).
  Future<bool> _pass(String uid) async {
    try {
      await (
        ref.read(bookSeriesProvider.future),
        ref.read(bookVolumesProvider.future),
      ).wait;
    } on Object {
      return false;
    }
    if (!ref.mounted) return false;
    final shelf = ref.read(shelfProvider).value;
    if (shelf == null) return false;
    final now = ref.read(clockProvider)();
    // Google en échec (quota, souvent) n'est plus interrogé de la passe.
    var googleDown = false;
    final due = entriesToCheck([
      for (final entry in shelf.entries)
        if (!_isChecked(entry)) entry,
    ], now);
    for (final entry in due) {
      final number = upcomingVolumeNumber(entry);
      if (number == null) continue;
      final key = (entry.series.id, number);
      final List<BookMetadata> records;
      try {
        records = await _searchBnf(uid, entry, number);
      } on BookFailure {
        return false;
      }
      if (!ref.mounted || ref.read(currentUidProvider) != uid) return false;
      final googleNeeded = needsGoogleCheck(entry, number, records, now);
      List<BookMetadata>? google;
      if (googleNeeded && !googleDown) {
        google = await _searchGoogle(uid, entry, number);
        googleDown = google == null;
        if (!ref.mounted || ref.read(currentUidProvider) != uid) {
          return false;
        }
      }
      final cover = await _coverOf(entry, number, records, google);
      if (!ref.mounted || ref.read(currentUidProvider) != uid) return false;
      // L'étagère a pu bouger pendant la recherche (une date saisie, un
      // tome scanné, une série fusionnée ou supprimée) : rien n'est écrit
      // sur ce qui a changé.
      final fresh = _entry(entry.series.id);
      if (fresh == null ||
          upcomingVolumeNumber(fresh) != number ||
          fresh.series.next != entry.series.next) {
        _checked.add(key);
        continue;
      }
      final info = checkedRelease(fresh, number, records, now, google: google);
      // Google n'a pu répondre : une réponse sans date n'est pas écrite,
      // elle repousserait d'une semaine ce que Google aurait pu dire. La
      // série sera revue à la prochaine passe.
      if (googleNeeded &&
          google == null &&
          (info == null ||
              (info.date == null && info.status != ReleaseStatus.released))) {
        continue;
      }
      final covered = coveredRelease(fresh, number, info, cover.url, now);
      // Rien de neuf sur un tome paru, dont la couverture n'a pu être
      // vérifiée (réseau) : rien n'est écrit, il ne serait plus revérifié.
      // La série sera revue à la prochaine passe.
      if (!cover.settled &&
          covered != null &&
          awaitsCover(fresh, number, covered, now)) {
        continue;
      }
      _checked.add(key);
      if (covered != null) {
        unawaited(_quietly(_write(uid, entry.series.id, covered)));
      }
    }
    return true;
  }

  bool _isChecked(ShelfEntry entry) {
    final number = upcomingVolumeNumber(entry);
    return number != null && _checked.contains((entry.series.id, number));
  }

  /// Vérifie la série [seriesId] tout de suite, qu'elle soit due ou non
  /// ([checkedRelease] : une notice datée au jour ou au mois remplace même
  /// une date saisie). Rien pour une série inconnue ou close.
  Future<void> checkSeries(String seriesId) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null || state.isLoading) return;
    final entry = _entry(seriesId);
    final number = entry == null ? null : upcomingVolumeNumber(entry);
    if (entry == null || number == null) return;
    state = const AsyncLoading();
    final List<BookMetadata> records;
    try {
      records = await _searchBnf(uid, entry, number);
    } on BookFailure catch (failure, stack) {
      if (ref.mounted) state = AsyncError(failure, stack);
      return;
    }
    if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
    final now = ref.read(clockProvider)();
    final google = needsGoogleCheck(entry, number, records, now)
        ? await _searchGoogle(uid, entry, number)
        : null;
    if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
    final cover = await _coverOf(entry, number, records, google);
    if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
    // L'étagère a pu bouger pendant la recherche (un tome scanné).
    final fresh = _entry(seriesId);
    if (fresh == null || upcomingVolumeNumber(fresh) != number) {
      state = const AsyncData(null);
      return;
    }
    _checked.add((seriesId, number));
    state = const AsyncData(null);
    final info = coveredRelease(
      fresh,
      number,
      checkedRelease(fresh, number, records, now, google: google),
      cover.url,
      now,
    );
    // Même garde que [checkStale] : la vérification de plus reste due.
    if (info != null &&
        (cover.settled || !awaitsCover(fresh, number, info, now))) {
      // Pas attendue : hors ligne, l'écriture ne se résout qu'au retour du
      // réseau. Un refus s'affiche quand il arrive.
      unawaited(
        _write(uid, seriesId, info).then<void>(
          (_) {},
          onError: (Object error, StackTrace stack) {
            if (ref.mounted) state = AsyncError(error, stack);
          },
        ),
      );
    }
  }

  ShelfEntry? _entry(String seriesId) => ref
      .read(shelfProvider)
      .value
      ?.entries
      .where((entry) => entry.series.id == seriesId)
      .firstOrNull;

  /// La couverture du tome [number] de [entry], la première servie de
  /// [coverCandidates], téléchargée dans le cache du téléphone.
  Future<({String? url, bool settled})> _coverOf(
    ShelfEntry entry,
    int number,
    List<BookMetadata> records,
    List<BookMetadata>? google,
  ) => firstCover(
    ref.read(coverStoreProvider),
    coverCandidates(
      entry,
      number,
      records,
      google: google,
      shopCoverOf: decitreCoverUrl,
    ),
  );

  /// Les notices BnF du tome [number] de [entry] : sous le nom de la
  /// série, puis sous ses anciens noms, suivis de son édition
  /// ([catalogQueriesOf]), tant qu'aucune ne décrit ce tome
  /// ([mentionsVolume]), de son édition. Le premier échec remonte
  /// ([BookFailure]). Libéré, ou un autre compte : rien de plus ne part.
  Future<List<BookMetadata>> _searchBnf(
    String uid,
    ShelfEntry entry,
    int number,
  ) async {
    final catalog = ref.read(bnfCatalogProvider);
    var records = const <BookMetadata>[];
    for (final query in catalogQueriesOf(entry.series)) {
      records = await catalog.searchVolume(query, number);
      if (_left(uid) || mentionsVolume(entry, number, records)) break;
    }
    return records;
  }

  /// Vrai quand ce notifier est libéré ou que [uid] n'est plus le compte.
  bool _left(String uid) => !ref.mounted || ref.read(currentUidProvider) != uid;

  /// Volumes de Google Books pour ce tome, cherchés comme [_searchBnf] ;
  /// null quand Google n'a pu répondre (quota, réseau, réponse illisible).
  Future<List<BookMetadata>?> _searchGoogle(
    String uid,
    ShelfEntry entry,
    int number,
  ) async {
    final catalog = ref.read(googleBooksCatalogProvider);
    var volumes = const <BookMetadata>[];
    try {
      for (final name in catalogNamesOf(entry.series)) {
        volumes = await catalog.searchVolume(name, number);
        if (_left(uid) || mentionsVolume(entry, number, volumes)) break;
      }
    } on BookFailure {
      return null;
    }
    return volumes;
  }

  Future<void> _write(String uid, String seriesId, NextVolumeInfo info) =>
      ref.read(bookshelfRepositoryProvider).setNextVolume(uid, seriesId, info);
}

/// [write], ses échecs ignorés.
Future<void> _quietly(Future<void> write) async {
  try {
    await write;
  } on Object {
    // Une vérification que personne n'a demandée ne dérange pas.
  }
}

final releaseCheckProvider =
    AsyncNotifierProvider.autoDispose<ReleaseCheck, void>(ReleaseCheck.new);
