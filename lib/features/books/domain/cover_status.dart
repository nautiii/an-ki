import 'package:an_ki/features/books/domain/isbn.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/domain/volume_refresh.dart';

/// Ce que montre un tome sans couverture à la place de son image.
enum CoverStatus {
  /// Pas encore cherchée jusqu'au bout : la recherche viendra.
  searching,

  /// Cherchée, aucune source n'en a.
  missing,
}

/// Le repli de [volume] quand il n'a pas de couverture ; null quand il en a
/// une. En recherche : un tome en attente, ou un tome scanné jamais vérifié
/// jusqu'au bout (`coverCheckedAt`) que la prochaine passe redemandera.
/// Sinon introuvable, même si une relance est encore prévue : ce qui a été
/// cherché n'a rien donné.
CoverStatus? coverStatusOf(Volume volume) {
  if ((volume.imageUrl ?? '').isNotEmpty) return null;
  if (volume.lookup == LookupState.pending) return CoverStatus.searching;
  final refreshable =
      isBookIsbn(volume.isbn ?? '') &&
      isIncomplete(volume) &&
      volume.coverCheckedAt == null;
  return refreshable ? CoverStatus.searching : CoverStatus.missing;
}
