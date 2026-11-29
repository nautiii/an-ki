import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:flutter/foundation.dart';

/// Total d'une catégorie sur un mois : la somme de ses opérations, un
/// remboursement venant en déduction de ses dépenses.
class const CategoryTotal({
  /// Catégorie ; vide : à catégoriser.
  required final String category,

  /// Somme en centimes : négative pour une catégorie de dépenses.
  required final int netCents,

  /// Nombre d'opérations.
  required final int count,
}) {
  @override
  bool operator ==(Object other) =>
      other is CategoryTotal &&
      other.category == category &&
      other.netCents == netCents &&
      other.count == count;

  @override
  int get hashCode => Object.hash(category, netCents, count);
}

/// Bilan d'un mois : dépenses et rentrées par catégorie, celles hors budget
/// à part.
class const MonthSummary({
  /// Dépenses du mois, en centimes positifs.
  required final int expenseCents,

  /// Rentrées du mois, en centimes.
  required final int incomeCents,

  /// Catégories de dépenses, de la plus forte à la plus faible.
  required final List<CategoryTotal> expenses,

  /// Catégories de rentrées, de la plus forte à la plus faible.
  required final List<CategoryTotal> incomes,

  /// Catégories hors budget, comptées à part (virements entre ses comptes).
  required final List<CategoryTotal> excluded,
}) {
  /// Rentrées moins dépenses.
  int get balanceCents => incomeCents - expenseCents;

  @override
  bool operator ==(Object other) =>
      other is MonthSummary &&
      other.expenseCents == expenseCents &&
      other.incomeCents == incomeCents &&
      listEquals(other.expenses, expenses) &&
      listEquals(other.incomes, incomes) &&
      listEquals(other.excluded, excluded);

  @override
  int get hashCode => Object.hash(
    expenseCents,
    incomeCents,
    Object.hashAll(expenses),
    Object.hashAll(incomes),
    Object.hashAll(excluded),
  );
}

/// Bilan de [operations] (celles d'un mois) : chaque catégorie compte pour sa
/// somme, en dépense si elle est négative, en rentrée si elle est positive ;
/// une catégorie hors budget ([FinanceSettings.excludedCategories]) ne compte
/// ni dans l'une ni dans l'autre. Avec [throughDay], seules les opérations
/// jusqu'à ce jour du mois inclus.
MonthSummary summarizeMonth(
  Iterable<FinanceOperation> operations,
  FinanceSettings settings, {
  int? throughDay,
}) {
  final sums = <String, int>{};
  final counts = <String, int>{};
  for (final operation in operations) {
    if (throughDay != null && operation.day.day > throughDay) continue;
    sums[operation.category] =
        (sums[operation.category] ?? 0) + operation.amountCents;
    counts[operation.category] = (counts[operation.category] ?? 0) + 1;
  }
  final expenses = <CategoryTotal>[];
  final incomes = <CategoryTotal>[];
  final excluded = <CategoryTotal>[];
  for (final MapEntry(key: category, value: net) in sums.entries) {
    final total = CategoryTotal(
      category: category,
      netCents: net,
      count: counts[category]!,
    );
    if (settings.isExcluded(category)) {
      excluded.add(total);
    } else if (net < 0) {
      expenses.add(total);
    } else if (net > 0) {
      incomes.add(total);
    }
  }
  int byAmount(CategoryTotal a, CategoryTotal b) {
    final byNet = b.netCents.abs().compareTo(a.netCents.abs());
    return byNet != 0 ? byNet : a.category.compareTo(b.category);
  }

  expenses.sort(byAmount);
  incomes.sort(byAmount);
  excluded.sort(byAmount);
  return MonthSummary(
    expenseCents: expenses.fold(0, (sum, total) => sum - total.netCents),
    incomeCents: incomes.fold(0, (sum, total) => sum + total.netCents),
    expenses: expenses,
    incomes: incomes,
    excluded: excluded,
  );
}

/// Dépenses du mois précédant [month], pour le situer : jusqu'au même jour
/// quand [month] est celui du [today] (le mois en cours), sur tout le mois
/// sinon. Null sans opérations ce mois-là ([previous] vide).
int? previousMonthSpending({
  required MonthId month,
  required Iterable<FinanceOperation> previous,
  required FinanceSettings settings,
  required DateTime today,
}) {
  if (previous.isEmpty) return null;
  final current = month == MonthId.of(today);
  return summarizeMonth(
    previous,
    settings,
    throughDay: current ? today.day : null,
  ).expenseCents;
}
