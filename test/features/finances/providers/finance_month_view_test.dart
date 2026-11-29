import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/finance_vault.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/providers/finance_month_view.dart';
import 'package:an_ki/features/finances/providers/finance_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/finance_fakes.dart';

const november = MonthId(year: 2026, month: 11);
const october = MonthId(year: 2026, month: 10);
const august = MonthId(year: 2026, month: 8);

FinanceOperation op(
  String id,
  int month,
  int day,
  int cents,
  String category,
) => FinanceOperation(
  id: id,
  day: DateTime(2026, month, day),
  amountCents: cents,
  label: id,
  category: category,
);

void main() {
  late RecordingFinanceRepository repository;
  late FakeFinanceKeyStore keys;

  ProviderContainer makeContainer({DateTime? today}) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        financeRepositoryProvider.overrideWithValue(repository),
        financeKeyStoreProvider.overrideWithValue(keys),
        todayProvider.overrideWithValue(today ?? DateTime(2026, 11, 12)),
      ],
    );
    container
      ..listen(financeMonthViewProvider, (_, _) {})
      ..listen(financeCategoriesProvider, (_, _) {});
    return container;
  }

  Future<FinanceMonthView?> view(ProviderContainer container) async {
    await container.read(financeVaultProvider.future);
    await container.read(financeSettingsProvider.future);
    return container.read(financeMonthViewProvider).requireValue;
  }

  setUp(() {
    repository = RecordingFinanceRepository(
      months: {
        november: FinanceMonth(
          id: november,
          operations: [
            op('n1', 11, 10, -3000, 'Loisirs'),
            op('n2', 11, 2, -1000, 'Alimentation'),
            op('n3', 11, 1, 210000, 'Revenus'),
          ],
        ),
        october: FinanceMonth(
          id: october,
          operations: [
            op('o1', 10, 5, -500, 'Alimentation'),
            op('o2', 10, 20, -9500, 'Alimentation'),
          ],
        ),
        august: FinanceMonth(
          id: august,
          operations: [op('a1', 8, 1, -100, 'Loisirs')],
        ),
      },
      keyId: 'k1',
      settings: const FinanceSettings(labelRules: {'kiosque': 'Presse'}),
    );
    keys = FakeFinanceKeyStore(keys: {'u1': financeKey('k1')});
  });

  test('shows the latest month, against October up to the same day', () async {
    final container = makeContainer();
    final shown = await view(container);

    expect(shown?.month, november);
    expect(shown?.earlier, october);
    expect(shown?.later, isNull);
    expect(shown?.isCurrent, isTrue);
    expect(shown?.summary.expenseCents, 4000);
    expect(shown?.summary.incomeCents, 210000);
    expect(shown?.previousSpending, 500);
    expect(shown?.days.map((day) => day.day.day), [10, 2, 1]);
    expect(shown?.unreadableMonths, 0);
  });

  test('a chosen month, with its neighbours that have operations', () async {
    final container = makeContainer();
    await view(container);

    container.read(selectedFinanceMonthProvider.notifier).show(october);
    final shown = container.read(financeMonthViewProvider).requireValue;

    expect(shown?.month, october);
    expect(shown?.earlier, august);
    expect(shown?.later, november);
    expect(shown?.isCurrent, isFalse);
    // Septembre est vide : rien à comparer.
    expect(shown?.previousSpending, isNull);
  });

  test('a chosen month without operations falls back to the latest', () async {
    final container = makeContainer();
    await view(container);

    container
        .read(selectedFinanceMonthProvider.notifier)
        .show(const MonthId(year: 2025, month: 1));

    expect(
      container.read(financeMonthViewProvider).requireValue?.month,
      november,
    );
  });

  test('filters the list by category, until the month changes', () async {
    final container = makeContainer();
    await view(container);

    container.read(financeCategoryFilterProvider.notifier).toggle('Loisirs');
    var shown = container.read(financeMonthViewProvider).requireValue;
    expect(shown?.category, 'Loisirs');
    expect(shown?.days.expand((day) => day.operations).map((op) => op.id), [
      'n1',
    ]);
    // Le bilan reste celui du mois entier.
    expect(shown?.summary.expenseCents, 4000);

    container.read(selectedFinanceMonthProvider.notifier).show(october);
    shown = container.read(financeMonthViewProvider).requireValue;
    expect(shown?.category, isNull);

    container.read(financeCategoryFilterProvider.notifier)
      ..toggle('Alimentation')
      ..toggle('Alimentation');
    expect(container.read(financeCategoryFilterProvider), isNull);
  });

  test('says how many months cannot be read here', () async {
    repository = RecordingFinanceRepository(
      months: {
        november: FinanceMonth(
          id: november,
          operations: [op('n1', 11, 1, -1, 'X')],
        ),
      },
      keyId: 'k1',
      foreign: {october, august},
    );
    final container = makeContainer();

    expect((await view(container))?.unreadableMonths, 2);
  });

  test('nothing readable: no month to show', () async {
    keys.keys.clear();
    final container = makeContainer();

    expect(await view(container), isNull);
    expect(container.read(financeVaultProvider).value?.isForeign, isTrue);
  });

  test('a key that cannot be read is an error, not an empty vault', () async {
    keys.failure = FinanceFailure.keyStorage;
    final container = makeContainer();
    container.listen(financeVaultProvider, (_, _) {});
    await pumpEventQueue();

    expect(
      container.read(financeMonthViewProvider).error,
      FinanceFailure.keyStorage,
    );
  });

  test('signed out, an empty vault and default settings', () async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        currentUidProvider.overrideWithValue(null),
        financeRepositoryProvider.overrideWithValue(repository),
        financeKeyStoreProvider.overrideWithValue(keys),
      ],
    );
    container
      ..listen(financeVaultProvider, (_, _) {})
      ..listen(financeSettingsProvider, (_, _) {});

    expect(
      await container.read(financeVaultProvider.future),
      FinanceVault.empty,
    );
    expect(
      await container.read(financeSettingsProvider.future),
      FinanceSettings.empty,
    );
  });

  test('lists the categories one can choose', () async {
    final container = makeContainer();
    await view(container);

    expect(container.read(financeCategoriesProvider), [
      'Alimentation',
      'Loisirs',
      'Presse',
      'Revenus',
    ]);
  });
}
