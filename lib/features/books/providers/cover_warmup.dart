import 'dart:async';

import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:an_ki/features/books/domain/cover_warmup.dart';
import 'package:an_ki/features/books/providers/shelf_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Prépare en fond les couvertures de l'étagère absentes du téléphone
/// ([coversToWarm]) : un cache vidé par Android, ou une image écrite par une
/// version d'avant sans être téléchargée, s'affiche aussitôt quand on la
/// regarde.
///
/// Une passe à l'ouverture de l'étagère, en silence, une image à la fois
/// derrière celles que l'écran attend ; [coverWarmupsPerOpening]
/// téléchargements au plus ; la première erreur de réseau l'arrête.
class CoverWarmup extends Notifier<void> {
  /// Vrai pendant une passe.
  bool _running = false;

  @override
  void build() {
    // Une autre session repart de zéro.
    ref
      ..watch(currentUidProvider)
      ..listen(bookSeriesProvider, (_, _) {})
      ..listen(bookVolumesProvider, (_, _) {});
  }

  /// Télécharge les couvertures qui manquent au téléphone, dans l'ordre de
  /// [coversToWarm]. Une seule passe à la fois.
  Future<void> warmCovers() async {
    // Libérée (page fermée pendant les passes d'avant) : rien.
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
      final covers = ref.read(coverStoreProvider);
      var downloads = 0;
      for (final url in coversToWarm(shelf)) {
        // Déjà là, ou connue pour ne pas être une image : rien à compter.
        if (covers.knownMissing(url) || await covers.has(url)) continue;
        if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
        if (downloads == coverWarmupsPerOpening) return;
        downloads++;
        // Réseau en échec : la suite échouerait aussi.
        if (await covers.fetch(url) == null) return;
        if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
      }
    } finally {
      _running = false;
    }
  }
}

final coverWarmupProvider = NotifierProvider.autoDispose<CoverWarmup, void>(
  CoverWarmup.new,
);
