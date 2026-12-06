import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/domain/recategorization.dart';
import 'package:flutter_test/flutter_test.dart';

const november = MonthId(year: 2026, month: 11);
const october = MonthId(year: 2026, month: 10);

FinanceOperation op(
  String id,
  String label, {
  String category = 'Alimentation',
  int month = 11,
}) => FinanceOperation(
  id: id,
  day: DateTime(2026, month, 2),
  amountCents: -100,
  label: label,
  category: category,
  subcategory: 'Supermarché',
);

final months = {
  november: FinanceMonth(
    id: november,
    operations: [op('a', 'Primeur du coin'), op('b', 'Kiosque')],
  ),
  october: FinanceMonth(
    id: october,
    operations: [op('c', 'PRIMEUR DU CÔIN', month: 10)],
  ),
};

RecategorizationPlan recategorize({
  String operation = 'a',
  String category = 'Courses',
  bool applyToLabel = false,
  bool counted = true,
  FinanceSettings settings = FinanceSettings.empty,
}) => planRecategorization(
  months: months,
  settings: settings,
  operation: months.values
      .expand((month) => month.operations)
      .firstWhere((candidate) => candidate.id == operation),
  category: category,
  applyToLabel: applyToLabel,
  counted: counted,
);

void main() {
  test('moves one operation, which loses the bank subcategory', () {
    final plan = recategorize(category: ' Courses ');

    expect(plan.changedMonths, [
      FinanceMonth(
        id: november,
        operations: [
          op('a', 'Primeur du coin').withCategory('Courses'),
          op('b', 'Kiosque'),
        ],
      ),
    ]);
    expect(plan.settings, isNull);
  });

  test('moves every operation of the label, and remembers it', () {
    final plan = recategorize(applyToLabel: true);

    expect(plan.changedMonths.map((month) => month.id), [november, october]);
    expect(plan.changedMonths.last.operations.single.category, 'Courses');
    expect(plan.settings?.labelRules, {'primeur du coin': 'Courses'});
  });

  test('without the label, an existing rule stays', () {
    const settings = FinanceSettings(labelRules: {'primeur du coin': 'Marché'});
    final plan = recategorize(settings: settings);

    expect(plan.settings, isNull);
    expect(plan.changedMonths.single.id, november);
  });

  test('back to « à catégoriser » for a label forgets its rule', () {
    final plan = recategorize(
      category: '',
      applyToLabel: true,
      settings: const FinanceSettings(labelRules: {'primeur du coin': 'X'}),
    );

    expect(plan.settings?.labelRules, isEmpty);
    expect(
      plan.changedMonths
          .expand((month) => month.operations)
          .where((operation) => operation.category.isEmpty),
      hasLength(2),
    );
  });

  test('leaves a category out of the budget, or brings it back', () {
    final out = recategorize(category: 'Alimentation', counted: false);
    expect(out.changedMonths, isEmpty);
    expect(out.settings?.excludedCategories, {'Alimentation'});

    final back = recategorize(
      category: 'Alimentation',
      settings: const FinanceSettings(excludedCategories: {'Alimentation'}),
    );
    expect(back.settings?.excludedCategories, isEmpty);
  });

  test('changing nothing writes nothing', () {
    expect(recategorize(category: 'Alimentation').isEmpty, isTrue);
  });

  test('an operation without a label moves alone, with no rule', () {
    final first = op('x', '');
    final plan = planRecategorization(
      months: {
        november: FinanceMonth(id: november, operations: [first, op('y', '')]),
      },
      settings: FinanceSettings.empty,
      operation: first,
      category: 'Courses',
      applyToLabel: true,
      counted: true,
    );

    expect(
      plan.changedMonths.single.operations.map(
        (operation) => operation.category,
      ),
      ['Courses', 'Alimentation'],
    );
    expect(plan.settings, isNull);
  });
}
