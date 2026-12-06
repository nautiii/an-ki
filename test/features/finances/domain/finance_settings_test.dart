import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const settings = FinanceSettings(
    labelRules: {'primeur du coin': 'Courses'},
    excludedCategories: {'Virements internes'},
  );

  test('finds the category chosen for a label, accents and case aside', () {
    expect(settings.categoryFor('Primeur  du CÔIN'), 'Courses');
    expect(settings.categoryFor('Kiosque'), isNull);
  });

  test('an empty label has no category, even under an empty rule', () {
    const withEmptyRule = FinanceSettings(labelRules: {'': 'Courses'});

    expect(withEmptyRule.categoryFor(''), isNull);
    expect(withEmptyRule.categoryFor('  '), isNull);
  });

  test('knows the categories left out of the budget', () {
    expect(settings.isExcluded('Virements internes'), isTrue);
    expect(settings.isExcluded('virements internes'), isFalse);
  });

  test('compares by value', () {
    expect(
      settings,
      const FinanceSettings(
        excludedCategories: {'Virements internes'},
        labelRules: {'primeur du coin': 'Courses'},
      ),
    );
    expect(
      settings.copyWith(lastImportAt: DateTime(2026, 11, 29)),
      isNot(settings),
    );
    expect(settings.copyWith(), settings);
  });
}
