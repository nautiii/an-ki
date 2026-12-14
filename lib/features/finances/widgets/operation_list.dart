import 'dart:async';

import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/providers/finance_month_view.dart';
import 'package:an_ki/features/finances/widgets/finance_display.dart';
import 'package:an_ki/features/finances/widgets/operation_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Les opérations du mois, par jour, de la plus récente à la plus ancienne ;
/// seulement celles de la catégorie filtrée, que la puce retire. Toucher une
/// opération ouvre sa catégorie.
class OperationListSliver extends ConsumerWidget {
  const OperationListSliver({super.key, required this.view});

  final FinanceMonthView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final category = view.category;
    final entries = <Object>[
      for (final day in view.days) ...[day.day, ...day.operations],
    ];

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l10n.financeOperations,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (category != null)
                  InputChip(
                    label: Text(context.categoryName(category)),
                    selected: true,
                    onPressed: () => ref
                        .read(financeCategoryFilterProvider.notifier)
                        .clear(),
                    onDeleted: () => ref
                        .read(financeCategoryFilterProvider.notifier)
                        .clear(),
                    deleteButtonTooltipMessage: l10n.financeShowAllCategories,
                  ),
              ],
            ),
          ),
        ),
        if (entries.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Text(
                l10n.financeNoOperationInCategory,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: entries.length,
            itemBuilder: (context, index) => switch (entries[index]) {
              final DateTime day => _DayHeader(day: day),
              final FinanceOperation operation => OperationTile(
                operation: operation,
              ),
              _ => const SizedBox.shrink(),
            },
          ),
      ],
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xxs,
      ),
      child: Semantics(
        header: true,
        child: Text(
          context.operationDay(day),
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Une opération : son libellé, sa catégorie (« À catégoriser » en
/// framboise, une chose à faire), son montant signé.
class OperationTile extends StatelessWidget {
  const OperationTile({super.key, required this.operation});

  final FinanceOperation operation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final uncategorized = operation.category.isEmpty;
    final subtitle = [
      context.categoryName(operation.category),
      ?operation.subcategory,
    ].join(' · ');

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      title: Text(
        context.operationLabel(operation.label),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        // Sans libellé, le texte d'AnKi en retrait : il ne passe pas pour
        // un commerçant.
        style: operation.label.isEmpty
            ? TextStyle(color: scheme.onSurfaceVariant)
            : null,
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: uncategorized
            ? theme.textTheme.bodyMedium?.copyWith(color: scheme.primary)
            : null,
      ),
      trailing: Text(
        context.euros(operation.amountCents, signed: true),
        style: theme.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
          color: operation.amountCents > 0 ? scheme.tertiary : null,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      onTap: () => unawaited(OperationSheet.show(context, operation)),
    );
  }
}
