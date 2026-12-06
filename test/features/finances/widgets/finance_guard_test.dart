import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/core/services/biometric_service.dart';
import 'package:an_ki/core/services/screen_privacy_service.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/domain/finance_lock.dart';
import 'package:an_ki/features/finances/providers/finance_lock_controller.dart';
import 'package:an_ki/features/finances/widgets/finance_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';
import '../../../support/finance_fakes.dart';
import '../../../support/test_harness.dart';

/// La garde autour d'un contenu, montrée ou cachée comme un onglet.
class _Tab extends StatefulWidget {
  const _Tab();

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool visible = true;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextButton(
        onPressed: () => setState(() => visible = !visible),
        child: const Text('Basculer'),
      ),
      Expanded(
        child: TickerMode(
          enabled: visible,
          child: const FinanceGuard(child: Text('Montants')),
        ),
      ),
    ],
  );
}

/// Ouvre une feuille de Finances.
class _SheetOpener extends StatelessWidget {
  const _SheetOpener();

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: () => showFinanceSheet(context, (_) => const Text('Montant')),
    child: const Text('Ouvrir'),
  );
}

void main() {
  late FakeBiometricService biometrics;
  late FakeScreenPrivacyService privacy;
  late DateTime now;

  Future<void> pumpGuard(
    WidgetTester tester, {
    Widget host = const _Tab(),
  }) async {
    await tester.pumpHarness(
      host,
      overrides: [
        currentUidProvider.overrideWith((ref) => ref.watch(_uid)),
        biometricServiceProvider.overrideWithValue(biometrics),
        screenPrivacyServiceProvider.overrideWithValue(privacy),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(FinanceGuard)));

  Future<void> lifecycle(WidgetTester tester, AppLifecycleState state) async {
    tester.binding.handleAppLifecycleStateChanged(state);
    await tester.pump();
  }

  setUp(() {
    biometrics = FakeBiometricService();
    privacy = FakeScreenPrivacyService();
    now = DateTime(2026, 11, 29, 10);
  });

  testWidgets('protects the window while the tab shows, frees it hidden', (
    tester,
  ) async {
    await pumpGuard(tester);
    expect(privacy.calls, [true]);

    await tester.tap(find.text('Basculer'));
    await tester.pump();
    expect(privacy.calls, [true, false]);

    await tester.tap(find.text('Basculer'));
    await tester.pump();
    expect(privacy.secured, isTrue);
  });

  testWidgets('frees the window when it leaves', (tester) async {
    await pumpGuard(tester);

    await tester.pumpWidget(const SizedBox());

    expect(privacy.calls.last, isFalse);
  });

  testWidgets('asks to unlock once per visit', (tester) async {
    biometrics.deviceAuthenticates = false;
    await pumpGuard(tester);
    expect(biometrics.deviceReasons, ['Déverrouillez Finances']);

    // Revenue après un autre onglet : une nouvelle visite.
    await tester.tap(find.text('Basculer'));
    await tester.pump();
    await tester.tap(find.text('Basculer'));
    await tester.pumpAndSettle();
    expect(biometrics.deviceReasons, hasLength(2));
  });

  testWidgets('a prompt dismissed through another screen does not come back '
      'by itself', (tester) async {
    biometrics.deviceAuthenticates = false;
    await pumpGuard(tester);
    expect(biometrics.deviceReasons, hasLength(1));

    // Le code du téléphone s'ouvre dans une autre activité : l'app passe en
    // arrière-plan, puis revient, invite annulée.
    await lifecycle(tester, AppLifecycleState.inactive);
    await lifecycle(tester, AppLifecycleState.hidden);
    await lifecycle(tester, AppLifecycleState.inactive);
    await lifecycle(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(biometrics.deviceReasons, hasLength(1));
  });

  testWidgets('relocks after five minutes in the background', (tester) async {
    await pumpGuard(tester);
    final container = containerOf(tester);
    expect(container.read(financeLockProvider).value?.unlocked, isTrue);

    await lifecycle(tester, AppLifecycleState.inactive);
    await lifecycle(tester, AppLifecycleState.hidden);
    await lifecycle(tester, AppLifecycleState.paused);
    now = now.add(const Duration(minutes: 6));
    biometrics.deviceAuthenticates = false;
    await lifecycle(tester, AppLifecycleState.hidden);
    await lifecycle(tester, AppLifecycleState.inactive);
    await lifecycle(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(container.read(financeLockProvider).value?.unlocked, isFalse);
    // Refermé par le délai : l'invite revient d'elle-même.
    expect(biometrics.deviceReasons, hasLength(2));
  });

  testWidgets('veils the content while the app loses the focus', (
    tester,
  ) async {
    await pumpGuard(tester);
    expect(find.byIcon(Icons.lock_rounded), findsNothing);

    await lifecycle(tester, AppLifecycleState.inactive);
    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);

    await lifecycle(tester, AppLifecycleState.resumed);
    expect(find.byIcon(Icons.lock_rounded), findsNothing);
  });

  testWidgets('a confirmed unlock vibrates', (tester) async {
    final haptics = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments as String);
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
    await pumpGuard(tester);

    expect(haptics, contains('HapticFeedbackType.mediumImpact'));
  });

  group('a sheet opened from Finances', () {
    /// Finances ouvert, la feuille à l'écran.
    ProviderContainer containerOfSheet(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(_SheetOpener)));

    Future<FinanceLockController> openSheet(
      WidgetTester tester, {
      Widget host = const _SheetOpener(),
    }) async {
      await pumpGuard(tester, host: host);
      final container = containerOfSheet(tester);
      await container.read(financeLockProvider.future);
      final lock = container.read(financeLockProvider.notifier);
      await lock.unlock(reason: 'Ouvrir Finances');
      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();
      expect(find.text('Montant'), findsOneWidget);
      return lock;
    }

    testWidgets('does not stay open while Finances is closed', (tester) async {
      await pumpGuard(tester, host: const _SheetOpener());

      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();

      expect(find.text('Montant'), findsNothing);
    });

    testWidgets('closes when the account changes', (tester) async {
      await openSheet(tester);

      containerOfSheet(tester).read(_uid.notifier).set('u2');
      await tester.pumpAndSettle();

      expect(find.text('Montant'), findsNothing);
    });

    testWidgets('closes as soon as Finances locks', (tester) async {
      final lock = await openSheet(tester);

      lock.lock();
      await tester.pumpAndSettle();

      expect(find.text('Montant'), findsNothing);
    });

    testWidgets('stays through a short absence', (tester) async {
      final lock = await openSheet(tester);

      lock.backgrounded();
      now = now.add(const Duration(minutes: 2));
      lock.resumed();
      await tester.pumpAndSettle();

      expect(find.text('Montant'), findsOneWidget);
    });

    testWidgets('stays through a short trip out of the app', (tester) async {
      // La garde de l'écran sous la feuille, comme dans l'app : l'absence
      // notée en arrière-plan laisse Finances ouvert.
      await openSheet(tester, host: const FinanceGuard(child: _SheetOpener()));
      final container = containerOfSheet(tester);

      await lifecycle(tester, AppLifecycleState.inactive);
      await lifecycle(tester, AppLifecycleState.hidden);
      expect(
        container.read(financeLockProvider).value?.backgroundedAt,
        isNotNull,
      );
      now = now.add(const Duration(minutes: 2));
      await lifecycle(tester, AppLifecycleState.inactive);
      await lifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Montant'), findsOneWidget);
      expect(find.byIcon(Icons.lock_rounded), findsNothing);
    });

    testWidgets('closes on return after five minutes away', (tester) async {
      final lock = await openSheet(tester);

      lock.backgrounded();
      now = now.add(relockAfter);
      lock.resumed();
      await tester.pumpAndSettle();

      expect(find.text('Montant'), findsNothing);
    });

    testWidgets('is veiled while the app loses the focus', (tester) async {
      await openSheet(tester);

      await lifecycle(tester, AppLifecycleState.inactive);
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);

      await lifecycle(tester, AppLifecycleState.resumed);
      expect(find.byIcon(Icons.lock_rounded), findsNothing);
      expect(find.text('Montant'), findsOneWidget);
    });
  });
}

/// Le compte connecté, que les tests changent.
final _uid = NotifierProvider<_Uid, String?>(_Uid.new);

class _Uid extends Notifier<String?> {
  @override
  String? build() => 'u1';

  void set(String? uid) => state = uid;
}
