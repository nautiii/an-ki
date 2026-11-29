import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:flutter/foundation.dart';

/// Les opérations d'un jour, pour la liste.
class const OperationDay({
  required final DateTime day,
  required final List<FinanceOperation> operations,
}) {
  @override
  bool operator ==(Object other) =>
      other is OperationDay &&
      other.day == day &&
      listEquals(other.operations, operations);

  @override
  int get hashCode => Object.hash(day, Object.hashAll(operations));
}

/// [operations] regroupées par jour, du plus récent au plus ancien, dans
/// leur ordre à jour égal ; seulement celles de [category] quand il est
/// donné.
List<OperationDay> operationDays(
  Iterable<FinanceOperation> operations, {
  String? category,
}) {
  final byDay = <DateTime, List<FinanceOperation>>{};
  for (final operation in operations) {
    if (category != null && operation.category != category) continue;
    byDay.putIfAbsent(operation.day, () => []).add(operation);
  }
  final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final day in days) OperationDay(day: day, operations: byDay[day]!),
  ];
}

/// Catégories que l'utilisateur peut choisir : celles des opérations de
/// [months] et de ses règles, sans la catégorie vide, par ordre
/// alphabétique (sans tenir compte des accents ni des majuscules).
List<String> knownCategories(
  Iterable<FinanceMonth> months,
  FinanceSettings settings,
) {
  final categories = {
    for (final month in months)
      for (final operation in month.operations) operation.category,
    ...settings.labelRules.values,
    ...settings.excludedCategories,
  }..remove('');
  return categories.toList()..sort(_compareFolded);
}

int _compareFolded(String a, String b) {
  final folded = a.toLowerCase().compareTo(b.toLowerCase());
  return folded != 0 ? folded : a.compareTo(b);
}
