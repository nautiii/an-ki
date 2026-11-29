import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:flutter/foundation.dart';

/// Les opérations d'un mois : un document chiffré dans Firestore.
class const FinanceMonth({
  required final MonthId id,
  required final List<FinanceOperation> operations,
}) {
  @override
  bool operator ==(Object other) =>
      other is FinanceMonth &&
      other.id == id &&
      listEquals(other.operations, operations);

  @override
  int get hashCode => Object.hash(id, Object.hashAll(operations));
}
