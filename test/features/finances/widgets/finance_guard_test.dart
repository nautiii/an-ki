import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/core/services/biometric_service.dart';
import 'package:an_ki/core/services/screen_privacy_service.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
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

void main() {
  late FakeBiometricService biometrics;
  late FakeScreenPrivacyService privacy;
  late DateTime now;

  Future<void> pumpGuard(WidgetTester tester) async {
    await tester.pumpHarness(
      const _Tab(),
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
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
}
