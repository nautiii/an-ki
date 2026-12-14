import 'dart:typed_data';

import 'package:an_ki/features/books/widgets/cover_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/network_image_mock.dart';

Future<Uint8List?> _none(String _) async => null;
Future<Uint8List?> _png(String _) async => transparentPng;

void main() {
  test('two covers of the same address are the same image', () {
    expect(
      const CoverImage('https://a', _none),
      const CoverImage('https://a', _png),
    );
    expect(
      const CoverImage('https://a', _none).hashCode,
      const CoverImage('https://a', _png).hashCode,
    );
    expect(
      const CoverImage('https://a', _none),
      isNot(const CoverImage('https://b', _none)),
    );
  });

  testWidgets('decodes what the loader gives', (tester) async {
    await tester.runAsync(() async {
      final completer = precacheImage(
        const CoverImage('https://img/ok.png', _png),
        tester.binding.rootElement!,
      );
      await completer;
    });
    expect(
      PaintingBinding.instance.imageCache.containsKey(
        const CoverImage('https://img/ok.png', _png),
      ),
      isTrue,
    );
  });

  testWidgets('no image: the load fails and nothing stays in memory', (
    tester,
  ) async {
    Object? failure;
    await tester.runAsync(() async {
      await precacheImage(
        const CoverImage('https://img/none.png', _none),
        tester.binding.rootElement!,
        onError: (error, _) => failure = error,
      );
    });
    expect(failure, isA<StateError>());
    expect(
      PaintingBinding.instance.imageCache.containsKey(
        const CoverImage('https://img/none.png', _none),
      ),
      isFalse,
    );
  });
}
