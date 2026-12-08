import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/anilist_catalog.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/series_artwork.dart';
import 'package:an_ki/features/books/domain/series_key.dart';
import 'package:an_ki/features/books/providers/shelf_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Cherche chez AniList l'image des séries qui n'en ont pas
/// ([seriesToIllustrate]) et la garde sur la série (`artwork`), pour
/// qu'elle se lise hors ligne et ne soit plus redemandée (D15), avec le
/// dernier tome de l'œuvre quand elle est terminée ([lastVolumeOf]).
///
/// Une passe à l'ouverture de l'étagère, en silence : la première erreur de
/// réseau l'arrête, les échecs d'écriture sont tus (rien n'a été demandé).
class SeriesArtworkLookup extends Notifier<void> {
  /// Vrai pendant une passe.
  bool _running = false;

  /// Séries (id, nom) déjà cherchées par cette instance : une écriture
  /// refusée (hors ligne, règles) ne relance pas la recherche à chaque retour
  /// dans l'app ; un renommage, si.
  final _looked = <(String, String)>{};

  @override
  void build() {
    // Une autre session repart de zéro.
    ref.watch(currentUidProvider);
    _looked.clear();
    ref.listen(bookSeriesProvider, (_, _) {});
  }

  /// Cherche l'image des séries dues, une à la fois, et écrit la réponse
  /// sans l'attendre. Une seule passe à la fois.
  Future<void> illustrateMissing() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null || _running) return;
    _running = true;
    try {
      final List<Series> series;
      try {
        series = await ref.read(bookSeriesProvider.future);
      } on Object {
        return;
      }
      if (!ref.mounted) return;
      final now = ref.read(clockProvider)();
      final due = seriesToIllustrate([
        for (final one in series)
          if (!_looked.contains((one.id, one.name))) one,
      ], now);
      for (final one in due) {
        final List<ArtworkCandidate> candidates;
        try {
          candidates = await _search(uid, one);
        } on BookFailure {
          return;
        }
        if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
        // L'image trouvée est téléchargée avant d'être écrite : elle
        // s'affiche aussitôt. Réseau en échec : rien n'est écrit, la passe
        // s'arrête et la série sera recherchée à la prochaine. Une image
        // déjà trouvée ne change pas (la recherche ne demandait que la fin
        // de l'œuvre), même quand AniList en sert une autre.
        final previous = one.artwork?.url;
        var url = previous ?? matchArtwork(one, candidates);
        if (url != null && previous == null) {
          final kept = await ref.read(coverStoreProvider).fetch(url);
          if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
          if (kept == null) return;
          if (!kept) url = null;
        }
        // La série a pu être renommée, fusionnée ou supprimée pendant la
        // recherche : rien n'est écrit sur ce qui a changé.
        final fresh = ref
            .read(bookSeriesProvider)
            .value
            ?.where((s) => s.id == one.id)
            .firstOrNull;
        if (fresh == null || fresh.name != one.name) {
          _looked.add((one.id, one.name));
          continue;
        }
        // Une fusion lui a apporté des clés qui désignent une autre œuvre :
        // rien n'est écrit, elle est recherchée de nouveau à la passe
        // suivante.
        if (matchArtwork(fresh, candidates) != matchArtwork(one, candidates) ||
            lastVolumeOf(fresh, candidates) != lastVolumeOf(one, candidates)) {
          continue;
        }
        _looked.add((one.id, one.name));
        final artwork = SeriesArtwork(
          url: url,
          forName: fresh.name,
          checkedAt: now,
          lastVolume: lastVolumeOf(fresh, candidates),
          endChecked: true,
        );
        unawaited(
          _quietly(
            ref
                .read(bookshelfRepositoryProvider)
                .setSeriesArtwork(uid, one.id, artwork),
          ),
        );
      }
    } finally {
      _running = false;
    }
  }

  /// Ce qu'AniList propose pour [series] : sous son nom, puis sous ses
  /// anciens noms ([catalogNamesOf]) tant qu'aucune œuvre ne lui correspond
  /// ([matchArtwork]). Le premier échec remonte ([BookFailure]). Libéré, ou
  /// un autre compte : rien de plus ne part.
  Future<List<ArtworkCandidate>> _search(String uid, Series series) async {
    final catalog = ref.read(aniListCatalogProvider);
    var candidates = const <ArtworkCandidate>[];
    for (final name in catalogNamesOf(series)) {
      candidates = await catalog.searchManga(name);
      if (!ref.mounted ||
          ref.read(currentUidProvider) != uid ||
          matchArtwork(series, candidates) != null) {
        break;
      }
    }
    return candidates;
  }
}

/// [write], ses échecs ignorés.
Future<void> _quietly(Future<void> write) async {
  try {
    await write;
  } on Object {
    // Une recherche que personne n'a demandée ne dérange pas.
  }
}

final seriesArtworkLookupProvider =
    NotifierProvider.autoDispose<SeriesArtworkLookup, void>(
      SeriesArtworkLookup.new,
    );
