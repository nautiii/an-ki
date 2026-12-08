import 'dart:async';

import 'package:an_ki/features/books/providers/cover_warmup.dart';
import 'package:an_ki/features/books/providers/release_check.dart';
import 'package:an_ki/features/books/providers/series_artwork.dart';
import 'package:an_ki/features/books/providers/series_edition.dart';
import 'package:an_ki/features/books/providers/shelf_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Complète les tomes scannés hors ligne quand une page de Livres s'ouvre, et
/// au retour dans l'app tant qu'elle est visible : la file, c'est Firestore
/// (`ShelfEditor.completePending`). Sans paquet de connectivité : hors ligne,
/// la première recherche échoue et la passe s'arrête sans rien marquer.
///
/// Plusieurs pages ouvertes l'une sur l'autre ne lancent qu'une passe :
/// l'éditeur n'en mène qu'une à la fois.
///
/// Avec [checkReleases] (l'étagère), il vérifie aussi, au même moment, le
/// prochain tome des séries dues (`ReleaseCheck.checkStale`) et cherche
/// l'image des séries qui n'en ont pas (`SeriesArtworkLookup`) ; la
/// complétion et cette vérification finies, il rattrape les tomes restés
/// incomplets (`ShelfEditor.refreshIncomplete`), puis prépare les couvertures
/// absentes du téléphone (`CoverWarmup`).
class PendingCompleter extends ConsumerStatefulWidget {
  const PendingCompleter({
    super.key,
    required this.child,
    this.checkReleases = false,
  });

  final Widget child;

  /// Vrai sur l'étagère : vérifier aussi les dates de sortie et les images.
  final bool checkReleases;

  @override
  ConsumerState<PendingCompleter> createState() => _PendingCompleterState();
}

class _PendingCompleterState extends ConsumerState<PendingCompleter> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Garde l'éditeur (autoDispose) en vie pendant la passe.
    ref.listenManual(shelfEditorProvider, (_, _) {});
    if (widget.checkReleases) {
      ref
        ..listenManual(releaseCheckProvider, (_, _) {})
        ..listenManual(seriesArtworkLookupProvider, (_, _) {})
        ..listenManual(seriesEditionCheckProvider, (_, _) {})
        ..listenManual(coverWarmupProvider, (_, _) {});
    }
    _lifecycle = AppLifecycleListener(
      onResume: () {
        // Un onglet caché (une autre branche affichée) ne compte pas.
        if (mounted && TickerMode.valuesOf(context).enabled) _complete();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _complete();
    });
  }

  void _complete() {
    final editor = ref.read(shelfEditorProvider.notifier);
    if (!widget.checkReleases) {
      unawaited(editor.completePending());
      return;
    }
    // L'édition des séries est lue d'abord : la complétion et la
    // vérification des sorties s'en tiennent à cette édition. Le rattrapage
    // suit ces deux passes : il ne double pas leurs recherches, et la BnF ne
    // reçoit pas tout à la fois. Une reprise pendant leur passe ne l'attend
    // pas (elles rendent la main aussitôt) : un chevauchement rare, borné à
    // une recherche à la fois chacune. Les couvertures se préparent en
    // dernier, avec ce que les passes ont écrit. Ailleurs (sans
    // [checkReleases]), la complétion s'en tient à l'édition déjà lue.
    final warmup = ref.read(coverWarmupProvider.notifier);
    final releases = ref.read(releaseCheckProvider.notifier);
    final editions = ref.read(seriesEditionCheckProvider.notifier);
    unawaited(
      _quietly(editions.checkEditions())
          .then((_) => (editor.completePending(), releases.checkStale()).wait)
          .then((_) => editor.refreshIncomplete())
          .then((_) => warmup.warmCovers()),
    );
    unawaited(
      ref.read(seriesArtworkLookupProvider.notifier).illustrateMissing(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// [pass], ses erreurs tues : une passe silencieuse n'arrête pas les
/// suivantes.
Future<void> _quietly(Future<void> pass) async {
  try {
    await pass;
  } on Object {
    // Rien n'a été demandé : rien à dire.
  }
}
