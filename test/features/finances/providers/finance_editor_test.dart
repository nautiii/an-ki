import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/providers/finance_editor.dart';
import 'package:an_ki/features/finances/providers/finance_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/finance_fakes.dart';

const november = MonthId(year: 2026, month: 11);
const october = MonthId(year: 2026, month: 10);

FinanceOperation op(String id, String label, {int month = 11}) =>
    FinanceOperation(
      id: id,
      day: DateTime(2026, month, 3),
      amountCents: -1250,
      label: label,
      category: 'Alimentation',
    );

void main() {
  late RecordingFinanceRepository repository;
  late FakeFinanceKeyStore keys;

  ProviderContainer makeContainer() {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        financeRepositoryProvider.overrideWithValue(repository),
        financeKeyStoreProvider.overrideWithValue(keys),
        clockProvider.overrideWithValue(() => DateTime(2026, 11, 29)),
      ],
    );
    container
      ..listen(financeVaultProvider, (_, _) {})
      ..listen(financeSettingsProvider, (_, _) {})
      ..listen(financeEditorProvider, (_, _) {});
    return container;
  }

  Future<ProviderContainer> loaded() async {
    final container = makeContainer();
    await container.read(financeVaultProvider.future);
    await container.read(financeSettingsProvider.future);
    return container;
  }

  setUp(() {
    repository = RecordingFinanceRepository(
      months: {
        november: FinanceMonth(
          id: november,
          operations: [op('a', 'Primeur'), op('b', 'Kiosque')],
        ),
        october: FinanceMonth(
          id: october,
          operations: [op('c', 'Primeur', month: 10)],
        ),
      },
      keyId: 'k1',
    );
    keys = FakeFinanceKeyStore(keys: {'u1': financeKey('k1')});
  });

  group('recategorize', () {
    test('moves one operation and writes its month only', () async {
      final container = await loaded();

      await container
          .read(financeEditorProvider.notifier)
          .recategorize(
            op('a', 'Primeur'),
            category: 'Courses',
            applyToLabel: false,
            counted: true,
          );

      expect(repository.savedMonths.single.map((month) => month.id), [
        november,
      ]);
      expect(repository.months[november]?.operations.first.category, 'Courses');
      expect(repository.savedSettings, isEmpty);
      expect(container.read(financeEditorProvider), isA<AsyncData<void>>());
    });

    test('for the whole label, also remembers the rule', () async {
      final container = await loaded();

      await container
          .read(financeEditorProvider.notifier)
          .recategorize(
            op('a', 'Primeur'),
            category: 'Courses',
            applyToLabel: true,
            counted: false,
          );

      expect(repository.months[october]?.operations.single.category, 'Courses');
      expect(
        repository.settings,
        const FinanceSettings(
          labelRules: {'primeur': 'Courses'},
          excludedCategories: {'Courses'},
        ),
      );
    });

    test('changing nothing writes nothing', () async {
      final container = await loaded();

      await container
          .read(financeEditorProvider.notifier)
          .recategorize(
            op('a', 'Primeur'),
            category: 'Alimentation',
            applyToLabel: false,
            counted: true,
          );

      expect(repository.savedMonths, isEmpty);
      expect(repository.savedSettings, isEmpty);
    });

    test('a refused write is published', () async {
      repository.writeFailure = FinanceFailure.storage;
      final container = await loaded();

      await container
          .read(financeEditorProvider.notifier)
          .recategorize(
            op('a', 'Primeur'),
            category: 'Courses',
            applyToLabel: false,
            counted: true,
          );

      expect(
        container.read(financeEditorProvider).error,
        FinanceFailure.storage,
      );
    });

    test('without the key of this phone, nothing is written', () async {
      keys.keys.clear();
      final container = await loaded();

      await container
          .read(financeEditorProvider.notifier)
          .recategorize(
            op('a', 'Primeur'),
            category: 'Courses',
            applyToLabel: false,
            counted: true,
          );

      expect(
        container.read(financeEditorProvider).error,
        FinanceFailure.foreignData,
      );
      expect(repository.savedMonths, isEmpty);
    });
  });
}
