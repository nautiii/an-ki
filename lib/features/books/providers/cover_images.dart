import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lit l'image d'une couverture ; null quand il n'y en a pas (pas une image,
/// ou pas de réseau).
typedef CoverLoader = Future<Uint8List?> Function(String url);

/// Les couvertures que l'UI affiche passent par le cache du téléphone
/// ([CoverStore]) : téléchargées une fois, lues du disque ensuite.
final coverLoaderProvider = Provider<CoverLoader>(
  (ref) => ref.watch(coverStoreProvider).load,
);
