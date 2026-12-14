import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/domain/statement_import.dart';
import 'package:an_ki/features/finances/widgets/import_result_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';
import '../../../support/finance_fakes.dart';
import '../../../support/test_harness.dart';

void main() {
  Future<void> openSheet(WidgetTester tester, ImportReport report) async {
    await tester.pumpHarness(
      Builder(
        builder: (context) => FilledButton(
          onPressed: () => ImportResultSheet.show(context, report),
          child: const Text('Ouvrir'),
        ),
      ),
      overrides: [...defaultTestOverrides, unlockedFinanceLock],
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('tells what arrived, what is left, and the file to delete', (
    tester,
  ) async {
    await openSheet(
      tester,
      const ImportReport(
        read: 30,
        added: 12,
        alreadyKnown: 15,
        tooOld: 1,
        skipped: 2,
        uncategorized: 3,
        latestMonth: MonthId(year: 2026, month: 11),
      ),
    );

    expect(find.text('Relevé importé'), findsOneWidget);
    expect(find.text('12 nouvelles opérations'), findsOneWidget);
    expect(
      find.text('15 déjà connues, laissées telles quelles'),
      findsOneWidget,
    );
    expect(find.text('3 à catégoriser'), findsOneWidget);
    expect(find.text('1 de plus de 24 mois, ignorée'), findsOneWidget);
    expect(find.text('2 lignes illisibles, ignorées'), findsOneWidget);
    expect(find.textContaining('reste en clair'), findsOneWidget);

    await tester.tap(find.text('Voir le mois'));
    await tester.pumpAndSettle();
    expect(find.byType(ImportResultSheet), findsNothing);
  });

  testWidgets('a statement already imported says so, nothing else', (
    tester,
  ) async {
    await openSheet(
      tester,
      const ImportReport(
        read: 2,
        added: 0,
        alreadyKnown: 2,
        tooOld: 0,
        skipped: 0,
        uncategorized: 0,
      ),
    );

    expect(
      find.text('Aucune nouvelle opération : ce relevé était déjà importé.'),
      findsOneWidget,
    );
    expect(find.textContaining('à catégoriser'), findsNothing);
    expect(find.textContaining('illisible'), findsNothing);
  });
}
