import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/core/services/biometric_service.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/domain/finance_lock.dart';
import 'package:an_ki/features/finances/providers/finance_lock_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

void main() {
  late FakeBiometricService biometrics;
  late DateTime now;

  ProviderContainer makeContainer() {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        biometricServiceProvider.overrideWithValue(biometrics),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    container.listen(financeLockProvider, (_, _) {});
    return container;
  }

  Future<FinanceLockController> lock(ProviderContainer container) async {
    await container.read(financeLockProvider.future);
    return container.read(financeLockProvider.notifier);
  }

  setUp(() {
    biometrics = FakeBiometricService();
    now = DateTime(2026, 11, 29, 10);
  });

  test('starts closed, on a phone with a screen lock', () async {
    final container = makeContainer();

    expect(
      await container.read(financeLockProvider.future),
      const FinanceLock(deviceSecure: true),
    );
  });

  test('opens with the device prompt, showing the reason given', () async {
    final container = makeContainer();
    final controller = await lock(container);

    expect(await controller.unlock(reason: 'Déverrouillez Finances'), isTrue);

    expect(biometrics.deviceReasons, ['Déverrouillez Finances']);
    expect(container.read(financeLockProvider).value?.unlocked, isTrue);
  });

  test('stays closed when the prompt fails or is dismissed', () async {
    biometrics.deviceAuthenticates = false;
    final container = makeContainer();
    final controller = await lock(container);

    expect(await controller.unlock(reason: 'r'), isFalse);
    expect(container.read(financeLockProvider).value?.unlocked, isFalse);
  });

  test('never opens without a screen lock, and rechecks it', () async {
    biometrics.deviceSecure = false;
    final container = makeContainer();
    final controller = await lock(container);

    expect(await controller.unlock(reason: 'r'), isFalse);
    expect(biometrics.deviceReasons, isEmpty);

    biometrics.deviceSecure = true;
    controller.recheckDevice();
    expect(
      (await container.read(financeLockProvider.future)).deviceSecure,
      isTrue,
    );
  });

  test('closes on demand', () async {
    final container = makeContainer();
    final controller = await lock(container);
    await controller.unlock(reason: 'r');

    controller.lock();

    expect(container.read(financeLockProvider).value?.unlocked, isFalse);
  });

  test('stays open after less than five minutes away', () async {
    final container = makeContainer();
    final controller = await lock(container);
    await controller.unlock(reason: 'r');

    controller.backgrounded();
    now = now.add(const Duration(minutes: 4));
    controller.resumed();

    expect(
      container.read(financeLockProvider).value,
      const FinanceLock(deviceSecure: true, unlocked: true),
    );
  });

  test(
    'closes after five minutes away, counted from the first leave',
    () async {
      final container = makeContainer();
      final controller = await lock(container);
      await controller.unlock(reason: 'r');

      controller.backgrounded();
      now = now.add(const Duration(minutes: 3));
      // L'onglet caché, puis l'app en arrière-plan : le premier départ compte.
      controller.backgrounded();
      now = now.add(const Duration(minutes: 2));
      controller.resumed();

      expect(container.read(financeLockProvider).value?.unlocked, isFalse);
    },
  );

  test('a closed lock has nothing to note away', () async {
    final container = makeContainer();
    final controller = await lock(container);

    controller.backgrounded();

    expect(container.read(financeLockProvider).value?.backgroundedAt, isNull);
  });

  test('closes again when the account changes', () async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        currentUidProvider.overrideWith((ref) => ref.watch(_uid)),
        biometricServiceProvider.overrideWithValue(biometrics),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    container.listen(financeLockProvider, (_, _) {});
    final controller = await lock(container);
    await controller.unlock(reason: 'r');

    container.read(_uid.notifier).set('u2');

    expect(
      (await container.read(financeLockProvider.future)).unlocked,
      isFalse,
    );
  });

  test('only an up-to-date open lock counts as open', () async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        currentUidProvider.overrideWith((ref) => ref.watch(_uid)),
        biometricServiceProvider.overrideWithValue(biometrics),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    container.listen(financeLockProvider, (_, _) {});
    final controller = await lock(container);
    expect(isFinanceOpen(container.read(financeLockProvider)), isFalse);
    await controller.unlock(reason: 'r');
    expect(isFinanceOpen(container.read(financeLockProvider)), isTrue);

    container.read(_uid.notifier).set('u2');
    final rebuilding = container.read(financeLockProvider);

    // Pendant la reconstruction, l'ancien « ouvert » se lit encore, mais ne
    // compte pas.
    expect(rebuilding.value?.unlocked, isTrue);
    expect(isFinanceOpen(rebuilding), isFalse);
    expect(isFinanceOpen(null), isFalse);
  });
}

final _uid = NotifierProvider<_Uid, String?>(_Uid.new);

class _Uid extends Notifier<String?> {
  @override
  String? build() => 'u1';

  void set(String? uid) => state = uid;
}
