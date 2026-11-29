import 'dart:async';

import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/providers/finance_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Ce qui efface pour repartir : les mois qu'un autre téléphone a scellés,
/// ou tout Finances quand rien ne s'ouvre ici (clé perdue ou illisible).
/// Opérations attendues, qui lisent le serveur d'abord (hors ligne, elles
/// échouent tout de suite) ; un état à part de celui des catégories, dont
/// l'écriture peut rester en attente hors ligne.
class FinanceReset extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Efface les mois illisibles ici, à côté de ceux qui se lisent ; vrai une
  /// fois fait.
  Future<bool> eraseUnreadable() async {
    if (state.isLoading) return false;
    final uid = ref.read(currentUidProvider);
    final repository = ref.read(financeRepositoryProvider);
    final vault = ref.read(financeVaultProvider).value;
    return _run(() async {
      if (uid == null) throw FinanceFailure.signedOut;
      if (vault == null) throw FinanceFailure.storage;
      await repository.deleteMonths(uid, vault.unreadable);
    }, forgetKey: false);
  }

  /// Efface toutes les données de Finances du compte, puis la clé de ce
  /// téléphone : l'import suivant repart de zéro. Ne dépend pas de ce qui se
  /// lit, pour sortir aussi d'une clé illisible ; vrai une fois fait.
  Future<bool> startOver() async {
    if (state.isLoading) return false;
    final uid = ref.read(currentUidProvider);
    final repository = ref.read(financeRepositoryProvider);
    final keys = ref.read(financeKeyStoreProvider);
    return _run(() async {
      if (uid == null) throw FinanceFailure.signedOut;
      await repository.erase(uid);
      await keys.delete(uid);
    }, forgetKey: true);
  }

  /// Lance [reset] et publie son issue. [forgetKey] : la clé de ce téléphone
  /// a pu changer (effacée, ou les données parties sans elle) : elle est
  /// relue, même après un échec partiel.
  Future<bool> _run(
    Future<void> Function() reset, {
    required bool forgetKey,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(reset);
    if (!ref.mounted) return false;
    state = result;
    if (forgetKey) ref.invalidate(financeKeyProvider);
    return !result.hasError;
  }
}

final financeResetProvider =
    AsyncNotifierProvider.autoDispose<FinanceReset, void>(FinanceReset.new);
