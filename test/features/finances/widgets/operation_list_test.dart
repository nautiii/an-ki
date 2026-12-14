import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/widgets/operation_list.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/test_harness.dart';

FinanceOperation operation(String label) => FinanceOperation(
  id: 'o',
  day: DateTime(2026, 11, 3),
  amountCents: -250,
  label: label,
  category: 'Presse',
);

void main() {
  testWidgets('shows the label and the category of an operation', (
    tester,
  ) async {
    await tester.pumpHarness(OperationTile(operation: operation('Kiosque')));

    expect(tester.widget<Text>(find.text('Kiosque')).style, isNull);
    expect(find.text('Presse'), findsOneWidget);
  });

  testWidgets('an operation without a label says so, in a quieter color', (
    tester,
  ) async {
    await tester.pumpHarness(OperationTile(operation: operation('')));

    final scheme = Theme.of(tester.element(find.byType(OperationTile)))
        .colorScheme;
    expect(
      tester.widget<Text>(find.text('Opération sans libellé')).style?.color,
      scheme.onSurfaceVariant,
    );
  });
}
