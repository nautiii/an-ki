import 'package:an_ki/features/finances/domain/bourso_statement.dart';
import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/domain/statement_import.dart';
import 'package:flutter_test/flutter_test.dart';

const november = MonthId(year: 2026, month: 11);
const october = MonthId(year: 2026, month: 10);
final today = DateTime(2026, 11, 29);

StatementLine line({
  required DateTime day,
  int amount = -1250,
  String raw = 'CARTE 26/11/26 PRIMEUR DU COIN CB*0000',
  String? suggested = 'Primeur du coin',
  String? category = 'Fruits et légumes',
  String? parent = 'Alimentation',
}) => StatementLine(
  day: day,
  amountCents: amount,
  rawLabel: raw,
  suggestedLabel: suggested,
  category: category,
  parentCategory: parent,
);

Statement statement(List<StatementLine> lines, {int skipped = 0}) =>
    Statement(lines: lines, skippedLines: skipped);

ImportPlan plan(
  Statement statement, {
  Map<MonthId, FinanceMonth> existing = const {},
  FinanceSettings settings = FinanceSettings.empty,
}) => planImport(
  statement: statement,
  existing: existing,
  settings: settings,
  today: today,
);

void main() {
  test('oldestKeptMonth keeps 24 months, the current one included', () {
    expect(oldestKeptMonth(today), const MonthId(year: 2024, month: 12));
    expect(keptMonths, 24);
  });

  test('a new statement fills its months, newest first', () {
    final result = plan(
      statement([
        line(day: DateTime(2026, 11, 27)),
        line(
          day: DateTime(2026, 11, 28),
          amount: -420,
          raw: 'CARTE 27/11/26 BOULANGERIE LUNE CB*0000',
          suggested: 'Boulangerie Lune',
          category: 'Boulangerie',
        ),
        line(day: DateTime(2026, 10, 3)),
      ]),
    );

    expect(result.changedMonths.map((month) => month.id), [november, october]);
    final operations = result.changedMonths.first.operations;
    expect(operations.map((operation) => operation.label), [
      'Boulangerie Lune',
      'Primeur du coin',
    ]);
    expect(
      operations.last,
      FinanceOperation(
        id: operations.last.id,
        day: DateTime(2026, 11, 27),
        amountCents: -1250,
        label: 'Primeur du coin',
        category: 'Alimentation',
        subcategory: 'Fruits et légumes',
      ),
    );
    expect(
      result.report,
      const ImportReport(
        read: 3,
        added: 3,
        alreadyKnown: 0,
        tooOld: 0,
        skipped: 0,
        uncategorized: 0,
        latestMonth: november,
      ),
    );
  });

  test('importing the same statement again adds nothing and keeps the '
      'categories chosen since', () {
    final first = plan(statement([line(day: DateTime(2026, 11, 27))]));
    final chosen = first.changedMonths.single.operations.single.withCategory(
      'Courses',
    );

    final again = plan(
      statement([line(day: DateTime(2026, 11, 27))]),
      existing: {
        november: FinanceMonth(id: november, operations: [chosen]),
      },
    );

    expect(again.changedMonths, isEmpty);
    expect(again.report.added, 0);
    expect(again.report.alreadyKnown, 1);
  });

  test('two identical lines of one statement are two operations, and stay '
      'two when imported again', () {
    final twice = statement([
      line(day: DateTime(2026, 11, 27)),
      line(day: DateTime(2026, 11, 27)),
    ]);
    final first = plan(twice);
    final operations = first.changedMonths.single.operations;
    expect(operations, hasLength(2));
    expect(operations.first.id, isNot(operations.last.id));

    final again = plan(twice, existing: {november: first.changedMonths.single});
    expect(again.report.alreadyKnown, 2);
    expect(again.changedMonths, isEmpty);
  });

  test('a later statement adds its new operations to a known month', () {
    final first = plan(statement([line(day: DateTime(2026, 11, 2))]));
    final later = plan(
      statement([
        line(day: DateTime(2026, 11, 20), amount: -800, raw: 'CINEMA'),
        line(day: DateTime(2026, 11, 2)),
      ]),
      existing: {november: first.changedMonths.single},
    );

    expect(later.changedMonths.single.operations.map((op) => op.day.day), [
      20,
      2,
    ]);
    expect(later.report.added, 1);
    expect(later.report.alreadyKnown, 1);
  });

  test('the category chosen for a label wins over the bank\'s', () {
    final result = plan(
      statement([line(day: DateTime(2026, 11, 2))]),
      settings: const FinanceSettings(
        labelRules: {'primeur du coin': 'Courses'},
      ),
    );
    final operation = result.changedMonths.single.operations.single;

    expect(operation.category, 'Courses');
    expect(operation.subcategory, isNull);
  });

  test('without categories from the bank, an operation is to categorize', () {
    final result = plan(
      statement([
        line(
          day: DateTime(2026, 11, 2),
          category: null,
          parent: null,
          suggested: null,
          raw: 'KIOSQUE',
        ),
        line(day: DateTime(2026, 11, 3), parent: null, raw: 'MARCHE'),
      ]),
    );
    final operations = result.changedMonths.single.operations;

    expect(operations.map((op) => op.category), ['Fruits et légumes', '']);
    expect(operations.first.subcategory, isNull);
    expect(result.report.uncategorized, 1);
  });

  test('operations older than 24 months are ignored, and older months '
      'leave', () {
    final result = plan(
      statement([
        line(day: DateTime(2024, 11, 30)),
        line(day: DateTime(2024, 12)),
      ], skipped: 2),
      existing: {
        const MonthId(year: 2024, month: 10): const FinanceMonth(
          id: MonthId(year: 2024, month: 10),
          operations: [],
        ),
        october: const FinanceMonth(id: october, operations: []),
      },
    );

    expect(
      result.changedMonths.single.id,
      const MonthId(year: 2024, month: 12),
    );
    expect(result.expiredMonths, [const MonthId(year: 2024, month: 10)]);
    expect(result.report.tooOld, 1);
    expect(result.report.skipped, 2);
    expect(result.report.latestMonth, const MonthId(year: 2024, month: 12));
  });

  test('a statement entirely too old keeps no month', () {
    final result = plan(statement([line(day: DateTime(2020))]));

    expect(result.changedMonths, isEmpty);
    expect(result.report.latestMonth, isNull);
    expect(result.report.tooOld, 1);
  });

  test('newestFirst keeps the order of one day', () {
    FinanceOperation op(String id, int day) => FinanceOperation(
      id: id,
      day: DateTime(2026, 11, day),
      amountCents: -100,
      label: id,
      category: '',
    );

    expect(newestFirst([op('a', 2), op('b', 3), op('c', 2)]).map((o) => o.id), [
      'b',
      'a',
      'c',
    ]);
  });
}
