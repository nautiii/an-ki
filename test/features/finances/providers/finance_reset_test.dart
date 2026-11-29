import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/providers/finance_editor.dart';
import 'package:an_ki/features/finances/providers/finance_providers.dart';
import 'package:an_ki/features/finances/providers/finance_reset.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/finance_fakes.dart';

const november = MonthId(year: 2026, month: 11);
const october = MonthId(year: 2026, month: 10);

final kiosk = FinanceOperation(
  id: 'k',
  day: DateTime(2026, 11, 3),
  amountCents: -250,
  label: 'Kiosque',
  category: 'Presse',
);

void main() {
  late RecordingFinanceRepository repository;
  late FakeFinanceKeyStore keys;

  ProviderContainer makeContainer({String? uid = 'u1'}) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        currentUidProvider.overrideWithValue(uid),
        financeRepositoryProvider.overrideWithValue(repository),
        financeKeyStoreProvider.overrideWithValue(keys),
        clockProvider.overrideWithValue(() => DateTime(2026, 11, 29)),
      ],
    );
    container
      ..listen(financeVaultProvider, (_, _) {})
      ..listen(financeSettingsProvider, (_, _) {})
      ..listen(financeEditorProvider, (_, _) {})
      ..listen(financeResetProvider, (_, _) {});
    return container;
  }

  FinanceReset reset(ProviderContainer container) =>
      container.read(financeResetProvider.notifier);

  setUp(() {
    repository = RecordingFinanceRepository(
      months: {
        november: FinanceMonth(id: november, operations: [kiosk]),
      },
      keyId: 'k1',
      foreign: {october},
    );
    keys = FakeFinanceKeyStore(keys: {'u1': financeKey('k1')});
  });

  group('eraseUnreadable', () {
    test(
      'erases the months sealed elsewhere, keeps the rest and the key',
      () async {
        final container = makeContainer();
        await container.read(financeVaultProvider.future);

        expect(await reset(container).eraseUnreadable(), isTrue);

        expect(repository.deletedMonths, [october]);
        expect(repository.months.keys, [november]);
        expect(repository.erasedUids, isEmpty);
        expect(keys.keys['u1'], financeKey('k1'));
      },
    );

    test('offline, fails at once and erases nothing', () async {
      repository.offline = true;
      final container = makeContainer();
      await container.read(financeVaultProvider.future);

      expect(await reset(container).eraseUnreadable(), isFalse);

      expect(
        container.read(financeResetProvider).error,
        FinanceFailure.storage,
      );
      expect(repository.deletedMonths, isEmpty);
      expect(keys.keys['u1'], financeKey('k1'));
    });

    test('when the server refuses, says so and keeps the key', () async {
      repository.writeFailure = FinanceFailure.storage;
      final container = makeContainer();
      await container.read(financeVaultProvider.future);

      expect(await reset(container).eraseUnreadable(), isFalse);

      expect(
        container.read(financeResetProvider).error,
        FinanceFailure.storage,
      );
      expect(keys.keys['u1'], financeKey('k1'));
    });
  });

  group('startOver', () {
    test('erases everything, then the key of this phone', () async {
      final container = makeContainer();

      expect(await reset(container).startOver(), isTrue);

      expect(repository.erasedUids, ['u1']);
      expect(repository.months, isEmpty);
      expect(keys.keys, isEmpty);
    });

    test('works even when the key of this phone cannot be read', () async {
      keys.readFailure = FinanceFailure.keyStorage;
      final container = makeContainer();
      await pumpEventQueue();
      expect(container.read(financeVaultProvider).hasError, isTrue);

      expect(await reset(container).startOver(), isTrue);

      expect(repository.erasedUids, ['u1']);
      // L'entrée abîmée partie, le coffre se relit, vide.
      await pumpEventQueue();
      expect(container.read(financeVaultProvider).value?.isEmpty, isTrue);
    });

    test('offline, fails at once, erases nothing and keeps the key', () async {
      repository.offline = true;
      final container = makeContainer();

      expect(await reset(container).startOver(), isFalse);

      expect(
        container.read(financeResetProvider).error,
        FinanceFailure.storage,
      );
      expect(repository.erasedUids, isEmpty);
      expect(keys.keys['u1'], financeKey('k1'));
      // La clé relue avant la fin du test.
      await pumpEventQueue();
    });

    test('a key that cannot be forgotten after the erase is published, and '
        'the key is read again', () async {
      final container = makeContainer();
      await container.read(financeVaultProvider.future);
      keys.failure = FinanceFailure.keyStorage;

      expect(await reset(container).startOver(), isFalse);

      expect(repository.erasedUids, ['u1']);
      expect(
        container.read(financeResetProvider).error,
        FinanceFailure.keyStorage,
      );
      await pumpEventQueue();
      expect(container.read(financeVaultProvider).hasError, isTrue);
    });

    test('a category change pending offline does not block it', () async {
      repository.serverAck = Completer<void>();
      final container = makeContainer();
      await container.read(financeVaultProvider.future);
      await container.read(financeSettingsProvider.future);
      unawaited(
        container
            .read(financeEditorProvider.notifier)
            .recategorize(
              kiosk,
              category: 'Journaux',
              applyToLabel: false,
              counted: true,
            ),
      );
      await pumpEventQueue();
      expect(container.read(financeEditorProvider).isLoading, isTrue);

      expect(await reset(container).startOver(), isTrue);
      expect(repository.erasedUids, ['u1']);
    });

    test('a second reset while one runs is refused', () async {
      final container = makeContainer();

      final first = reset(container).startOver();
      expect(await reset(container).startOver(), isFalse);
      expect(await first, isTrue);
      expect(repository.erasedUids, ['u1']);
    });

    test('signed out, erases nothing', () async {
      final container = makeContainer(uid: null);

      expect(await reset(container).startOver(), isFalse);

      expect(
        container.read(financeResetProvider).error,
        FinanceFailure.signedOut,
      );
      expect(repository.erasedUids, isEmpty);
    });
  });
}
