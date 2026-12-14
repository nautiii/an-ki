import 'package:an_ki/core/common/skeleton_box.dart';
import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/core/routing/app_routes.dart';
import 'package:an_ki/core/services/network_status_service.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bnf_catalog.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/data/google_books_catalog.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/release_date.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/shelf_failure.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/providers/shelf_offline.dart';
import 'package:an_ki/features/books/providers/shelf_providers.dart';
import 'package:an_ki/features/books/providers/volume_lookup.dart';
import 'package:an_ki/features/books/screens/series_screen.dart';
import 'package:an_ki/features/books/widgets/glass_circle.dart';
import 'package:an_ki/features/books/widgets/offline_banner.dart';
import 'package:an_ki/features/books/widgets/release_date_sheet.dart';
import 'package:an_ki/features/books/widgets/series_actions.dart';
import 'package:an_ki/features/books/widgets/volume_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';
import '../../../support/test_harness.dart';

Volume _volume(int number) => Volume(
  id: 'v$number',
  seriesId: 's1',
  number: number,
  title: 'Tome $number',
  authors: const [],
  lookup: LookupState.found,
  addedAt: DateTime(2026),
);

/// Dépôt dont la lecture échoue tant que [broken] est vrai.
class _Flaky extends RecordingBookshelfRepository {
  bool broken = true;
  Object error = ShelfFailure.offline;

  @override
  Stream<List<Series>> watchSeries(String uid) =>
      broken ? Stream.error(error) : super.watchSeries(uid);
}

void main() {
  final next = NextVolumeInfo(
    number: 5,
    status: ReleaseStatus.announced,
    date: const ReleaseDate(year: 2026, month: 12, day: 3),
    source: ReleaseSource.bnf,
    checkedAt: DateTime(2026, 11, 8),
  );

  RecordingBookshelfRepository filled() => RecordingBookshelfRepository(
    series: [
      Series(
        id: 's1',
        name: 'One Piece',
        keys: const ['one piece'],
        complete: false,
        next: next,
      ),
      const Series(id: 's2', name: 'Naruto', keys: ['naruto'], complete: false),
    ],
    volumes: [_volume(1), _volume(2), _volume(4)],
  );

  Future<void> pumpSeries(
    WidgetTester tester,
    BookshelfRepository repository, {
    String id = 's1',
    List<Object> extra = const [],
    BnfCatalog? bnf,
    GoogleBooksCatalog? google,
    Map<String, WidgetBuilder>? routes,
  }) async {
    await tester.pumpHarness(
      SeriesScreen(seriesId: id),
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(repository),
        currentUidProvider.overrideWithValue('fake-uid'),
        todayProvider.overrideWithValue(DateTime(2026, 11, 8)),
        networkStatusServiceProvider.overrideWithValue(
          FakeNetworkStatusService(),
        ),
        // Aucun catalogue réel : « tirer pour actualiser » les interroge.
        bnfCatalogProvider.overrideWithValue(bnf ?? RecordingBnfCatalog()),
        googleBooksCatalogProvider.overrideWithValue(
          google ?? RecordingGoogleBooksCatalog(),
        ),
        ...extra,
      ],
      routes: routes,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the header, the next card, the shelf and the holes', (
    tester,
  ) async {
    await pumpSeries(tester, filled());

    // Le nom est l'en-tête de la page et la jaquette de repli (sans image).
    expect(find.text('One Piece'), findsNWidgets(2));
    expect(find.text('3 tomes sur 4'), findsOneWidget);
    expect(find.text('dernier tome'), findsOneWidget);
    expect(find.text('Prochain · tome 5'), findsOneWidget);
    expect(find.text('3 décembre'), findsOneWidget);
    expect(find.text('dans 25 jours'), findsOneWidget);
    expect(find.text('selon la BnF · vérifié le 8 nov.'), findsOneWidget);
    expect(find.text('Vos tomes'), findsOneWidget);
    expect(find.text('Il vous manque 3'), findsOneWidget);
    expect(find.text("Je l'ai"), findsOneWidget);
    expect(find.bySemanticsLabel('Tome 3, manquant'), findsOneWidget);
    expect(find.bySemanticsLabel('Tome 4, possédé'), findsOneWidget);
  });

  testWidgets('« Je l\'ai » adds the missing volumes, « Annuler » too', (
    tester,
  ) async {
    final repository = filled();
    await pumpSeries(tester, repository);

    await tester.tap(find.text("Je l'ai"));
    await tester.pump();

    expect(
      repository.volumes.map((v) => v.number),
      unorderedEquals([1, 2, 3, 4]),
    );
    expect(find.textContaining('tome ajouté · infos'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    expect(repository.volumes.map((v) => v.number), unorderedEquals([1, 2, 4]));
  });

  testWidgets('« Il vous manque » scrolls the shelf to the first gap', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpSeries(
      tester,
      RecordingBookshelfRepository(
        series: [
          const Series(
            id: 's1',
            name: 'One Piece',
            keys: ['one piece'],
            complete: false,
          ),
        ],
        volumes: [
          for (var n = 1; n <= 60; n++)
            if (n != 2) _volume(n),
        ],
      ),
    );

    expect(find.bySemanticsLabel('Tome 2, manquant'), findsNothing);
    expect(
      tester.getSemantics(find.text('Il vous manque 2')),
      matchesSemantics(
        label: 'Il vous manque 2',
        onTapHint: 'afficher dans le rayon',
        isButton: true,
        hasTapAction: true,
        hasFocusAction: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
      ),
    );

    await tester.tap(find.text('Il vous manque 2'));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Tome 2, manquant'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('back and menu sit on glass circles', (tester) async {
    await pumpSeries(tester, filled());

    expect(
      find.descendant(
        of: find.byType(GlassCircle),
        matching: find.byType(SeriesMenu),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(GlassCircle),
        matching: find.byType(BackButton),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a passed date stays editable on a released volume', (
    tester,
  ) async {
    await pumpSeries(
      tester,
      RecordingBookshelfRepository(
        series: [
          Series(
            id: 's1',
            name: 'One Piece',
            keys: const ['one piece'],
            complete: false,
            next: NextVolumeInfo(
              number: 5,
              status: ReleaseStatus.announced,
              date: const ReleaseDate(year: 2026, month: 11, day: 3),
              source: ReleaseSource.user,
              checkedAt: DateTime(2026, 10),
            ),
          ),
        ],
        volumes: [_volume(1), _volume(2), _volume(3), _volume(4)],
      ),
    );

    expect(find.text('Le tome 5 est paru'), findsOneWidget);
    await tester.tap(find.text('Modifier la date'));
    await tester.pumpAndSettle();

    expect(find.byType(ReleaseDateSheet), findsOneWidget);
  });

  testWidgets('a missing spine marks that volume bought', (tester) async {
    final repository = filled();
    await pumpSeries(tester, repository);

    await tester.tap(find.bySemanticsLabel('Tome 3, manquant'));
    await tester.pump();

    expect(
      repository.volumes.map((v) => v.number),
      unorderedEquals([1, 2, 3, 4]),
    );
  });

  testWidgets('a released volume offers « Je l\'ai acheté »', (tester) async {
    final repository = RecordingBookshelfRepository(
      series: [
        Series(
          id: 's1',
          name: 'One Piece',
          keys: const ['one piece'],
          complete: false,
          next: NextVolumeInfo(
            number: 5,
            status: ReleaseStatus.released,
            source: ReleaseSource.bnf,
            checkedAt: DateTime(2026, 11, 8),
          ),
        ),
      ],
      volumes: [_volume(1), _volume(2), _volume(3), _volume(4)],
    );
    await pumpSeries(tester, repository);

    expect(find.text('Le tome 5 est paru'), findsOneWidget);
    await tester.tap(find.text("Je l'ai acheté"));
    await tester.pump();

    expect(repository.volumes.map((v) => v.number), contains(5));
  });

  group('release date', () {
    testWidgets('« Ajouter la date » opens the sheet for the next volume', (
      tester,
    ) async {
      await pumpSeries(tester, filled());

      await tester.tap(find.text('Ajouter la date'));
      await tester.pumpAndSettle();

      expect(find.byType(ReleaseDateSheet), findsOneWidget);
      expect(find.text('Sortie du tome 5'), findsOneWidget);
    });

    testWidgets('a date the user entered can be changed or cleared', (
      tester,
    ) async {
      final repository = RecordingBookshelfRepository(
        series: [
          Series(
            id: 's1',
            name: 'One Piece',
            keys: const ['one piece'],
            complete: false,
            next: NextVolumeInfo(
              number: 5,
              status: ReleaseStatus.announced,
              date: const ReleaseDate(year: 2026, month: 12, day: 3),
              source: ReleaseSource.user,
              checkedAt: DateTime(2026, 11, 7),
            ),
          ),
        ],
        volumes: [_volume(1), _volume(2), _volume(4)],
      );
      await pumpSeries(tester, repository);

      expect(find.text('date saisie par vous le 7 nov.'), findsOneWidget);
      await tester.tap(find.text('Modifier la date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Effacer la date'));
      await tester.pumpAndSettle();

      expect(repository.series.single.next, isNull);
      expect(find.text('Tome 5 · date inconnue'), findsOneWidget);
      expect(find.text('Ajouter la date'), findsOneWidget);
    });

    testWidgets('a closed series offers no date', (tester) async {
      final repository = RecordingBookshelfRepository(
        series: [
          const Series(id: 's1', name: 'Fini', keys: ['fini'], complete: true),
        ],
        volumes: [_volume(1)],
      );
      await pumpSeries(tester, repository);

      expect(find.text('Série terminée'), findsOneWidget);
      expect(find.text('Ajouter la date'), findsNothing);
    });

    testWidgets('pulling down checks the BnF and shows what it says', (
      tester,
    ) async {
      final repository = RecordingBookshelfRepository(
        series: [
          const Series(
            id: 's1',
            name: 'One Piece',
            keys: ['one piece'],
            complete: false,
          ),
        ],
        volumes: [_volume(1), _volume(2), _volume(4)],
      );
      final bnf = RecordingBnfCatalog({
        ('One Piece', 5): [
          const BookMetadata(
            title: 'One Piece',
            authors: [],
            seriesTitle: 'One Piece',
            seriesNumber: 5,
            publishedDate: '2026',
          ),
        ],
      });
      await pumpSeries(
        tester,
        repository,
        bnf: bnf,
        extra: [
          clockProvider.overrideWithValue(() => DateTime(2026, 11, 8, 9)),
        ],
      );

      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(bnf.asked, [('One Piece', 5)]);
      expect(find.text('Le tome 5 est paru'), findsOneWidget);
      expect(find.text('selon la BnF · vérifié le 8 nov.'), findsOneWidget);
    });

    testWidgets('pulling down asks again the volumes without a cover', (
      tester,
    ) async {
      final repository = RecordingBookshelfRepository(
        series: [
          const Series(
            id: 's1',
            name: 'One Piece',
            keys: ['one piece'],
            complete: false,
          ),
        ],
        volumes: [
          Volume(
            id: '9782723492539',
            isbn: '9782723492539',
            seriesId: 's1',
            number: 1,
            title: 'Tome 1',
            authors: const [],
            lookup: LookupState.found,
            publishedDate: '2026-05-20',
            addedAt: DateTime(2026, 11, 8, 8),
            coverCheckedAt: DateTime(2026, 11, 8, 8),
          ),
        ],
      );
      final lookup = RecordingVolumeLookup();
      await pumpSeries(
        tester,
        repository,
        extra: [
          clockProvider.overrideWithValue(() => DateTime(2026, 11, 8, 9)),
          volumeLookupProvider.overrideWithValue(lookup),
        ],
      );

      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(lookup.lookedUp, ['9782723492539']);
    });

    testWidgets('a date only Google Books knows is shown as its', (
      tester,
    ) async {
      final repository = RecordingBookshelfRepository(
        series: [
          const Series(
            id: 's1',
            name: 'One Piece',
            keys: ['one piece'],
            complete: false,
          ),
        ],
        volumes: [_volume(1), _volume(2), _volume(4)],
      );
      final google = RecordingGoogleBooksCatalog({
        ('One Piece', 5): [
          const BookMetadata(
            title: 'One Piece - Tome 5',
            authors: [],
            publishedDate: '2026-12-02',
          ),
        ],
      });
      await pumpSeries(
        tester,
        repository,
        google: google,
        extra: [
          clockProvider.overrideWithValue(() => DateTime(2026, 11, 8, 9)),
        ],
      );

      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(google.asked, [('One Piece', 5)]);
      expect(find.text('2 décembre'), findsOneWidget);
      expect(
        find.text('selon Google Books · vérifié le 8 nov.'),
        findsOneWidget,
      );
    });

    testWidgets('a failed check says so and keeps the page', (tester) async {
      final bnf = RecordingBnfCatalog()..failure = BookFailure.network;
      await pumpSeries(tester, filled(), bnf: bnf);

      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Pas de connexion. Vérifiez votre réseau et réessayez.'),
        findsOneWidget,
      );
      expect(find.text('3 décembre'), findsOneWidget);

      bnf.failure = BookFailure.unavailable;
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Actualisation impossible pour le moment. Réessayez plus tard.',
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('an empty series says it has no volume', (tester) async {
    await pumpSeries(tester, filled(), id: 's2');

    expect(
      find.text('Aucun tome de cette série pour l\'instant.'),
      findsOneWidget,
    );
    expect(find.textContaining('Il vous manque'), findsNothing);
  });

  testWidgets('a volume of the shelf opens its sheet', (tester) async {
    await pumpSeries(tester, filled());

    await tester.tap(find.bySemanticsLabel('Tome 2, possédé'));
    await tester.pumpAndSettle();

    expect(find.byType(VolumeSheet), findsOneWidget);
  });

  testWidgets('an unknown series has its own message and goes back', (
    tester,
  ) async {
    await pumpSeries(
      tester,
      filled(),
      id: 'nope',
      routes: {AppRoutes.books: (_) => const Text('Page étagère')},
    );

    expect(find.text('Série introuvable'), findsOneWidget);
    expect(find.byMaterialTooltip('Options de la série'), findsNothing);

    await tester.tap(find.text("Retour à l'étagère"));
    await tester.pumpAndSettle();

    expect(find.text('Page étagère'), findsOneWidget);
  });

  testWidgets('shows a skeleton while loading', (tester) async {
    await tester.pumpHarness(
      const SeriesScreen(seriesId: 's1'),
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(filled()),
        currentUidProvider.overrideWithValue('fake-uid'),
        shelfProvider.overrideWithValue(const AsyncLoading()),
        networkStatusServiceProvider.overrideWithValue(
          FakeNetworkStatusService(),
        ),
      ],
    );
    await tester.pump();

    expect(find.byType(SkeletonBox), findsWidgets);
  });

  testWidgets('shows the error and retries', (tester) async {
    final repository = _Flaky();
    await pumpSeries(tester, repository);

    expect(find.text('Série indisponible'), findsOneWidget);

    repository.broken = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text('Série indisponible'), findsNothing);
    expect(find.text('Série introuvable'), findsOneWidget);
  });

  testWidgets('says the network is missing, or something generic', (
    tester,
  ) async {
    await pumpSeries(tester, _Flaky());
    expect(
      find.text('Pas de connexion. Vérifiez votre réseau et réessayez.'),
      findsOneWidget,
    );
  });

  testWidgets('a refused read does not blame the network', (tester) async {
    await pumpSeries(tester, _Flaky()..error = ShelfFailure.denied);

    expect(
      find.text("Quelque chose s'est mal passé. Réessayez dans un instant."),
      findsOneWidget,
    );
    expect(
      find.text('Pas de connexion. Vérifiez votre réseau et réessayez.'),
      findsNothing,
    );
  });

  testWidgets('closes when its series is deleted meanwhile', (tester) async {
    final repository = filled();
    await pumpSeries(tester, repository);
    expect(find.byType(SeriesScreen), findsOneWidget);

    await repository.deleteSeries('fake-uid', 's1');
    await tester.pumpAndSettle();

    expect(find.byType(SeriesScreen), findsNothing);
  });

  testWidgets('closes with its rename dialog when the series disappears', (
    tester,
  ) async {
    final repository = filled();
    await pumpSeries(tester, repository);
    await tester.tap(find.byMaterialTooltip('Options de la série'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Renommer'));
    await tester.pumpAndSettle();
    expect(find.text('Renommer la série'), findsOneWidget);

    await repository.deleteSeries('fake-uid', 's1');
    await tester.pumpAndSettle();

    expect(find.text('Renommer la série'), findsNothing);
    expect(find.byType(SeriesScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closes when deleted from its own menu', (tester) async {
    await pumpSeries(tester, filled());

    await tester.tap(find.byMaterialTooltip('Options de la série'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer la série'));
    await tester.pumpAndSettle();

    expect(find.byType(SeriesScreen), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('shows the offline banner after the grace period', (
    tester,
  ) async {
    final repository = filled()..offline = true;
    await tester.pumpHarness(
      const SeriesScreen(seriesId: 's1'),
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(repository),
        currentUidProvider.overrideWithValue('fake-uid'),
        todayProvider.overrideWithValue(DateTime(2026, 11, 8)),
        // Sans état du téléphone : le cache de l'étagère décide.
        networkStatusServiceProvider.overrideWithValue(
          FakeNetworkStatusService(),
        ),
      ],
    );
    await tester.pump();
    expect(find.byType(OfflineBanner), findsNothing);

    await tester.pump(ShelfOffline.grace);
    await tester.pump();

    expect(find.byType(OfflineBanner), findsOneWidget);
  });

  testWidgets('meets the tap target and label guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpSeries(tester, filled());

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('holds at 200 % text without overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpSeries(tester, filled());

    expect(tester.takeException(), isNull);
    expect(find.text('One Piece'), findsWidgets);
  });
}
