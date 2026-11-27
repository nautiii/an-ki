import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/data/google_books_catalog.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/domain/volume_cover.dart';
import 'package:an_ki/features/books/providers/shelf_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Cherche sur Google Books, par ISBN, la couverture des tomes que la BnF a
/// complétés sans image ([volumesToIllustrate]) et la garde sur le tome
/// (`imageUrl`, `coverCheckedAt`), pour qu'elle se lise hors ligne et ne soit
/// plus redemandée.
///
/// Une passe à l'ouverture de l'étagère, en silence : la première erreur de
/// réseau l'arrête sans rien écrire (reprise à l'ouverture suivante), les
/// échecs d'écriture sont tus.
class VolumeCoverLookup extends Notifier<void> {
  /// Vrai pendant une passe.
  bool _running = false;

  /// Tomes déjà cherchés par cette instance : une écriture refusée (hors
  /// ligne, règles) ne relance pas la recherche à chaque retour dans l'app.
  final _looked = <String>{};

  @override
  void build() {
    // Une autre session repart de zéro.
    ref.watch(currentUidProvider);
    _looked.clear();
    ref.listen(bookVolumesProvider, (_, _) {});
  }

  /// Cherche la couverture des tomes dus, un à la fois, et écrit la réponse
  /// sans l'attendre. Une seule passe à la fois.
  Future<void> illustrateMissing() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null || _running) return;
    _running = true;
    try {
      final List<Volume> volumes;
      try {
        volumes = await ref.read(bookVolumesProvider.future);
      } on Object {
        return;
      }
      if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
      final due = volumesToIllustrate([
        for (final volume in volumes)
          if (!_looked.contains(volume.id)) volume,
      ]);
      for (final volume in due) {
        final BookMetadata? record;
        try {
          record = await ref
              .read(googleBooksCatalogProvider)
              .fetchByIsbn(volume.isbn!);
        } on BookFailure {
          return;
        }
        if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
        _looked.add(volume.id);
        // Le tome a pu être retiré ou recevoir une image pendant la
        // recherche : rien n'est écrit sur ce qui a changé.
        final fresh = ref
            .read(bookVolumesProvider)
            .value
            ?.where((v) => v.id == volume.id)
            .firstOrNull;
        if (fresh == null ||
            (fresh.imageUrl != null && fresh.imageUrl!.isNotEmpty)) {
          continue;
        }
        final url = record?.imageUrl;
        final now = ref.read(clockProvider)();
        unawaited(
          _quietly(
            () => ref
                .read(bookshelfRepositoryProvider)
                .setVolumeCover(
                  uid,
                  volume.id,
                  imageUrl: url == null || url.isEmpty ? null : url,
                  checkedAt: now,
                ),
          ),
        );
      }
    } finally {
      _running = false;
    }
  }
}

/// [write], ses échecs ignorés.
Future<void> _quietly(Future<void> Function() write) async {
  try {
    await write();
  } on Object {
    // Une recherche que personne n'a demandée ne dérange pas.
  }
}

final volumeCoverLookupProvider =
    NotifierProvider.autoDispose<VolumeCoverLookup, void>(
      VolumeCoverLookup.new,
    );
