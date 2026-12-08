import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bnf_catalog.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/edition.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/shelf.dart';
import 'package:an_ki/features/books/providers/shelf_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lit à la BnF l'édition que chaque série collectionne ([editionsToCheck] :
/// la notice de son plus haut tome à ISBN) et la garde sur la série
/// (`edition`), pour que la recherche de ses tomes s'en tienne à cette
/// édition (« Éd. grimoire » de L'Atelier des Sorciers).
///
/// Une passe à l'ouverture de l'étagère, avant la vérification des sorties,
/// en silence : la première erreur de la BnF l'arrête, les échecs d'écriture
/// sont tus (rien n'a été demandé).
class SeriesEditionCheck extends Notifier<void> {
  /// Vrai pendant une passe.
  bool _running = false;

  /// Séries (id, ISBN lu) déjà lues par cette instance : une écriture
  /// refusée (hors ligne, règles) ne relance pas la lecture à chaque retour
  /// dans l'app ; un tome plus haut, si.
  final _read = <(String, String)>{};

  @override
  void build() {
    // Une autre session repart de zéro.
    ref.watch(currentUidProvider);
    _read.clear();
    ref
      ..listen(bookSeriesProvider, (_, _) {})
      ..listen(bookVolumesProvider, (_, _) {});
  }

  /// Lit l'édition des séries dues, une notice à la fois, et écrit ce qui a
  /// changé sans l'attendre. Une seule passe à la fois.
  Future<void> checkEditions() async {
    if (!ref.mounted) return;
    final uid = ref.read(currentUidProvider);
    if (uid == null || _running) return;
    _running = true;
    try {
      try {
        await (
          ref.read(bookSeriesProvider.future),
          ref.read(bookVolumesProvider.future),
        ).wait;
      } on Object {
        return;
      }
      if (!ref.mounted) return;
      final shelf = ref.read(shelfProvider).value;
      if (shelf == null) return;
      final due = editionsToCheck([
        for (final entry in shelf.entries)
          if (!_read.contains((entry.series.id, editionSourceOf(entry)))) entry,
      ]);
      final written = <String, SeriesEdition>{};
      final writes = <Future<bool>>[];
      for (final entry in due) {
        final isbn = editionSourceOf(entry)!;
        final BookMetadata? record;
        try {
          record = await ref.read(bnfCatalogProvider).fetchByIsbn(isbn);
        } on BookFailure {
          // Les éditions déjà écrites sont encore attendues (plus bas).
          break;
        }
        if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
        _read.add((entry.series.id, isbn));
        // L'étagère a pu bouger pendant la lecture (un tome plus haut, une
        // série fusionnée ou supprimée) : rien n'est écrit sur ce qui a
        // changé.
        final fresh = _entry(entry.series.id);
        if (fresh == null || editionSourceOf(fresh) != isbn) continue;
        final edition = editionRead(
          fresh.series,
          isbn,
          record,
          ref.read(clockProvider)(),
        );
        if (edition == fresh.series.edition) continue;
        written[entry.series.id] = edition;
        writes.add(
          _quietly(
            ref
                .read(bookshelfRepositoryProvider)
                .setSeriesEdition(uid, entry.series.id, edition),
          ),
        );
      }
      await _shown(written, writes);
    } finally {
      _running = false;
    }
  }

  /// Attend que l'étagère montre les éditions [written] (le cache Firestore
  /// les montre aussitôt, même hors ligne), [_showDelay] au plus, ou qu'une
  /// de leurs [writes] échoue : la vérification des sorties, qui suit,
  /// cherche alors dans ces éditions. Les écritures réussies ne sont pas
  /// attendues (le serveur ne répond pas hors ligne).
  Future<void> _shown(
    Map<String, SeriesEdition> written,
    List<Future<bool>> writes,
  ) async {
    if (written.isEmpty || !ref.mounted) return;
    bool shown(List<Series>? series) =>
        series != null &&
        written.entries.every(
          (expected) => series.any(
            (s) => s.id == expected.key && s.edition == expected.value,
          ),
        );
    final done = Completer<void>();
    for (final write in writes) {
      unawaited(
        write.then((ok) {
          if (!ok && !done.isCompleted) done.complete();
        }),
      );
    }
    final subscription = ref.listen(bookSeriesProvider, (_, next) {
      if (shown(next.value) && !done.isCompleted) done.complete();
    }, fireImmediately: true);
    try {
      await done.future.timeout(_showDelay, onTimeout: () {});
    } finally {
      subscription.close();
    }
  }

  ShelfEntry? _entry(String seriesId) => ref
      .read(shelfProvider)
      .value
      ?.entries
      .where((entry) => entry.series.id == seriesId)
      .firstOrNull;
}

/// Ce qu'attend au plus [SeriesEditionCheck] pour voir ses écritures.
const _showDelay = Duration(seconds: 2);

/// [write], ses échecs tus : vrai quand il réussit.
Future<bool> _quietly(Future<void> write) async {
  try {
    await write;
    return true;
  } on Object {
    // Une lecture que personne n'a demandée ne dérange pas.
    return false;
  }
}

final seriesEditionCheckProvider =
    NotifierProvider.autoDispose<SeriesEditionCheck, void>(
      SeriesEditionCheck.new,
    );
