import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/domain/month_summary.dart';
import 'package:flutter_test/flutter_test.dart';

var _ids = 0;

FinanceOperation op(int cents, String category, {int day = 10}) =>
    FinanceOperation(
      id: 'op${_ids++}',
      day: DateTime(2026, 11, day),
      amountCents: cents,
      label: category,
      category: category,
    );

void main() {
  test('each category counts for its sum: refunds reduce its spending', () {
    final summary = summarizeMonth([
      op(-5000, 'Alimentation'),
      op(-2000, 'Alimentation'),
      op(1000, 'Alimentation'),
      op(-3000, 'Loisirs'),
      op(210000, 'Revenus'),
      op(-500, ''),
    ], FinanceSettings.empty);

    expect(summary.expenseCents, 9500);
    expect(summary.incomeCents, 210000);
    expect(summary.balanceCents, 200500);
    expect(summary.expenses, const [
      CategoryTotal(category: 'Alimentation', netCents: -6000, count: 3),
      CategoryTotal(category: 'Loisirs', netCents: -3000, count: 1),
      CategoryTotal(category: '', netCents: -500, count: 1),
    ]);
    expect(summary.incomes, const [
      CategoryTotal(category: 'Revenus', netCents: 210000, count: 1),
    ]);
    expect(summary.excluded, isEmpty);
  });

  test('a category left out of the budget counts in neither total', () {
    final summary = summarizeMonth([
      op(-100000, 'Virements internes'),
      op(-2000, 'Loisirs'),
    ], const FinanceSettings(excludedCategories: {'Virements internes'}));

    expect(summary.expenseCents, 2000);
    expect(summary.incomeCents, 0);
    expect(summary.excluded, const [
      CategoryTotal(
        category: 'Virements internes',
        netCents: -100000,
        count: 1,
      ),
    ]);
  });

  test('a category whose sum is zero appears nowhere', () {
    final summary = summarizeMonth([
      op(-2000, 'Shopping'),
      op(2000, 'Shopping'),
    ], FinanceSettings.empty);

    expect(summary.expenses, isEmpty);
    expect(summary.incomes, isEmpty);
    expect(summary.expenseCents, 0);
  });

  test('ties are sorted by name', () {
    final summary = summarizeMonth([
      op(-100, 'Loisirs'),
      op(-100, 'Alimentation'),
    ], FinanceSettings.empty);

    expect(summary.expenses.map((total) => total.category), [
      'Alimentation',
      'Loisirs',
    ]);
  });

  test('throughDay keeps the operations up to that day', () {
    final summary = summarizeMonth(
      [op(-100, 'A', day: 3), op(-200, 'A', day: 4), op(-400, 'A', day: 5)],
      FinanceSettings.empty,
      throughDay: 4,
    );

    expect(summary.expenseCents, 300);
  });

  group('previousMonthSpending', () {
    final previous = [op(-100, 'A', day: 3), op(-900, 'A', day: 30)];
    const november = MonthId(year: 2026, month: 11);

    test('compares the current month with the same day of the one before', () {
      expect(
        previousMonthSpending(
          month: november,
          previous: previous,
          settings: FinanceSettings.empty,
          today: DateTime(2026, 11, 12),
        ),
        100,
      );
    });

    test('compares a past month with the whole month before', () {
      expect(
        previousMonthSpending(
          month: november,
          previous: previous,
          settings: FinanceSettings.empty,
          today: DateTime(2026, 12, 2),
        ),
        1000,
      );
    });

    test('says nothing without operations the month before', () {
      expect(
        previousMonthSpending(
          month: november,
          previous: const [],
          settings: FinanceSettings.empty,
          today: DateTime(2026, 11, 12),
        ),
        isNull,
      );
    });
  });
}
