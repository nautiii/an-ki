import 'package:an_ki/features/books/domain/next_volume_status.dart';
import 'package:an_ki/features/books/domain/shelf.dart';
import 'package:an_ki/features/books/domain/shelf_search.dart';

/// Couvertures téléchargées au plus à chaque ouverture de l'étagère pour la
/// préparer (celles déjà sur le téléphone ne comptent pas) : la BnF les sert
/// une à une et a déjà refusé des rafales (D15).
const coverWarmupsPerOpening = 20;

/// Les images que l'étagère et ses pages affichent, dans l'ordre où les
/// préparer et sans doublon : l'image de chaque série (de A à Z, comme
/// l'étagère), puis la couverture de leur prochain tome, puis celles de leurs
/// tomes (du plus haut numéro au plus bas), puis celles des tomes à classer.
List<String> coversToWarm(Shelf shelf) {
  final entries = searchShelf(shelf.entries, '');
  final urls = <String?>{
    for (final entry in entries) entry.coverUrl,
    for (final entry in entries) nextVolumeCoverUrl(entry),
    for (final entry in entries)
      for (final volume in entry.volumes.reversed) volume.imageUrl,
    for (final volume in shelf.unclassified) volume.imageUrl,
  };
  return [
    for (final url in urls)
      if (url != null && url.isNotEmpty) url,
  ];
}
