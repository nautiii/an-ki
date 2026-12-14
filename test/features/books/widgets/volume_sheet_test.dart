import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/domain/cover_status.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/providers/shelf_providers.dart';
import 'package:an_ki/features/books/providers/volume_lookup.dart';
import 'package:an_ki/features/books/widgets/classify_sheet.dart';
import 'package:an_ki/features/books/widgets/series_cover.dart';
import 'package:an_ki/features/books/widgets/shelf_undo.dart';
import 'package:an_ki/features/books/widgets/volume_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';
import '../../../support/haptics.dart';
import '../../../support/test_harness.dart';

const _series = Series(
  id: 's1',
  name: 'One Piece',
  keys: ['one piece'],
  complete: false,
);

Volume _volume({
  String id = 'v1',
  String? seriesId = 's1',
  int? number = 4,
  String title = 'Romance Dawn',
  LookupState lookup = LookupState.found,
  String? publishedDate = '2013-06-28',
  String? imageUrl,
}) => Volume(
  id: id,
  seriesId: seriesId,
  number: number,
  isbn: '9782344059562',
  title: title,
  authors: const ['Eiichirō Oda'],
  publishedDate: publishedDate,
  imageUrl: imageUrl,
  lookup: lookup,
  addedAt: DateTime(2026, 11, 9),
);

void main() {
  late RecordingBookshelfRepository repository;

  Future<void> openSheet(
    WidgetTester tester,
    RecordingBookshelfRepository repo, {
    String volumeId = 'v1',
    Size? phone,
  }) async {
    repository = repo;
    await tester.pumpHarness(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => VolumeSheet.show(context, volumeId),
          child: const Text('Ouvrir'),
        ),
      ),
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(repo),
        currentUidProvider.overrideWithValue('fake-uid'),
        // Les tomes ajoutés se cherchent ensuite : aucun catalogue réel.
        volumeLookupProvider.overrideWithValue(RecordingVolumeLookup()),
      ],
    );
    // Après le harnais, qui pose son propre écran de 800 × 1200.
    if (phone != null) {
      tester.view
        ..physicalSize = phone
        ..devicePixelRatio = 1;
    }
    await tester.pump();
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
  }

  /// Les séries masquées le temps de « Annuler ».
  Set<String> hiddenSeries(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.text('Ouvrir')))
          .read(pendingSeriesRemovalsProvider);

  /// Laisse la snackbar se fermer d'elle-même, puis les écritures partir.
  Future<void> letUndoExpire(WidgetTester tester) async {
    await tester.pump(shelfUndoDelay + const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the details of a classified volume', (tester) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_volume()],
      ),
    );

    expect(find.text('Romance Dawn'), findsOneWidget);
    expect(find.text('One Piece · tome 4'), findsOneWidget);
    expect(find.text('Eiichirō Oda'), findsOneWidget);
    expect(find.text('Paru le 28 juin 2013'), findsOneWidget);
    expect(find.text('ISBN 9782344059562'), findsOneWidget);
    expect(find.text('Infos à compléter'), findsNothing);
    expect(find.text('Inconnu des catalogues'), findsNothing);
    expect(find.text('Changer de série ou de numéro'), findsOneWidget);
    expect(find.text('Classer'), findsNothing);
  });

  group('cover', () {
    final illustrated = Series(
      id: 's1',
      name: 'One Piece',
      keys: const ['one piece'],
      complete: false,
      artwork: SeriesArtwork(
        url: 'https://anilist/op.jpg',
        forName: 'One Piece',
        checkedAt: DateTime(2026, 11, 9),
      ),
    );

    String? shownImage(WidgetTester tester) =>
        tester.widget<SeriesCover>(find.byType(SeriesCover)).imageUrl;

    testWidgets('the volume shows its own cover, large', (tester) async {
      await openSheet(
        tester,
        RecordingBookshelfRepository(
          series: [illustrated],
          volumes: [_volume(imageUrl: 'https://bnf/v1.jpg')],
        ),
      );

      expect(shownImage(tester), 'https://bnf/v1.jpg');
      expect(tester.getSize(find.byType(SeriesCover)), const Size(120, 180));
    });

    testWidgets('without its own, the jacket, never the series image', (
      tester,
    ) async {
      await openSheet(
        tester,
        RecordingBookshelfRepository(
          series: [illustrated],
          volumes: [_volume()],
        ),
      );

      expect(shownImage(tester), isNull);
    });

    testWidgets('a cover not searched yet shows the searching placeholder', (
      tester,
    ) async {
      await openSheet(
        tester,
        RecordingBookshelfRepository(
          series: [illustrated],
          volumes: [_volume(lookup: LookupState.pending)],
        ),
      );

      expect(
        tester.widget<SeriesCover>(find.byType(SeriesCover)).placeholder,
        CoverStatus.searching,
      );
      expect(find.byIcon(Icons.image_search_rounded), findsOneWidget);
    });

    testWidgets('an empty cover address counts as none', (tester) async {
      await openSheet(
        tester,
        RecordingBookshelfRepository(
          series: [illustrated],
          volumes: [_volume(imageUrl: '')],
        ),
      );

      expect(
        find.descendant(
          of: find.byType(SeriesCover),
          matching: find.byType(Image),
        ),
        findsNothing,
      );
    });

    testWidgets('never the cover of another volume', (tester) async {
      // La série n'a pas d'image : la jaquette, pas la couverture du tome 5.
      await openSheet(
        tester,
        RecordingBookshelfRepository(
          series: const [_series],
          volumes: [
            _volume(),
            _volume(id: 'v2', number: 5, imageUrl: 'https://bnf/v2.jpg'),
          ],
        ),
      );

      final cover = tester.widget<SeriesCover>(find.byType(SeriesCover));
      expect(cover.imageUrl, isNull);
      expect(cover.name, 'One Piece');
    });

    testWidgets('a volume to sort without cover keeps the jacket', (
      tester,
    ) async {
      await openSheet(
        tester,
        RecordingBookshelfRepository(
          series: [illustrated],
          volumes: [_volume(seriesId: null, number: null)],
        ),
      );

      final cover = tester.widget<SeriesCover>(find.byType(SeriesCover));
      expect(cover.imageUrl, isNull);
      expect(cover.name, 'Romance Dawn');
    });
  });

  testWidgets('reads the series and the title as one heading', (tester) async {
    // Libéré en fin de test, pas par addTearDown : il passe après la
    // vérification des poignées ouvertes.
    final semantics = tester.ensureSemantics();
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_volume()],
      ),
    );

    expect(
      tester.getSemantics(
        find.bySemanticsLabel('One Piece · tome 4\nRomance Dawn'),
      ),
      isSemantics(isHeader: true),
    );
    semantics.dispose();
  });

  testWidgets('meets the tap target and label guidelines', (tester) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [
          _volume(),
          _volume(id: 'v0', number: 1),
        ],
      ),
    );

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });

  testWidgets('a volume to sort meets the guidelines too', (tester) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        volumes: [_volume(seriesId: null, number: null)],
      ),
    );

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });

  testWidgets('holds at 200 % text on a small phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_volume(lookup: LookupState.pending)],
      ),
      phone: const Size(360, 640),
    );

    expect(tester.takeException(), isNull);
    // Trop long pour l'écran : il faut faire défiler la feuille.
    expect(find.text('Retirer de la collection').hitTestable(), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Retirer de la collection'),
      100,
      scrollable: find.descendant(
        of: find.byType(VolumeSheet),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Retirer de la collection'), findsOneWidget);
  });

  testWidgets('at 200 % text, the cover sits above the title', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_volume()],
      ),
      phone: const Size(360, 640),
    );

    // Le titre prend toute la largeur au lieu des 176 dp laissés à côté.
    final cover = tester.getRect(find.byType(SeriesCover));
    final title = tester.getRect(find.text('Romance Dawn'));
    expect(title.top, greaterThanOrEqualTo(cover.bottom));
    expect(title.left, cover.left);
  });

  testWidgets('at normal size, the title sits beside the cover', (
    tester,
  ) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_volume()],
      ),
      phone: const Size(360, 640),
    );

    final cover = tester.getRect(find.byType(SeriesCover));
    final title = tester.getRect(find.text('Romance Dawn'));
    expect(title.left, greaterThan(cover.right));
    expect(title.top, lessThan(cover.bottom));
  });

  testWidgets('adds the previous volumes, then « Annuler »', (tester) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_volume()],
      ),
    );
    final haptics = recordHaptics(tester);

    await tester.tap(find.text("J'ai aussi les tomes 1 à 3"));
    await tester.pumpAndSettle();

    // La feuille se ferme ; la série a ses tomes aussitôt.
    expect(find.byType(VolumeSheet), findsNothing);
    expect(find.text('3 tomes ajoutés · infos en cours'), findsOneWidget);
    expect(
      repository.volumes.map((v) => v.number),
      unorderedEquals([1, 2, 3, 4]),
    );
    expect(haptics, ['HapticFeedbackType.lightImpact']);

    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    expect(repository.volumes.map((v) => v.id), ['v1']);
  });

  testWidgets('a single missing volume is named', (tester) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [
          _volume(),
          _volume(id: 'v2', number: 1),
          _volume(id: 'v3', number: 3),
        ],
      ),
    );

    expect(find.text("J'ai aussi le tome 2"), findsOneWidget);
  });

  testWidgets('no offer for volume 1 nor a volume to sort', (tester) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [
          _volume(number: 1),
          _volume(id: 'loose', seriesId: null, number: null),
        ],
      ),
    );
    expect(find.textContaining("J'ai aussi"), findsNothing);
  });

  testWidgets('says when the catalogues are still to be asked', (tester) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_volume(lookup: LookupState.pending, title: '')],
      ),
    );

    expect(find.text('Infos à compléter'), findsOneWidget);
    // Sans titre, le tome numéroté se présente par son numéro.
    expect(find.text('Tome 4'), findsOneWidget);
  });

  testWidgets('says when no catalogue knows the book', (tester) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        volumes: [
          _volume(
            seriesId: null,
            number: null,
            lookup: LookupState.notFound,
            publishedDate: null,
          ),
        ],
      ),
    );

    expect(find.text('Inconnu des catalogues'), findsOneWidget);
    expect(find.textContaining('Paru'), findsNothing);
  });

  testWidgets('an unclassified volume offers "Classer"', (tester) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_volume(seriesId: null, number: null)],
      ),
    );

    expect(find.text('Classer'), findsOneWidget);
    expect(find.text('Changer de série ou de numéro'), findsNothing);

    await tester.tap(find.text('Classer'));
    await tester.pumpAndSettle();

    expect(find.byType(ClassifySheet), findsOneWidget);
  });

  testWidgets('removing hides the volume at once, then writes', (tester) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_volume()],
      ),
    );
    final haptics = recordHaptics(tester);

    await tester.tap(find.text('Retirer de la collection'));
    await tester.pumpAndSettle();

    // Retiré tout de suite : feuille fermée, mais encore rattrapable.
    expect(find.byType(VolumeSheet), findsNothing);
    expect(find.text('Romance Dawn retiré de la collection'), findsOneWidget);
    expect(find.text('Annuler'), findsOneWidget);
    expect(repository.volumes, hasLength(1));
    expect(haptics, ['HapticFeedbackType.mediumImpact']);
    // Son dernier tome : la série part avec lui, masquée dès maintenant.
    expect(hiddenSeries(tester), {'s1'});

    await letUndoExpire(tester);

    expect(repository.volumes, isEmpty);
    expect(repository.series, isEmpty);
  });

  testWidgets('"Annuler" keeps the volume', (tester) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_volume()],
      ),
    );

    await tester.tap(find.text('Retirer de la collection'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler'));
    await letUndoExpire(tester);

    expect(repository.volumes.single.id, 'v1');
    expect(repository.series, hasLength(1));
    expect(hiddenSeries(tester), isEmpty);
  });

  testWidgets('closes by itself when the volume disappears elsewhere', (
    tester,
  ) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_volume()],
      ),
    );
    expect(find.byType(VolumeSheet), findsOneWidget);

    await repository.deleteVolumes('fake-uid', ['v1']);
    await tester.pumpAndSettle();

    expect(find.byType(VolumeSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows an empty sheet for an unknown volume', (tester) async {
    await openSheet(
      tester,
      RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_volume()],
      ),
      volumeId: 'nope',
    );

    expect(find.text('Retirer de la collection'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
