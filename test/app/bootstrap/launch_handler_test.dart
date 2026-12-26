import 'dart:async';

import 'package:an_ki/features/birthday/widgets/wish_app_sheet.dart';
import 'package:an_ki/core/services/messaging_apps_service.dart';
import 'package:an_ki/app/shell/main_shell.dart';
import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/core/routing/app_routes.dart';
import 'package:an_ki/core/services/notification_service.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/domain/birth_date.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/domain/wish_suggestions.dart';
import 'package:an_ki/features/birthday/screens/birthday_search_screen.dart';
import 'package:an_ki/features/birthday/screens/home_screen.dart';
import 'package:an_ki/features/birthday/screens/person_screen.dart';
import 'package:an_ki/features/birthday/widgets/add_birthday_sheet.dart';
import 'package:an_ki/features/birthday/widgets/wish_text.dart';
import 'package:an_ki/features/books/screens/book_scanner_screen.dart';
import 'package:an_ki/features/settings/screens/settings_screen.dart';
import 'package:an_ki/features/user/domain/user_profile.dart';
import 'package:an_ki/l10n/app_localizations.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/fake_mobile_scanner_platform.dart';
import '../../support/fake_providers.dart';
import '../../support/network_image_mock.dart';

/// Un dialogue qui refuse de se fermer, comme la suppression du compte en
/// cours, ouvert sur l'accueil.
Future<void> showBlockingDialog(WidgetTester tester) async {
  unawaited(
    showDialog<void>(
      context: tester.element(find.byType(HomeScreen)),
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(content: Text('Suppression en cours')),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('notification taps', () {
    const lea = Birthday(
      id: 'lea',
      name: 'Léa',
      surname: 'Martin',
      date: BirthDate(month: 3, day: 12),
    );
    // Le jour J de Léa, 9 h : l'action de la notification J-0.
    final now = DateTime(2026, 3, 12, 9);
    final message = wishTexts(
      lookupAppLocalizations(const Locale('fr')),
      'Léa',
      lea.wishSuggestions(now),
    ).first;
    const wishTap = NotificationTap(
      payload: 'lea',
      actionId: NotificationActions.wish,
    );

    /// L'app entière, connectée, avec le carnet de Léa.
    Future<void> pumpSignedInApp(
      WidgetTester tester, {
      required SilentNotificationService notifications,
      required FakeShareService share,
      FakeMessagingAppsService? messaging,
    }) async {
      await tester.pumpApp(
        auth: FakeAuthRepository(user: MockUser()),
        birthdays: const [lea],
        notifications: notifications,
        share: share,
        messaging: messaging,
        overrides: [clockProvider.overrideWithValue(() => now)],
      );
      await tester.settleApp();
    }

    testWidgets('« Souhaiter » goes home and opens the share sheet', (
      tester,
    ) async {
      final notifications = SilentNotificationService();
      final share = FakeShareService();
      await mockNetworkImages(() async {
        await pumpSignedInApp(
          tester,
          notifications: notifications,
          share: share,
        );
        // Les réglages s'ouvrent par-dessus l'onglet, comme dans l'app.
        unawaited(tester.appRouter.push(AppRoutes.settings));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsScreen), findsOneWidget);

        notifications.tap(wishTap);
        await tester.pumpAndSettle();

        expect(find.byType(SettingsScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(share.shared, [message]);
        expect(find.text('Léa Martin a reçu vos vœux'), findsOneWidget);
      });
    });

    testWidgets('« Souhaiter » replaces the messaging sheet left open', (
      tester,
    ) async {
      final notifications = SilentNotificationService();
      final messaging = FakeMessagingAppsService(
        apps: [
          MessagingApp(target: 'm', name: 'Messenger', icon: transparentPng),
        ],
      );
      await mockNetworkImages(() async {
        await pumpSignedInApp(
          tester,
          notifications: notifications,
          share: FakeShareService(),
          messaging: messaging,
        );
        notifications.tap(wishTap);
        await tester.pumpAndSettle();
        expect(find.byType(WishAppSheet), findsOneWidget);

        notifications.tap(wishTap);
        await tester.pumpAndSettle();
        expect(find.byType(WishAppSheet), findsOneWidget);
        await tester.tap(find.text('Messenger'));
        await tester.pumpAndSettle();

        expect(messaging.sent, [('Messenger', message)]);
      });
    });

    testWidgets('« Souhaiter » first closes the sheet and dialog left open', (
      tester,
    ) async {
      final notifications = SilentNotificationService();
      final share = FakeShareService();
      await mockNetworkImages(() async {
        await pumpSignedInApp(
          tester,
          notifications: notifications,
          share: share,
        );
        // Une feuille, puis un dialogue par-dessus, comme une opération de
        // Finances et sa confirmation.
        final context = tester.element(find.byType(HomeScreen));
        unawaited(
          showModalBottomSheet<void>(
            context: context,
            useRootNavigator: true,
            builder: (_) => const Text('Feuille ouverte'),
          ),
        );
        await tester.pumpAndSettle();
        unawaited(
          showDialog<void>(
            context: context,
            builder: (_) => const AlertDialog(content: Text('Dialogue ouvert')),
          ),
        );
        await tester.pumpAndSettle();

        notifications.tap(wishTap);
        // Le tap, puis une seule image : retirés d'un coup, sans animation
        // de sortie qui les laisserait lire.
        await tester.pump();
        await tester.pump();

        expect(find.text('Feuille ouverte'), findsNothing);
        expect(find.text('Dialogue ouvert'), findsNothing);

        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(share.shared, [message]);
      });
    });

    testWidgets('« Souhaiter » leaves a dialog that refuses to close, and '
        'drops the wish', (tester) async {
      final notifications = SilentNotificationService();
      final share = FakeShareService();
      await mockNetworkImages(() async {
        await pumpSignedInApp(
          tester,
          notifications: notifications,
          share: share,
        );
        await showBlockingDialog(tester);

        notifications.tap(wishTap);
        await tester.pumpAndSettle();

        expect(find.text('Suppression en cours'), findsOneWidget);
        expect(share.shared, isEmpty);
      });
    });

    testWidgets('wishes from the button that launched the app', (tester) async {
      final share = FakeShareService();
      await mockNetworkImages(() async {
        await pumpSignedInApp(
          tester,
          notifications: SilentNotificationService(launch: wishTap),
          share: share,
        );

        expect(share.shared, [message]);
      });
    });

    testWidgets('a wish that launched a locked app waits for the '
        'fingerprint', (tester) async {
      final share = FakeShareService();
      final biometrics = FakeBiometricService(
        available: true,
        token: 'tok',
        userId: 'fake-uid',
        authenticates: false,
      );
      await mockNetworkImages(() async {
        await tester.pumpApp(
          auth: FakeAuthRepository(user: MockUser())
            ..biometricTokens['fake-uid'] = 'tok',
          biometrics: biometrics,
          birthdays: const [lea],
          notifications: SilentNotificationService(launch: wishTap),
          share: share,
          overrides: [clockProvider.overrideWithValue(() => now)],
        );
        await tester.settleApp();
        expect(find.byType(MainShell), findsNothing);
        expect(share.shared, isEmpty);

        biometrics.authenticates = true;
        await tester.tap(find.text('Déverrouiller'));
        await tester.settleApp();

        expect(find.byType(HomeScreen), findsOneWidget);
        expect(share.shared, [message]);
      });
    });

    testWidgets('a tap on the notification itself opens the person page', (
      tester,
    ) async {
      final notifications = SilentNotificationService();
      final share = FakeShareService();
      await mockNetworkImages(() async {
        await pumpSignedInApp(
          tester,
          notifications: notifications,
          share: share,
        );

        notifications.tap(const NotificationTap(payload: 'lea'));
        await tester.pumpAndSettle();

        expect(find.byType(PersonScreen), findsOneWidget);
        expect(find.text('Léa Martin'), findsOneWidget);
        expect(share.shared, isEmpty);
        // Retour : l'accueil, resté dessous.
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
      });
    });

    testWidgets('never stacks the page of the person already open', (
      tester,
    ) async {
      final notifications = SilentNotificationService();
      await mockNetworkImages(() async {
        await pumpSignedInApp(
          tester,
          notifications: notifications,
          share: FakeShareService(),
        );

        notifications.tap(const NotificationTap(payload: 'lea'));
        await tester.pumpAndSettle();
        notifications.tap(const NotificationTap(payload: 'lea'));
        await tester.pumpAndSettle();

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byType(PersonScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
      });
    });

    testWidgets('opens the person page from the tap that launched the app', (
      tester,
    ) async {
      await mockNetworkImages(() async {
        await pumpSignedInApp(
          tester,
          notifications: SilentNotificationService(
            launch: const NotificationTap(payload: 'lea'),
          ),
          share: FakeShareService(),
        );

        expect(find.byType(PersonScreen), findsOneWidget);
      });
    });

    testWidgets('ignores a tap naming no birthday, or one deleted since the '
        'reminder', (tester) async {
      final notifications = SilentNotificationService();
      final share = FakeShareService();
      await mockNetworkImages(() async {
        await pumpSignedInApp(
          tester,
          notifications: notifications,
          share: share,
        );

        notifications
          ..tap(const NotificationTap(payload: null))
          ..tap(
            const NotificationTap(
              payload: 'gone',
              actionId: NotificationActions.wish,
            ),
          );
        await tester.pumpAndSettle();

        expect(share.shared, isEmpty);
        expect(find.byType(PersonScreen), findsNothing);
      });
    });
  });

  group('launcher shortcuts', () {
    setUp(FakeMobileScannerPlatform.install);

    Future<void> pumpSignedInApp(
      WidgetTester tester, {
      required FakeAppShortcutService shortcuts,
      UserProfile profile = testProfile,
    }) async {
      await tester.pumpApp(
        auth: FakeAuthRepository(user: MockUser()),
        profile: profile,
        shortcuts: shortcuts,
      );
      await tester.settleApp();
    }

    testWidgets('a shortcut leaves a dialog that refuses to close', (
      tester,
    ) async {
      final shortcuts = FakeAppShortcutService();
      await mockNetworkImages(() async {
        await pumpSignedInApp(tester, shortcuts: shortcuts);
        await showBlockingDialog(tester);

        shortcuts.touch('add');
        await tester.pumpAndSettle();

        expect(find.text('Suppression en cours'), findsOneWidget);
        expect(find.byType(AddBirthdaySheet), findsNothing);
      });
    });

    testWidgets('« Ajouter » that launched the app opens the add sheet over '
        'the agenda', (tester) async {
      await mockNetworkImages(() async {
        await pumpSignedInApp(
          tester,
          shortcuts: FakeAppShortcutService(launch: 'add'),
        );

        expect(find.byType(AddBirthdaySheet), findsOneWidget);
        expect(find.byType(HomeScreen), findsOneWidget);
      });
    });

    testWidgets('« Rechercher » goes home, then opens the search above it', (
      tester,
    ) async {
      final shortcuts = FakeAppShortcutService();
      await mockNetworkImages(() async {
        await pumpSignedInApp(tester, shortcuts: shortcuts);
        unawaited(tester.appRouter.push(AppRoutes.settings));
        await tester.pumpAndSettle();

        shortcuts.touch('search');
        await tester.pumpAndSettle();

        expect(find.byType(SettingsScreen), findsNothing);
        expect(find.byType(BirthdaySearchScreen), findsOneWidget);
        // Retour : l'accueil, resté dessous.
        tester.appRouter.pop();
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
      });
    });

    testWidgets('waits for the app state before opening, so Android lets '
        'the system back return home', (tester) async {
      // Android ne rend le retour à Flutter que sur ce message.
      final handlesBack = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
            handlesBack.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await mockNetworkImages(() async {
        await tester.pumpApp(
          auth: FakeAuthRepository(user: MockUser()),
          shortcuts: FakeAppShortcutService(launch: 'search'),
          lifecycleKnown: false,
        );
        await tester.settleApp();
        expect(find.byType(BirthdaySearchScreen), findsNothing);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(find.byType(BirthdaySearchScreen), findsOneWidget);
        expect(handlesBack.last, isTrue);

        // Le retour du système, rendu à Flutter : l'accueil, resté dessous.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(BirthdaySearchScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
      });
    });

    testWidgets('« Scanner un livre » opens the scanner when the books run', (
      tester,
    ) async {
      await mockNetworkImages(() async {
        await pumpSignedInApp(
          tester,
          profile: booksOnProfile,
          shortcuts: FakeAppShortcutService(launch: 'scan'),
        );

        expect(find.byType(BookScannerScreen), findsOneWidget);
      });
    });

    testWidgets('ignores the scanner of books turned off, or an unknown '
        'shortcut', (tester) async {
      final shortcuts = FakeAppShortcutService(launch: 'scan');
      await mockNetworkImages(() async {
        await pumpSignedInApp(tester, shortcuts: shortcuts);
        shortcuts.touch('gone');
        await tester.pumpAndSettle();

        expect(find.byType(BookScannerScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
      });
    });

    testWidgets('sets the shortcuts of the running modules once signed in', (
      tester,
    ) async {
      final shortcuts = FakeAppShortcutService();
      await mockNetworkImages(() async {
        await pumpSignedInApp(
          tester,
          profile: booksOnProfile,
          shortcuts: shortcuts,
        );

        expect(shortcuts.sets.last.map((s) => s.type), [
          'add',
          'search',
          'scan',
        ]);
      });
    });

    testWidgets('a shortcut that launched the app waits for the profile '
        'to know the modules', (tester) async {
      final profiles = LateProfileRepository();
      await mockNetworkImages(() async {
        await tester.pumpApp(
          auth: FakeAuthRepository(user: MockUser()),
          users: profiles,
          shortcuts: FakeAppShortcutService(launch: 'scan'),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BookScannerScreen), findsNothing);

        profiles.emit(booksOnProfile);
        await tester.settleApp();

        expect(find.byType(BookScannerScreen), findsOneWidget);
      });
    });

    testWidgets('« Ajouter » never stacks a second add sheet', (tester) async {
      final shortcuts = FakeAppShortcutService(launch: 'add');
      await mockNetworkImages(() async {
        await pumpSignedInApp(tester, shortcuts: shortcuts);
        expect(find.byType(AddBirthdaySheet), findsOneWidget);

        shortcuts.touch('add');
        await tester.pumpAndSettle();

        expect(find.byType(AddBirthdaySheet), findsOneWidget);
      });
    });

    testWidgets('sets nothing while the session is restored', (tester) async {
      final shortcuts = FakeAppShortcutService();
      await tester.pumpApp(
        auth: FakeAuthRepository(user: MockUser()),
        shortcuts: shortcuts,
        overrides: [
          authUserProvider.overrideWith((ref) => const Stream<User?>.empty()),
        ],
      );
      await tester.pump();

      expect(shortcuts.sets, isEmpty);
    });

    testWidgets('« Souhaiter à Léa » that launched the app opens the share '
        'sheet over the agenda', (tester) async {
      const lea = Birthday(
        id: 'lea',
        name: 'Léa',
        surname: 'Martin',
        date: BirthDate(month: 3, day: 12),
      );
      final share = FakeShareService();
      await mockNetworkImages(() async {
        await tester.pumpApp(
          auth: FakeAuthRepository(user: MockUser()),
          birthdays: const [lea],
          shortcuts: FakeAppShortcutService(launch: 'wish:lea'),
          share: share,
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 3, 12, 9)),
          ],
        );
        await tester.settleApp();

        expect(find.byType(HomeScreen), findsOneWidget);
        expect(share.shared, hasLength(1));
      });
    });

    testWidgets('a wish pinned out of its days opens the person page', (
      tester,
    ) async {
      const lea = Birthday(
        id: 'lea',
        name: 'Léa',
        surname: 'Martin',
        date: BirthDate(month: 3, day: 12),
      );
      final share = FakeShareService();
      await mockNetworkImages(() async {
        await tester.pumpApp(
          auth: FakeAuthRepository(user: MockUser()),
          birthdays: const [lea],
          shortcuts: FakeAppShortcutService(launch: 'wish:lea'),
          share: share,
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 4, 2, 9)),
          ],
        );
        await tester.settleApp();

        expect(find.byType(PersonScreen), findsOneWidget);
        expect(share.shared, isEmpty);
      });
    });

    testWidgets('a wish out of its days waits for the list, then opens the '
        'person page', (tester) async {
      const lea = Birthday(
        id: 'lea',
        name: 'Léa',
        surname: 'Martin',
        date: BirthDate(month: 3, day: 12),
      );
      final birthdays = LateBirthdayRepository();
      final share = FakeShareService();
      await mockNetworkImages(() async {
        await tester.pumpApp(
          auth: FakeAuthRepository(user: MockUser()),
          birthdayRepository: birthdays,
          shortcuts: FakeAppShortcutService(launch: 'wish:lea'),
          share: share,
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 4, 2, 9)),
          ],
        );
        // Le carnet charge : son squelette pulse, rien ne se pose.
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(PersonScreen), findsNothing);

        birthdays.emit(const [lea]);
        await tester.settleApp();

        expect(find.byType(PersonScreen), findsOneWidget);
        expect(share.shared, isEmpty);
      });
    });

    testWidgets('drops a wish absent from the loaded list', (tester) async {
      const lea = Birthday(
        id: 'lea',
        name: 'Léa',
        surname: 'Martin',
        date: BirthDate(month: 3, day: 12),
      );
      const tom = Birthday(
        id: 'tom',
        name: 'Tom',
        surname: '',
        date: BirthDate(month: 3, day: 12),
      );
      final birthdays = LateBirthdayRepository();
      final share = FakeShareService();
      await mockNetworkImages(() async {
        await tester.pumpApp(
          auth: FakeAuthRepository(user: MockUser()),
          birthdayRepository: birthdays,
          shortcuts: FakeAppShortcutService(launch: 'wish:tom'),
          share: share,
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 3, 12, 9)),
          ],
        );
        // Le carnet charge : son squelette pulse, rien ne se pose.
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        birthdays.emit(const [lea]);
        await tester.settleApp();

        // Tom revient plus tard (un autre appareil) : la demande est tombée.
        birthdays.emit(const [lea, tom]);
        await tester.settleApp();

        expect(share.shared, isEmpty);
      });
    });

    testWidgets('sets « Souhaiter à … » first on the birthday', (tester) async {
      const lea = Birthday(
        id: 'lea',
        name: 'Léa',
        surname: 'Martin',
        date: BirthDate(month: 3, day: 12),
      );
      final shortcuts = FakeAppShortcutService();
      await mockNetworkImages(() async {
        await tester.pumpApp(
          auth: FakeAuthRepository(user: MockUser()),
          birthdays: const [lea],
          shortcuts: shortcuts,
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 3, 12, 9)),
          ],
        );
        await tester.settleApp();

        expect(shortcuts.sets.last.first.label, 'Souhaiter à Léa');
      });
    });

    testWidgets('sets none while signed out', (tester) async {
      final shortcuts = FakeAppShortcutService();
      await tester.pumpApp(auth: FakeAuthRepository(), shortcuts: shortcuts);
      await tester.settleApp();

      expect(shortcuts.sets.last, isEmpty);
    });
  });
}
