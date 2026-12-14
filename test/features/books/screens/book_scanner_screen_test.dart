import 'package:an_ki/core/services/screen_awake_service.dart';
import 'package:an_ki/core/routing/app_routes.dart';
import 'package:an_ki/core/services/contacts_service.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/domain/volume_guess.dart';
import 'package:an_ki/features/books/domain/volume_identification.dart';
import 'package:an_ki/features/books/providers/volume_lookup.dart';
import 'package:an_ki/features/books/screens/book_scanner_screen.dart';
import 'package:an_ki/features/books/widgets/classify_sheet.dart';
import 'package:an_ki/features/books/widgets/isbn_entry_sheet.dart';
import 'package:an_ki/features/books/widgets/volume_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../support/fake_mobile_scanner_platform.dart';
import '../../../support/fake_providers.dart';
import '../../../support/haptics.dart';
import '../../../support/test_harness.dart';

/// ISBN-13 valides (clé de contrôle juste).
const _isbn = '9782344059562';
const _other = '9782723488525';

IdentifiedVolume _onePiece(String isbn) => IdentifiedVolume(
  isbn: isbn,
  metadata: const BookMetadata(title: 'One Piece', authors: ['Eiichirō Oda']),
  guess: VolumeGuess(
    seriesName: 'One Piece',
    number: isbn == _isbn ? 108 : 109,
    confidence: GuessConfidence.high,
  ),
);

const _series = Series(
  id: 's1',
  name: 'One Piece',
  keys: ['one piece'],
  complete: false,
);

final _owned = Volume(
  id: _isbn,
  seriesId: 's1',
  number: 107,
  isbn: _isbn,
  title: 'One Piece',
  authors: const [],
  lookup: LookupState.found,
  addedAt: DateTime(2026, 11, 2),
);

void main() {
  group('BookScannerScreen burst (real providers + fake camera)', () {
    late FakeMobileScannerPlatform platform;

    setUp(() => platform = FakeMobileScannerPlatform.install());

    Future<void> pumpScreen(
      WidgetTester tester, {
      RecordingBookshelfRepository? repo,
      VolumeLookup? lookup,
      ScreenAwakeService? awake,
    }) async {
      await tester.pumpHarness(
        const BookScannerScreen(),
        overrides: [
          bookshelfRepositoryProvider.overrideWithValue(
            repo ?? RecordingBookshelfRepository(),
          ),
          volumeLookupProvider.overrideWithValue(
            lookup ?? RecordingVolumeLookup(found: _onePiece),
          ),
          currentUidProvider.overrideWithValue('fake-uid'),
          screenAwakeServiceProvider.overrideWithValue(
            awake ?? _RecordingAwake(),
          ),
        ],
      );
      await tester.pump();
    }

    testWidgets('keeps the screen on while open, then lets it sleep', (
      tester,
    ) async {
      final awake = _RecordingAwake();
      await pumpScreen(tester, awake: awake);

      expect(awake.calls, [true]);

      await tester.pumpWidget(const SizedBox());

      expect(awake.calls, [true, false]);
    });

    testWidgets('a scanner closing after a new one opened keeps the screen '
        'on', (tester) async {
      final awake = _RecordingAwake();
      final second = GlobalKey();
      final first = GlobalKey();
      var both = true;
      await tester.pumpHarness(
        StatefulBuilder(
          builder: (context, setState) => Column(
            children: [
              TextButton(
                onPressed: () => setState(() => both = false),
                child: const Text('Fermer'),
              ),
              Expanded(
                child: Stack(
                  children: [
                    if (both) BookScannerScreen(key: first),
                    Offstage(child: BookScannerScreen(key: second)),
                  ],
                ),
              ),
            ],
          ),
        ),
        overrides: [
          bookshelfRepositoryProvider.overrideWithValue(
            RecordingBookshelfRepository(),
          ),
          volumeLookupProvider.overrideWithValue(
            RecordingVolumeLookup(found: _onePiece),
          ),
          currentUidProvider.overrideWithValue('fake-uid'),
          screenAwakeServiceProvider.overrideWithValue(awake),
        ],
      );
      await tester.pump();

      await tester.tap(find.text('Fermer'));
      await tester.pump();

      expect(awake.calls, [true]);
    });

    void detect(WidgetTester tester, String code) {
      final scanner = tester.widget<MobileScanner>(find.byType(MobileScanner));
      scanner.onDetect!(BarcodeCapture(barcodes: [Barcode(rawValue: code)]));
    }

    // Laisse les écritures et la recherche se faire, et la coche s'animer.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('shows its title, the hint and the two fallbacks', (
      tester,
    ) async {
      await pumpScreen(tester);

      expect(find.text('Cette session'), findsOneWidget);
      expect(
        find.text("Les tomes scannés s'ajoutent ici, rangés par série."),
        findsOneWidget,
      );
      expect(find.text('Visez le code-barres au dos du livre'), findsOneWidget);
      expect(find.text('Saisir un ISBN'), findsOneWidget);
      expect(find.text('Terminé'), findsOneWidget);
    });

    testWidgets('the camera keeps running and the volumes of a series '
        'group together, with one light vibration each', (tester) async {
      final haptics = recordHaptics(tester);
      final repo = RecordingBookshelfRepository();
      await pumpScreen(tester, repo: repo);

      detect(tester, _isbn);
      // La caméra relit le même code tant qu'il reste devant elle.
      detect(tester, _isbn);
      await settle(tester);
      detect(tester, _other);
      await settle(tester);

      expect(platform.stopCalls, 0);
      expect(find.text('One Piece'), findsOneWidget);
      expect(find.text('+2 · tomes 108 et 109'), findsOneWidget);
      expect(find.text('2 tomes ajoutés'), findsOneWidget);
      expect(haptics, [
        'HapticFeedbackType.lightImpact',
        'HapticFeedbackType.lightImpact',
      ]);
      expect(repo.volumes, hasLength(2));
    });

    testWidgets('a group is removed with « Annuler » to bring it back', (
      tester,
    ) async {
      final repo = RecordingBookshelfRepository();
      await pumpScreen(tester, repo: repo);
      detect(tester, _isbn);
      await settle(tester);
      detect(tester, _other);
      await settle(tester);

      await tester.tap(
        find.byMaterialTooltip('Retirer les tomes 108 et 109 de One Piece'),
      );
      await tester.pump();

      // Masqués aussitôt, écrits à la fin du délai sans « Annuler ».
      expect(find.text('+2 · tomes 108 et 109'), findsNothing);
      expect(
        find.text('One Piece, tomes 108 et 109 retirés de la collection'),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Annuler'));
      await settle(tester);

      expect(find.text('+2 · tomes 108 et 109'), findsOneWidget);
      expect(repo.volumes, hasLength(2));
    });

    testWidgets('a typed ISBN already owned says so after the sheet closes', (
      tester,
    ) async {
      final repo = RecordingBookshelfRepository(
        series: [_series],
        volumes: [_owned],
      );
      await pumpScreen(tester, repo: repo);
      await settle(tester);

      await tester.tap(find.text('Saisir un ISBN'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), _isbn);
      await tester.pump();
      await tester.tap(find.text('Ajouter'));
      // La feuille se ferme : le message doit encore être là ensuite.
      await tester.pumpAndSettle();

      expect(
        find.text('Déjà dans votre collection · One Piece 107'),
        findsOneWidget,
      );
      expect(repo.savedVolumes, isEmpty);
      // Saisi à la main : il reste plus que les 2 s d'un code de la caméra.
      await tester.pump(const Duration(seconds: 3));
      // Au-delà des 2 s d'un code de la caméra, en deçà des 4 s d'une saisie.
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text('Déjà dans votre collection · One Piece 107'),
        findsOneWidget,
      );
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('a volume already owned says so, without vibrating', (
      tester,
    ) async {
      final haptics = recordHaptics(tester);
      final repo = RecordingBookshelfRepository(
        series: [_series],
        volumes: [_owned],
      );
      await pumpScreen(tester, repo: repo);
      await settle(tester);

      detect(tester, _isbn);
      await settle(tester);

      expect(
        find.text('Déjà dans votre collection · One Piece 107'),
        findsOneWidget,
      );
      expect(haptics, isEmpty);
      expect(repo.savedVolumes, isEmpty);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('owned volumes in a row show one short notice, never hiding '
        'an undo', (tester) async {
      const third = '9782205046090';
      Volume owned(String isbn) => Volume(
        id: isbn,
        seriesId: 's1',
        number: 100,
        isbn: isbn,
        title: 'One Piece',
        authors: const [],
        lookup: LookupState.found,
        addedAt: DateTime(2026, 11, 2),
      );
      await pumpScreen(
        tester,
        repo: RecordingBookshelfRepository(
          series: [_series],
          volumes: [owned(_isbn), owned(_other), owned(third)],
        ),
      );
      await settle(tester);
      // Un « Annuler » déjà affiché (un retrait fait dans la rafale).
      ScaffoldMessenger.of(tester.element(find.byType(BookScannerScreen)))
          .showSnackBar(
            SnackBar(
              persist: false,
              content: const Text('Tome retiré'),
              action: SnackBarAction(label: 'Annuler', onPressed: () {}),
            ),
          );
      await tester.pump();

      detect(tester, _isbn);
      detect(tester, _other);
      detect(tester, third);
      await tester.pump();

      // L'« Annuler » reste ; un seul message attend derrière lui.
      expect(find.text('Annuler'), findsOneWidget);
      // L'« Annuler » finit d'entrer, expire (4 s), puis le message passe.
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.textContaining('Déjà dans votre collection'), findsOneWidget);
      // Bref (2 s), et rien d'autre en file.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a code that is not a book ISBN is ignored', (tester) async {
      final haptics = recordHaptics(tester);
      final repo = RecordingBookshelfRepository();
      await pumpScreen(tester, repo: repo);

      // Un QR code, puis le code-barres d'un produit (EAN-13 sans 978/979).
      detect(tester, 'https://example.com/?q=1%');
      detect(tester, '3017620422003');
      await settle(tester);

      expect(repo.savedVolumes, isEmpty);
      expect(haptics, isEmpty);
    });

    testWidgets('offline, the volume stacks as "infos à compléter"', (
      tester,
    ) async {
      final repo = RecordingBookshelfRepository();
      await pumpScreen(
        tester,
        repo: repo,
        lookup: RecordingVolumeLookup(failure: BookFailure.network),
      );

      detect(tester, _isbn);
      await settle(tester);

      expect(find.text('ISBN $_isbn · infos à compléter'), findsOneWidget);
      expect(repo.volumes.single.lookup, LookupState.pending);
    });

    testWidgets('"Introuvable · Classer" opens the classify sheet', (
      tester,
    ) async {
      await pumpScreen(tester, lookup: RecordingVolumeLookup());

      detect(tester, _isbn);
      await settle(tester);
      await tester.tap(find.text('Introuvable · Classer'));
      await tester.pumpAndSettle();

      expect(find.byType(ClassifySheet), findsOneWidget);
    });

    testWidgets('tapping a series group opens its page', (tester) async {
      final awake = _RecordingAwake();
      await tester.pumpHarness(
        const BookScannerScreen(),
        overrides: [
          bookshelfRepositoryProvider.overrideWithValue(
            RecordingBookshelfRepository(series: const [_series]),
          ),
          volumeLookupProvider.overrideWithValue(
            RecordingVolumeLookup(found: _onePiece),
          ),
          currentUidProvider.overrideWithValue('fake-uid'),
          screenAwakeServiceProvider.overrideWithValue(awake),
        ],
        routes: {AppRoutes.seriesPattern: (_) => const Text('Page série')},
      );
      await tester.pump();

      detect(tester, _isbn);
      await settle(tester);
      await tester.tap(find.text('+1 · tome 108'));
      await tester.pumpAndSettle();

      expect(find.text('Page série'), findsOneWidget);
      // La caméra s'arrête sous la page : rien ne s'ajoute à l'insu.
      expect(platform.stopCalls, 1);
      // Et l'écran retrouve sa veille.
      expect(awake.calls, [true, false]);

      GoRouter.of(tester.element(find.text('Page série'))).pop();
      await tester.pumpAndSettle();

      expect(awake.calls, [true, false, true]);
    });

    testWidgets('sheets opened from the scanner are dark too', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.text('Saisir un ISBN'));
      await tester.pumpAndSettle();

      final sheet = tester.element(find.byType(IsbnEntrySheet));
      expect(Theme.of(sheet).brightness, Brightness.dark);
    });

    testWidgets('a volume not shelved yet opens its sheet', (tester) async {
      await pumpScreen(
        tester,
        lookup: RecordingVolumeLookup(failure: BookFailure.network),
      );

      detect(tester, _isbn);
      await settle(tester);
      await tester.tap(find.textContaining('infos à compléter'));
      await tester.pumpAndSettle();

      expect(find.byType(VolumeSheet), findsOneWidget);
    });

    testWidgets('a shelved volume offers the previous ones, with « Annuler »', (
      tester,
    ) async {
      final repo = RecordingBookshelfRepository(
        series: const [_series],
        volumes: [_owned],
      );
      final lookup = RecordingVolumeLookup(found: _onePiece);
      await pumpScreen(tester, repo: repo, lookup: lookup);

      detect(tester, _other);
      await settle(tester);
      // 109 scanné, 107 déjà là : il manque 1 à 106 et 108.
      final offer = find.text("J'ai aussi les 107 tomes manquants");
      expect(offer, findsOneWidget);

      await tester.tap(offer);
      await tester.pump();

      expect(find.text('107 tomes ajoutés · infos en cours'), findsOneWidget);
      expect(repo.volumes, hasLength(109));
      // Rangés aussitôt : la ligne ne propose plus rien.
      await settle(tester);
      expect(offer, findsNothing);
      expect(lookup.searched, isNotEmpty);

      await tester.tap(find.text('Annuler'));
      await settle(tester);

      expect(repo.volumes.map((v) => v.id), unorderedEquals([_isbn, _other]));
    });

    testWidgets('a typed ISBN is checked, then added like a scan', (
      tester,
    ) async {
      final repo = RecordingBookshelfRepository();
      await pumpScreen(tester, repo: repo);

      await tester.tap(find.text('Saisir un ISBN'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '978-2-344-05956-3');
      await tester.pump();
      await tester.tap(find.text('Ajouter'));
      await tester.pumpAndSettle();
      expect(
        find.text("Cet ISBN n'existe pas : vérifiez les chiffres"),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), '978-2-344-05956-2');
      await tester.pump();
      await tester.tap(find.text('Ajouter'));
      await settle(tester);
      await tester.pumpAndSettle();

      expect(find.text('+1 · tome 108'), findsOneWidget);
      expect(repo.volumes.single.id, _isbn);
    });

    testWidgets('the torch button toggles the torch', (tester) async {
      await pumpScreen(tester);
      await tester.pump();

      expect(find.byMaterialTooltip('Allumer la lampe'), findsOneWidget);
      await tester.tap(find.byMaterialTooltip('Allumer la lampe'));
      await tester.pump();
      expect(platform.torchToggles, 1);
    });

    testWidgets('"Terminé" goes back to the shelf', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.text('Terminé'));
      await tester.pumpAndSettle();

      expect(find.byType(BookScannerScreen), findsNothing);
    });

    testWidgets('targets are large and labelled, with a burst list', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpScreen(tester);
      detect(tester, _isbn);
      await settle(tester);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('always dark, whatever the app theme', (tester) async {
      await pumpScreen(tester);

      final context = tester.element(find.text('Cette session'));
      expect(Theme.of(context).brightness, Brightness.dark);
    });

    testWidgets('holds at 200 % text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpScreen(tester);
      detect(tester, _isbn);
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('+1 · tome 108'), findsOneWidget);
    });
  });

  group('BookScannerScreen camera errors', () {
    Future<FakeContactsService> pumpWithError(
      WidgetTester tester,
      FakeMobileScannerPlatform platform,
    ) async {
      final contacts = FakeContactsService();
      await tester.pumpHarness(
        const BookScannerScreen(),
        overrides: [
          bookshelfRepositoryProvider.overrideWithValue(
            RecordingBookshelfRepository(),
          ),
          currentUidProvider.overrideWithValue('fake-uid'),
          contactsServiceProvider.overrideWithValue(contacts),
        ],
      );
      await tester.pump();
      await tester.pump();
      return contacts;
    }

    testWidgets('a refused permission shows our own copy', (tester) async {
      final platform = FakeMobileScannerPlatform.install(
        startError: MobileScannerErrorCode.permissionDenied,
      );
      await pumpWithError(tester, platform);

      expect(find.text("AnKi n'a pas accès à la caméra"), findsOneWidget);
      expect(find.text('Camera permission denied.'), findsNothing);
      expect(find.text('Autoriser la caméra'), findsOneWidget);
      expect(find.text('Ouvrir les réglages'), findsOneWidget);
    });

    testWidgets('"Autoriser la caméra" starts the camera again', (
      tester,
    ) async {
      final platform = FakeMobileScannerPlatform.install(
        startError: MobileScannerErrorCode.permissionDenied,
      );
      await pumpWithError(tester, platform);
      final startsBefore = platform.startCalls;

      await tester.tap(find.text('Autoriser la caméra'));
      await tester.pump();

      expect(platform.startCalls, greaterThan(startsBefore));
    });

    testWidgets('"Ouvrir les réglages" opens the app settings', (tester) async {
      final platform = FakeMobileScannerPlatform.install(
        startError: MobileScannerErrorCode.permissionDenied,
      );
      final contacts = await pumpWithError(tester, platform);

      await tester.tap(find.text('Ouvrir les réglages'));
      await tester.pump();

      expect(contacts.settingsOpened, 1);
    });

    testWidgets(
      'touching "Autoriser la caméra" twice in a row throws nothing',
      (tester) async {
        final platform = FakeMobileScannerPlatform.install(
          startError: MobileScannerErrorCode.permissionDenied,
        );
        await pumpWithError(tester, platform);

        await tester.tap(find.text('Autoriser la caméra'));
        await tester.tap(find.text('Autoriser la caméra'));
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('touching "Réessayer" twice in a row throws nothing', (
      tester,
    ) async {
      final other = FakeMobileScannerPlatform.install(
        startError: MobileScannerErrorCode.genericError,
      );
      await pumpWithError(tester, other);
      await tester.tap(find.text('Réessayer'));
      await tester.tap(find.text('Réessayer'));
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('on resume with the permission denied, starts again', (
      tester,
    ) async {
      final platform = FakeMobileScannerPlatform.install(
        startError: MobileScannerErrorCode.permissionDenied,
      );
      await pumpWithError(tester, platform);
      final startsBefore = platform.startCalls;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();

      expect(platform.startCalls, greaterThan(startsBefore));
      expect(tester.takeException(), isNull);
    });

    testWidgets('on resume with another error, does not start again', (
      tester,
    ) async {
      final platform = FakeMobileScannerPlatform.install(
        startError: MobileScannerErrorCode.genericError,
      );
      await pumpWithError(tester, platform);
      final startsBefore = platform.startCalls;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(platform.startCalls, startsBefore);
    });

    testWidgets('another start error says the camera is unavailable', (
      tester,
    ) async {
      final platform = FakeMobileScannerPlatform.install(
        startError: MobileScannerErrorCode.genericError,
      );
      await pumpWithError(tester, platform);

      expect(find.text('Caméra indisponible'), findsOneWidget);
      expect(find.text('Réessayer'), findsOneWidget);
      expect(find.text('Ouvrir les réglages'), findsNothing);

      final startsBefore = platform.startCalls;
      await tester.tap(find.text('Réessayer'));
      await tester.pump();
      expect(platform.startCalls, greaterThan(startsBefore));
    });
  });
}

/// Ce que l'écran a demandé à la veille, dans l'ordre.
class _RecordingAwake implements ScreenAwakeService {
  final calls = <bool>[];

  final _holders = <Object>{};

  @override
  Future<void> keepOn(Object holder) async {
    if (_holders.add(holder) && _holders.length == 1) calls.add(true);
  }

  @override
  Future<void> release(Object holder) async {
    if (_holders.remove(holder) && _holders.isEmpty) calls.add(false);
  }
}
