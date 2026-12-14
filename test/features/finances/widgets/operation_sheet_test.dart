import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/providers/finance_editor.dart';
import 'package:an_ki/features/finances/providers/finance_providers.dart';
import 'package:an_ki/features/finances/widgets/operation_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/finance_fakes.dart';
import '../../../support/test_harness.dart';

const november = MonthId(year: 2026, month: 11);

final kiosk = FinanceOperation(
  id: 'k',
  day: DateTime(2026, 11, 3),
  amountCents: -250,
  label: 'Kiosque',
  category: 'Presse',
);
final market = FinanceOperation(
  id: 'm',
  day: DateTime(2026, 11, 4),
  amountCents: -1250,
  label: 'Marché',
  category: 'Alimentation',
);

/// Une opération dont la banque n'avait mis que des numéros.
final unlabelled = FinanceOperation(
  id: 'u',
  day: DateTime(2026, 11, 5),
  amountCents: -900,
  label: '',
  category: 'Presse',
);

/// Garde en vie les données et le contrôleur, comme l'écran de Finances.
class _Host extends ConsumerWidget {
  const _Host(this.operation);

  final FinanceOperation operation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref
      ..watch(financeVaultProvider)
      ..watch(financeSettingsProvider)
      ..watch(financeEditorProvider);
    return Center(
      child: FilledButton(
        onPressed: () => OperationSheet.show(context, operation),
        child: const Text('Ouvrir'),
      ),
    );
  }
}

void main() {
  late RecordingFinanceRepository repository;

  Future<void> openSheet(
    WidgetTester tester, {
    FinanceOperation? operation,
  }) async {
    await tester.pumpHarness(
      _Host(operation ?? kiosk),
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        unlockedFinanceLock,
        financeRepositoryProvider.overrideWithValue(repository),
        financeKeyStoreProvider.overrideWithValue(
          FakeFinanceKeyStore(keys: {'u1': financeKey('k1')}),
        ),
        clockProvider.overrideWithValue(() => DateTime(2026, 11, 29)),
      ],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    repository = RecordingFinanceRepository(
      months: {
        november: FinanceMonth(
          id: november,
          operations: [kiosk, market, unlabelled],
        ),
      },
      keyId: 'k1',
      settings: const FinanceSettings(excludedCategories: {'Alimentation'}),
    );
  });

  testWidgets('shows the operation and the categories one can choose', (
    tester,
  ) async {
    await openSheet(tester);

    expect(find.text('Kiosque'), findsOneWidget);
    expect(find.text('Mardi 3 novembre · -2,50 €'), findsOneWidget);
    for (final name in ['À catégoriser', 'Alimentation', 'Presse']) {
      expect(find.widgetWithText(ChoiceChip, name), findsOneWidget);
    }
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Presse'))
          .selected,
      isTrue,
    );
  });

  testWidgets('saves a category for every operation of the label', (
    tester,
  ) async {
    await openSheet(tester);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Alimentation'));
    await tester.pumpAndSettle();
    // Alimentation est hors budget : l'interrupteur le dit.
    final counted = find.widgetWithText(
      SwitchListTile,
      'Compter « Alimentation » dans le budget',
    );
    expect(tester.widget<SwitchListTile>(counted).value, isFalse);

    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(find.byType(OperationSheet), findsNothing);
    expect(
      repository.months[november]?.operations.first.category,
      'Alimentation',
    );
    expect(repository.settings.labelRules, {'kiosque': 'Alimentation'});
    expect(repository.settings.excludedCategories, {'Alimentation'});
  });

  testWidgets('a new category, for this operation only, in the budget', (
    tester,
  ) async {
    await openSheet(tester);
    // Le clavier n'apprend pas les catégories.
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.autocorrect, isFalse);
    expect(field.enableSuggestions, isFalse);
    expect(field.enableIMEPersonalizedLearning, isFalse);

    await tester.enterText(find.byType(TextField), '  Journaux ');
    await tester.tap(find.byMaterialTooltip('Ajouter la catégorie'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Journaux'))
          .selected,
      isTrue,
    );

    await tester.tap(
      find.widgetWithText(SwitchListTile, 'Toutes les opérations « Kiosque »'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(repository.months[november]?.operations.first.category, 'Journaux');
    expect(repository.savedSettings, isEmpty);
  });

  testWidgets('« à catégoriser » has no budget switch', (tester) async {
    await openSheet(tester);

    await tester.tap(find.widgetWithText(ChoiceChip, 'À catégoriser'));
    await tester.pumpAndSettle();

    expect(find.textContaining('dans le budget'), findsNothing);
  });

  testWidgets('an operation without a label is named so and moves alone', (
    tester,
  ) async {
    await openSheet(tester, operation: unlabelled);

    final scheme = Theme.of(tester.element(find.byType(OperationSheet)))
        .colorScheme;
    expect(
      tester.widget<Text>(find.text('Opération sans libellé')).style?.color,
      scheme.onSurfaceVariant,
    );
    expect(find.textContaining('Toutes les opérations'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Alimentation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(
      repository.months[november]?.operations.map(
        (operation) => operation.category,
      ),
      ['Presse', 'Alimentation', 'Alimentation'],
    );
    expect(repository.settings.labelRules, isEmpty);
  });
}
