import 'package:an_ki/core/text/text_folding.dart';
import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:flutter/foundation.dart';

/// Ce qu'un changement de catégorie écrit : les mois touchés, et les
/// réglages s'ils changent (null sinon).
class const RecategorizationPlan({
  required final List<FinanceMonth> changedMonths,
  final FinanceSettings? settings,
}) {
  bool get isEmpty => changedMonths.isEmpty && settings == null;

  @override
  bool operator ==(Object other) =>
      other is RecategorizationPlan &&
      listEquals(other.changedMonths, changedMonths) &&
      other.settings == settings;

  @override
  int get hashCode => Object.hash(Object.hashAll(changedMonths), settings);
}

/// Range [operation] dans [category] (espaces retirés ; vide : à
/// catégoriser). Avec [applyToLabel], aussi toutes les opérations de [months]
/// au même libellé (sans accents ni majuscules), et les imports suivants par
/// une règle ; sans, la règle existante de ce libellé reste. Une opération
/// sans libellé (la banque n'avait mis que des numéros) change seule, sans
/// règle. [counted] dit si la catégorie compte dans le budget (sinon : hors
/// budget, ni dépense ni rentrée).
RecategorizationPlan planRecategorization({
  required Map<MonthId, FinanceMonth> months,
  required FinanceSettings settings,
  required FinanceOperation operation,
  required String category,
  required bool applyToLabel,
  required bool counted,
}) {
  final chosen = category.trim();
  final label = foldForMatching(operation.label);
  final byLabel = applyToLabel && label.isNotEmpty;
  bool moves(FinanceOperation candidate) =>
      candidate.category != chosen &&
      (byLabel
          ? foldForMatching(candidate.label) == label
          : candidate.id == operation.id);

  final changed = [
    for (final month in months.values)
      if (month.operations.any(moves))
        FinanceMonth(
          id: month.id,
          operations: [
            for (final candidate in month.operations)
              moves(candidate) ? candidate.withCategory(chosen) : candidate,
          ],
        ),
  ]..sort((a, b) => b.id.compareTo(a.id));

  final rules = Map.of(settings.labelRules);
  if (byLabel && chosen.isEmpty) {
    rules.remove(label);
  } else if (byLabel) {
    rules[label] = chosen;
  }
  final excluded = Set.of(settings.excludedCategories);
  if (chosen.isNotEmpty && counted) {
    excluded.remove(chosen);
  } else if (chosen.isNotEmpty) {
    excluded.add(chosen);
  }
  final next = settings.copyWith(
    labelRules: rules,
    excludedCategories: excluded,
  );
  return RecategorizationPlan(
    changedMonths: changed,
    settings: next == settings ? null : next,
  );
}
