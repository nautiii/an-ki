import 'package:an_ki/features/books/domain/isbn.dart';
import 'package:an_ki/features/books/domain/volume.dart';

/// Couvertures cherchées au plus par ouverture de l'étagère : Google Books
/// limite son quota, une grande étagère se complète en plusieurs ouvertures.
const volumeCoversPerOpening = 10;

/// Les tomes de [volumes] dont la couverture reste à chercher sur Google
/// Books par leur ISBN : trouvés, sans image, avec un ISBN-13, jamais
/// interrogés (`coverCheckedAt`). Les plus récemment ajoutés d'abord, au plus
/// [limit].
List<Volume> volumesToIllustrate(
  Iterable<Volume> volumes, {
  int limit = volumeCoversPerOpening,
}) {
  final due = [
    for (final volume in volumes)
      if (volume.lookup == LookupState.found &&
          (volume.imageUrl == null || volume.imageUrl!.isEmpty) &&
          volume.isbn != null &&
          isBookIsbn(volume.isbn!) &&
          volume.coverCheckedAt == null)
        volume,
  ]..sort((a, b) => b.addedAt.compareTo(a.addedAt));
  return due.take(limit).toList();
}
