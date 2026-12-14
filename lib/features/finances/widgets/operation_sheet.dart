import 'dart:async';

import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/providers/finance_editor.dart';
import 'package:an_ki/features/finances/providers/finance_month_view.dart';
import 'package:an_ki/features/finances/providers/finance_providers.dart';
import 'package:an_ki/features/finances/widgets/finance_display.dart';
import 'package:an_ki/features/finances/widgets/finance_guard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Catégorie d'une opération : l'une de celles déjà connues, ou une
/// nouvelle ; pour cette opération ou pour toutes celles de son libellé ; la
/// catégorie dans le budget ou hors budget. L'écriture est optimiste :
/// l'écran de Finances annonce un échec.
class OperationSheet extends ConsumerStatefulWidget {
  const OperationSheet({super.key, required this.operation});

  final FinanceOperation operation;

  static Future<void> show(BuildContext context, FinanceOperation operation) =>
      showFinanceSheet(context, (_) => OperationSheet(operation: operation));

  @override
  ConsumerState<OperationSheet> createState() => _OperationSheetState();
}

class _OperationSheetState extends ConsumerState<OperationSheet> {
  final _newCategory = TextEditingController();
  late String _category = widget.operation.category;

  /// Sans libellé, rien ne réunit d'autres opérations : celle-ci seule.
  late bool _applyToLabel = widget.operation.label.isNotEmpty;
  late bool _counted;

  /// Catégories créées dans cette feuille, pas encore enregistrées.
  final _added = <String>[];

  FinanceSettings get _settings =>
      ref.read(financeSettingsProvider).value ?? FinanceSettings.empty;

  @override
  void initState() {
    super.initState();
    _counted = !_settings.isExcluded(_category);
  }

  @override
  void dispose() {
    _newCategory.dispose();
    super.dispose();
  }

  void _choose(String category) {
    HapticFeedback.selectionClick();
    setState(() {
      _category = category;
      _counted = !_settings.isExcluded(category);
    });
  }

  void _addCategory() {
    final name = _newCategory.text.trim();
    if (name.isEmpty) return;
    _newCategory.clear();
    setState(() {
      if (!_added.contains(name)) _added.add(name);
    });
    _choose(name);
  }

  void _save() {
    unawaited(
      ref
          .read(financeEditorProvider.notifier)
          .recategorize(
            widget.operation,
            category: _category,
            applyToLabel: _applyToLabel,
            counted: _counted,
          ),
    );
    HapticFeedback.lightImpact();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final operation = widget.operation;
    final known = ref.watch(financeCategoriesProvider);
    final categories = [
      '',
      ...known,
      for (final name in _added)
        if (!known.contains(name)) name,
    ];

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.operationLabel(operation.label),
              style: theme.textTheme.titleLarge?.copyWith(
                color: operation.label.isEmpty
                    ? theme.colorScheme.onSurfaceVariant
                    : null,
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              '${context.operationDay(operation.day)} · '
              '${context.euros(operation.amountCents, signed: true)}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Semantics(
              header: true,
              child: Text(
                l10n.financeOperationCategory,
                style: theme.textTheme.titleSmall,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final category in categories)
                  ChoiceChip(
                    label: Text(context.categoryName(category)),
                    selected: category == _category,
                    onSelected: (_) => _choose(category),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _newCategory,
              // Le clavier n'apprend ni ne suggère les catégories : elles
              // disent des habitudes.
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _addCategory(),
              decoration: InputDecoration(
                labelText: l10n.financeNewCategory,
                suffixIcon: IconButton(
                  onPressed: _addCategory,
                  tooltip: l10n.financeAddCategory,
                  icon: const Icon(Icons.add_rounded),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            if (operation.label.isNotEmpty)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _applyToLabel,
                onChanged: (value) => setState(() => _applyToLabel = value),
                title: Text(l10n.financeApplyToLabel(operation.label)),
                subtitle: Text(l10n.financeApplyToLabelDetail),
              ),
            if (_category.isNotEmpty)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _counted,
                onChanged: (value) => setState(() => _counted = value),
                title: Text(l10n.financeCounted(_category)),
                subtitle: Text(l10n.financeCountedDetail),
              ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(onPressed: _save, child: Text(l10n.save)),
          ],
        ),
      ),
    );
  }
}
