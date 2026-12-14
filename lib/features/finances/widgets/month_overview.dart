import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/providers/finance_month_view.dart';
import 'package:an_ki/features/finances/widgets/finance_display.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Le mois affiché, entre les flèches vers ses voisins qui ont des
/// opérations.
class MonthHeader extends ConsumerWidget {
  const MonthHeader({super.key, required this.view});

  final FinanceMonthView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    void show(MonthId? month) {
      if (month == null) return;
      HapticFeedback.selectionClick();
      ref.read(selectedFinanceMonthProvider.notifier).show(month);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Row(
        children: [
          IconButton(
            onPressed: view.earlier == null ? null : () => show(view.earlier),
            tooltip: l10n.financePreviousMonth,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                context.monthTitle(view.month),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),
          IconButton(
            onPressed: view.later == null ? null : () => show(view.later),
            tooltip: l10n.financeNextMonth,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

/// Bilan du mois : le dépensé en grand, le mois d'avant pour le situer, les
/// rentrées et le solde, la date du dernier import.
class MonthSummaryCard extends StatelessWidget {
  const MonthSummaryCard({super.key, required this.view});

  final FinanceMonthView view;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = view.summary;
    final previous = view.previousSpending;
    final secondary = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSecondaryContainer.withValues(alpha: 0.85),
    );
    final lastImport = view.settings.lastImportAt;

    return Card(
      color: scheme.secondaryContainer,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.financeSpent,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSecondaryContainer,
              ),
            ),
            Text(
              context.euros(summary.expenseCents),
              style: theme.textTheme.headlineMedium?.copyWith(
                color: scheme.onSecondaryContainer,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (previous != null)
              Text(
                view.isCurrent
                    ? l10n.financeComparedToDate(
                        context.euros(previous),
                        context.monthName(view.month.previous),
                      )
                    : l10n.financeComparedMonth(
                        context.euros(previous),
                        context.monthName(view.month.previous),
                      ),
                style: secondary,
              ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.xl,
              runSpacing: AppSpacing.sm,
              children: [
                _Figure(
                  label: l10n.financeIncome,
                  value: context.euros(summary.incomeCents),
                ),
                _Figure(
                  label: l10n.financeBalance,
                  value: context.euros(summary.balanceCents, signed: true),
                ),
              ],
            ),
            if (lastImport != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                l10n.financeLastImport(context.shortDate(lastImport)),
                style: secondary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Un chiffre du bilan et son libellé.
class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSecondaryContainer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: color.withValues(alpha: 0.85),
          ),
        ),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
