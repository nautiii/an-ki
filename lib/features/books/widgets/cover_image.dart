import 'dart:ui' as ui;

import 'package:an_ki/features/books/providers/cover_images.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// L'image d'une couverture, lue par un [CoverLoader] (le cache du
/// téléphone) plutôt que par `NetworkImage`, qui retélécharge tout à chaque
/// lancement.
///
/// Deux [CoverImage] de même adresse sont la même image pour le cache
/// mémoire de Flutter. Sans image (adresse morte, hors ligne sans copie),
/// le chargement échoue : l'`errorBuilder` de l'`Image` prend le relais.
@immutable
class CoverImage extends ImageProvider<CoverImage> {
  const CoverImage(this.url, this._load);

  final String url;
  final CoverLoader _load;

  @override
  Future<CoverImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<CoverImage>(this);

  @override
  ImageStreamCompleter loadImage(CoverImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(
        codec: _codec(decode),
        scale: 1,
        debugLabel: url,
        informationCollector: () => [DiagnosticsProperty('URL', url)],
      );

  Future<ui.Codec> _codec(ImageDecoderCallback decode) async {
    final bytes = await _load(url);
    if (bytes == null || bytes.isEmpty) {
      // Pas d'image : l'échec est retiré du cache mémoire, l'adresse sera
      // redemandée à son prochain affichage.
      PaintingBinding.instance.imageCache.evict(this);
      throw StateError('No cover at $url');
    }
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) => other is CoverImage && other.url == url;

  @override
  int get hashCode => url.hashCode;

  @override
  String toString() => 'CoverImage("$url")';
}
