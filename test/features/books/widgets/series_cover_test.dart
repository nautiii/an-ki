import 'package:an_ki/features/books/providers/cover_images.dart';
import 'package:an_ki/features/books/widgets/series_cover.dart';
import 'package:flutter/material.dart';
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

    testWidgets('on lotus, the fallback takes the canvas', (tester) async {
      await tester.pumpHarness(
        const SeriesCover(name: 'Blacksad', width: 40, onLotus: true),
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
