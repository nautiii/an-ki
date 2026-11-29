import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:flutter/foundation.dart';

/// Les mois de Finances d'un compte, tels que ce téléphone peut les lire :
/// ceux qu'il a ouverts, et ceux qu'il ne peut pas ouvrir (scellés par la clé
/// d'un autre téléphone, d'avant une réinstallation, ou abîmés).
class const FinanceVault({
  required final Map<MonthId, FinanceMonth> months,
  final Set<MonthId> unreadable = const {},
}) {
  static const empty = FinanceVault(months: {});

  /// Aucun document, lisible ou non : Finances n'a encore rien importé.
  bool get isEmpty => months.isEmpty && unreadable.isEmpty;

  /// Des documents existent, et aucun ne s'ouvre ici.
  bool get isForeign => months.isEmpty && unreadable.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is FinanceVault &&
      mapEquals(other.months, months) &&
      setEquals(other.unreadable, unreadable);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(
      months.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
    Object.hashAllUnordered(unreadable),
  );
}
