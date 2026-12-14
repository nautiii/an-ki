import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:an_ki/features/books/domain/cover_status.dart';
import 'package:an_ki/features/books/providers/cover_images.dart';
import 'package:an_ki/features/books/widgets/series_cover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/network_image_mock.dart';
import '../../../support/test_harness.dart';

void main() {
  group('SeriesCover', () {
    testWidgets('shows the initials without an image', (tester) async {
      await tester.pumpHarness(const SeriesCover(name: 'One Piece'));

      expect(find.text('OP'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    for (final (status, icon) in [
      (CoverStatus.searching, Icons.image_search_rounded),
      (CoverStatus.missing, Icons.hide_image_rounded),
    ]) {
      for (final width in [40.0, 120.0]) {
        testWidgets('a volume without cover shows ${status.name} at $width', (
          tester,
        ) async {
          await tester.pumpHarness(
            Center(
              child: SeriesCover(
                name: 'One Piece',
                width: width,
                placeholder: status,
              ),
            ),
          );

          expect(find.byIcon(icon), findsOneWidget);
          // Ni initiales ni nom de série : c'est un tome qui attend son image.
          expect(find.text('OP'), findsNothing);
          expect(find.text('One Piece'), findsNothing);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('with an image, the placeholder is never drawn', (
      tester,
    ) async {
      await mockNetworkImages(() async {
        await tester.pumpHarness(
          const SeriesCover(
            name: 'One Piece',
            imageUrl: 'https://img/op.jpg',
            placeholder: CoverStatus.missing,
          ),
        );
      });

      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('an empty image address counts as no image', (tester) async {
      await tester.pumpHarness(
        const SeriesCover(name: 'Blacksad', imageUrl: ''),
      );

      expect(find.text('B'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('a name without a letter shows a book', (tester) async {
      await tester.pumpHarness(const SeriesCover(name: '   '));

      expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);
    });

    testWidgets('keeps the initials while the image loads, then shows it', (
      tester,
    ) async {
      await mockNetworkImages(() async {
        await tester.pumpHarness(
          const SeriesCover(name: 'One Piece', imageUrl: 'https://img/op.jpg'),
        );

        // Avant la première image : le repli.
        expect(find.text('OP'), findsOneWidget);

        await tester.pumpAndSettle();
        expect(find.byType(Image), findsOneWidget);
      });
    });

    testWidgets('falls back on the initials when the image fails', (
      tester,
    ) async {
      await mockNetworkImages(statusCode: 404, () async {
        await tester.pumpHarness(
          const SeriesCover(
            name: 'One Piece',
            imageUrl: 'https://img/broken.jpg',
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('OP'), findsOneWidget);
      });
    });

    testWidgets('reads the image through the phone cache, once', (
      tester,
    ) async {
      final asked = <String>[];
      await tester.pumpHarness(
        const Column(
          children: [
            SeriesCover(name: 'One Piece', imageUrl: 'https://img/cached.jpg'),
            SeriesCover(name: 'One Piece', imageUrl: 'https://img/cached.jpg'),
          ],
        ),
        overrides: [
          coverLoaderProvider.overrideWithValue((url) async {
            asked.add(url);
            return transparentPng;
          }),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsNWidgets(2));
      // Deux couvertures de même adresse : une seule lecture du cache.
      expect(asked, ['https://img/cached.jpg']);
    });

    testWidgets('another cover: the previous one stays until it is ready', (
      tester,
    ) async {
      final later = Completer<Uint8List?>();
      final url = ValueNotifier('https://img/a.jpg');
      addTearDown(url.dispose);
      await tester.pumpHarness(
        ValueListenableBuilder<String>(
          valueListenable: url,
          builder: (_, current, _) =>
              SeriesCover(name: 'One Piece', imageUrl: current),
        ),
        overrides: [
          coverLoaderProvider.overrideWithValue(
            (asked) => asked.endsWith('a.jpg')
                ? Future.value(transparentPng)
                : later.future,
          ),
        ],
      );
      // Le décodage se fait hors de l'horloge du test.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      ui.Image? painted() =>
          tester.widget<RawImage>(find.byType(RawImage)).image;
      final first = painted();
      expect(first, isNotNull);

      url.value = 'https://img/b.jpg';
      await tester.pump();

      // La nouvelle n'est pas là : l'ancienne reste, pas les initiales seules.
      expect(painted(), same(first));
      later.complete(null);
    });

    testWidgets('another series: never the previous series cover', (
      tester,
    ) async {
      final later = Completer<Uint8List?>();
      final cover = ValueNotifier(('One Piece', 'https://img/a.jpg'));
      addTearDown(cover.dispose);
      await tester.pumpHarness(
        ValueListenableBuilder<(String, String)>(
          valueListenable: cover,
          builder: (_, current, _) =>
              SeriesCover(name: current.$1, imageUrl: current.$2),
        ),
        overrides: [
          coverLoaderProvider.overrideWithValue(
            (asked) => asked.endsWith('a.jpg')
                ? Future.value(transparentPng)
                : later.future,
          ),
        ],
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      ui.Image? painted() =>
          tester.widget<RawImage>(find.byType(RawImage)).image;
      expect(painted(), isNotNull);

      // Une ligne de liste filtrée qui passe à une autre série.
      cover.value = ('Tokyo Ghoul', 'https://img/b.jpg');
      await tester.pump();

      // La couverture de One Piece ne reste pas : la jaquette de Tokyo Ghoul.
      expect(painted(), isNull);
      expect(find.text('TG'), findsOneWidget);
      later.complete(null);
    });

    testWidgets('no copy and no network: the initials stay', (tester) async {
      await tester.pumpHarness(
        const SeriesCover(name: 'One Piece', imageUrl: 'https://img/none.jpg'),
        overrides: [coverLoaderProvider.overrideWithValue((_) async => null)],
      );
      await tester.pumpAndSettle();

      expect(find.text('OP'), findsOneWidget);
    });

    testWidgets('is a 2:3 cover of the asked width', (tester) async {
      await tester.pumpHarness(const SeriesCover(name: 'One Piece', width: 96));

      expect(tester.getSize(find.byType(SeriesCover)), const Size(96, 144));
    });

    testWidgets('a large cover without an image carries the name', (
      tester,
    ) async {
      await tester.pumpHarness(const SeriesCover(name: 'Blacksad', width: 140));

      // Une jaquette : le nom composé, pas les initiales.
      expect(find.text('Blacksad'), findsOneWidget);
      expect(find.text('B'), findsNothing);
    });

    testWidgets('a large cover without a name shows a book', (tester) async {
      // Un tome inconnu des catalogues n'a pas de titre : pas d'aplat vide.
      await tester.pumpHarness(const SeriesCover(name: '', width: 120));

      expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);
    });

    testWidgets('on a tonal container, the fallback takes the canvas', (
      tester,
    ) async {
      await tester.pumpHarness(
        const SeriesCover(name: 'Blacksad', width: 40, onTonal: true),
      );

      final context = tester.element(find.byType(SeriesCover));
      final box = tester.widget<ColoredBox>(
        find
            .descendant(
              of: find.byType(SeriesCover),
              matching: find.byType(ColoredBox),
            )
            .first,
      );
      expect(box.color, Theme.of(context).colorScheme.surface);
    });

    testWidgets('is left out of the semantics tree', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpHarness(const SeriesCover(name: 'One Piece'));

      expect(find.bySemanticsLabel('OP'), findsNothing);
      semantics.dispose();
    });
  });
}
