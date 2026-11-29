import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/domain/operation_query.dart';
import 'package:flutter_test/flutter_test.dart';

FinanceOperation op(String id, int day, String category) => FinanceOperation(
  id: id,
  day: DateTime(2026, 11, day),
  amountCents: -100,
  label: id,
  category: category,
);

void main() {
  test('operationDays groups by day, newest first, in their order', () {
    final days = operationDays([
      op('a', 2, 'X'),
      op('b', 5, 'Y'),
      op('c', 2, 'Y'),
    ]);

    expect(days.map((day) => day.day.day), [5, 2]);
    expect(days.last.operations.map((operation) => operation.id), ['a', 'c']);
  });

  test('operationDays keeps one category when asked', () {
    final days = operationDays([
      op('a', 2, 'X'),
      op('b', 5, 'Y'),
      op('c', 2, 'Y'),
    ], category: 'Y');

    expect(
      days.expand((day) => day.operations).map((operation) => operation.id),
      ['b', 'c'],
    );
    expect(operationDays([op('a', 2, 'X')], category: 'Z'), isEmpty);
  });

  test('knownCategories lists every category once, without the empty one', () {
    const november = MonthId(year: 2026, month: 11);
    final categories = knownCategories(
      [
        FinanceMonth(
          id: november,
          operations: [
            op('a', 2, 'loisirs'),
            op('b', 3, 'Alimentation'),
            op('c', 4, ''),
            op('d', 5, 'Alimentation'),
          ],
        ),
      ],
      const FinanceSettings(
        labelRules: {'kiosque': 'Presse'},
        excludedCategories: {'Virements internes'},
      ),
    );

    expect(categories, [
      'Alimentation',
      'loisirs',
      'Presse',
      'Virements internes',
    ]);
  });
}
