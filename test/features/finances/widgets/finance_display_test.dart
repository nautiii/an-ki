import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/widgets/finance_display.dart';
import 'package:an_ki/features/finances/widgets/finance_failure_text.dart';
import 'package:an_ki/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/test_harness.dart';

void main() {
  testWidgets('writes euros the French way, in a space Outfit draws', (
    tester,
  ) async {
    final context = await tester.pumpLocalizedContext();

    expect(context.euros(123456), '1 234,56 €');
    expect(context.euros(-1250), '-12,50 €');
    expect(context.euros(210000, signed: true), '+2 100,00 €');
    expect(context.euros(-1250, signed: true), '-12,50 €');
    expect(context.euros(0, signed: true), '0,00 €');
    expect(context.euros(123456).contains(' '), isFalse);
  });

  testWidgets('names months, days and categories', (tester) async {
    final context = await tester.pumpLocalizedContext();
    const november = MonthId(year: 2026, month: 11);

    expect(context.monthTitle(november), 'Novembre 2026');
    expect(context.monthName(november), 'novembre');
    expect(
      context.operationDay(DateTime(2026, 11, 20)),
      'Vendredi 20 novembre',
    );
    expect(context.shortDate(DateTime(2026, 11, 3)), '3 novembre');
    expect(context.categoryName(''), 'À catégoriser');
    expect(context.categoryName('Loisirs'), 'Loisirs');
    expect(context.operationLabel(''), 'Opération sans libellé');
    expect(context.operationLabel('Kiosque'), 'Kiosque');
  });

  test('every failure has its words, the unexpected the generic ones', () {
    final l10n = lookupAppLocalizations(const Locale('fr'));
    final texts = {
      for (final failure in FinanceFailure.values)
        failure: financeFailureText(l10n, failure),
    };

    expect(texts[FinanceFailure.signedOut], l10n.errorUnknown);
    expect(
      texts.entries
          .where((entry) => entry.key != FinanceFailure.signedOut)
          .map((entry) => entry.value)
          .toSet(),
      hasLength(FinanceFailure.values.length - 1),
    );
    expect(financeFailureText(l10n, Exception('?')), l10n.errorUnknown);
  });
}
