import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/finance_vault.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/domain/month_summary.dart';
import 'package:an_ki/features/finances/domain/operation_query.dart';
import 'package:an_ki/features/finances/providers/finance_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mois que l'utilisateur a choisi de voir ; null : le plus récent.
class SelectedFinanceMonth extends Notifier<MonthId?> {
  @override
  MonthId? build() {
    ref.watch(
      currentUidProvider,
    ); // repart du plus récent au changement de compte
    return null;
  }

  void show(MonthId? month) => state = month;
}

final selectedFinanceMonthProvider =
    NotifierProvider<SelectedFinanceMonth, MonthId?>(SelectedFinanceMonth.new);

/// Catégorie dont la liste ne montre que les opérations ; null : toutes. Le
/// filtre tombe au changement de mois.
class FinanceCategoryFilter extends Notifier<String?> {
  @override
  String? build() {
    ref
      ..watch(currentUidProvider)
      ..watch(selectedFinanceMonthProvider);
    return null;
  }

  /// Filtre sur [category], ou le retire s'il y était déjà.
  void toggle(String category) => state = state == category ? null : category;

  void clear() => state = null;
}

final financeCategoryFilterProvider =
    NotifierProvider<FinanceCategoryFilter, String?>(FinanceCategoryFilter.new);

/// Ce que l'écran d'un mois affiche.
class const FinanceMonthView({
  required final MonthId month,

  /// Mois voisins qui ont des opérations, pour passer de l'un à l'autre ;
  /// null au bout.
  final MonthId? earlier,
  final MonthId? later,

  required final MonthSummary summary,

  /// Dépenses du mois précédent, jusqu'au même jour pour le mois en cours ;
  /// null sans opérations ce mois-là.
  final int? previousSpending,

  /// Le mois en cours : ses chiffres bougeront encore.
  required final bool isCurrent,

  /// Opérations par jour, filtrées par [category].
  required final List<OperationDay> days,

  final String? category,

  required final FinanceSettings settings,

  /// Mois qu'un autre téléphone a scellés, illisibles ici.
  required final int unreadableMonths,
}) {
  @override
  bool operator ==(Object other) =>
      other is FinanceMonthView &&
      other.month == month &&
      other.earlier == earlier &&
      other.later == later &&
      other.summary == summary &&
      other.previousSpending == previousSpending &&
      other.isCurrent == isCurrent &&
      listEquals(other.days, days) &&
      other.category == category &&
      other.settings == settings &&
      other.unreadableMonths == unreadableMonths;

  @override
  int get hashCode => Object.hash(
    month,
    earlier,
    later,
    summary,
    previousSpending,
    isCurrent,
    Object.hashAll(days),
    category,
    settings,
    unreadableMonths,
  );
}

/// Le mois montré : celui que l'utilisateur a choisi s'il a des opérations,
/// sinon le plus récent qui en a ; null tant qu'aucun mois ne se lit ici
/// (rien importé, ou tout scellé ailleurs : l'écran le dit d'après
/// [financeVaultProvider]).
final financeMonthViewProvider =
    Provider.autoDispose<AsyncValue<FinanceMonthView?>>((ref) {
      final vault = ref.watch(financeVaultProvider);
      final settings = ref.watch(financeSettingsProvider);
      // L'erreur d'abord, même pendant une relance (patterns §11).
      for (final value in <AsyncValue<Object?>>[vault, settings]) {
        if (value.hasError) return AsyncError(value.error!, value.stackTrace!);
      }
      return switch ((vault.value, settings.value)) {
        (final vault?, final settings?) => AsyncData(
          _view(
            vault,
            settings,
            selected: ref.watch(selectedFinanceMonthProvider),
            category: ref.watch(financeCategoryFilterProvider),
            today: ref.watch(todayProvider),
          ),
        ),
        _ => const AsyncLoading(),
      };
    });

FinanceMonthView? _view(
  FinanceVault vault,
  FinanceSettings settings, {
  required MonthId? selected,
  required String? category,
  required DateTime today,
}) {
  final months = vault.months.keys.toList()..sort();
  if (months.isEmpty) return null;
  final month = selected != null && vault.months.containsKey(selected)
      ? selected
      : months.last;
  final index = months.indexOf(month);
  final operations = vault.months[month]!.operations;
  return FinanceMonthView(
    month: month,
    earlier: index > 0 ? months[index - 1] : null,
    later: index < months.length - 1 ? months[index + 1] : null,
    summary: summarizeMonth(operations, settings),
    previousSpending: previousMonthSpending(
      month: month,
      previous: vault.months[month.previous]?.operations ?? const [],
      settings: settings,
      today: today,
    ),
    isCurrent: month == MonthId.of(today),
    days: operationDays(operations, category: category),
    category: category,
    settings: settings,
    unreadableMonths: vault.unreadable.length,
  );
}

/// Catégories que l'utilisateur peut choisir pour une opération
/// ([knownCategories]) ; vide tant que rien ne se lit.
final financeCategoriesProvider = Provider.autoDispose<List<String>>((ref) {
  final vault = ref.watch(financeVaultProvider).value;
  final settings = ref.watch(financeSettingsProvider).value;
  return knownCategories(
    vault?.months.values ?? const [],
    settings ?? FinanceSettings.empty,
  );
});
