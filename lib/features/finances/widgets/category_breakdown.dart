import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/finances/domain/month_summary.dart';
import 'package:an_ki/features/finances/providers/finance_month_view.dart';
import 'package:an_ki/features/finances/widgets/finance_display.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Les catégories du mois, une barre chacune : les dépenses de la plus forte
/// à la plus faible, puis les rentrées, puis ce qui est hors budget. Toucher
/// une catégorie filtre la liste des opérations.
class CategoryBreakdown extends ConsumerWidget {
  const CategoryBreakdown({super.key, required this.view});

  final FinanceMonthView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final summary = view.summary;

    // Chaque groupe à sa propre échelle : un salaire n'écrase pas les barres
    // des dépenses.
    List<Widget> group(String title, List<CategoryTotal> totals, Color tone) {
      final largest = totals.fold(
        1,
        (max, total) => total.netCents.abs() > max ? total.netCents.abs() : max,
      );
      return [
        _GroupTitle(title),
        for (final total in totals)
          _CategoryRow(
            total: total,
            ratio: total.netCents.abs() / largest,
            tone: tone,
            signed: total.netCents > 0,
            selected: view.category == total.category,
          ),
      ];
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (summary.expenses.isNotEmpty)
            ...group(l10n.financeByCategory, summary.expenses, scheme.primary),
          if (summary.incomes.isNotEmpty)
            ...group(l10n.financeIncome, summary.incomes, scheme.tertiary),
          if (summary.excluded.isNotEmpty)
            ...group(l10n.financeExcluded, summary.excluded, scheme.outline),
        ],
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.lg,
      AppSpacing.md,
      AppSpacing.xs,
    ),
    child: Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// Une catégorie : son nom, sa somme, et une barre à l'échelle de la plus
/// forte. Sélectionnée, la liste n'en montre que les opérations.
class _CategoryRow extends ConsumerWidget {
  const _CategoryRow({
    required this.total,
    required this.ratio,
    required this.tone,
    required this.signed,
    required this.selected,
  });

  final CategoryTotal total;
  final double ratio;
  final Color tone;
  final bool signed;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final name = context.categoryName(total.category);
    final amount = signed
        ? context.euros(total.netCents, signed: true)
        : context.euros(total.netCents.abs());

    return Semantics(
      button: true,
      selected: selected,
      label: l10n.financeCategorySemantics(name, amount, total.count),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.md),
        onTap: () {
          HapticFeedback.selectionClick();
          ref
              .read(financeCategoryFilterProvider.notifier)
              .toggle(total.category);
        },
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? theme.colorScheme.secondaryContainer : null,
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (selected) ...[
                    Icon(
                      Icons.filter_alt_rounded,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  Expanded(
                    child: Text(
                      name,
                      style: theme.textTheme.bodyLarge,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    amount,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              _Bar(ratio: ratio, tone: tone),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barre d'une catégorie, pleine pour la plus forte.
class _Bar extends StatelessWidget {
  const _Bar({required this.ratio, required this.tone});

  final double ratio;
  final Color tone;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadii.xs),
    child: SizedBox(
      height: AppSpacing.xs,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
        child: FractionallySizedBox(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: ratio.clamp(0.02, 1),
          child: ColoredBox(color: tone),
        ),
      ),
    ),
  );
}
