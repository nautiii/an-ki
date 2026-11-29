import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/recategorization.dart';
import 'package:an_ki/features/finances/providers/finance_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Changements que l'utilisateur fait dans Finances : la catégorie d'une
/// opération. Écriture optimiste : l'écran ne l'attend pas, et l'état reste
/// en chargement jusqu'à l'accusé du serveur (jamais hors ligne), ce qui ne
/// bloque rien d'autre (l'effacement a son propre contrôleur, `FinanceReset`).
class FinanceEditor extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Range [operation] dans [category] ; avec [applyToLabel], aussi les
  /// autres opérations de même libellé et les imports suivants ; [counted] :
  /// la catégorie compte dans le budget ([planRecategorization]).
  Future<void> recategorize(
    FinanceOperation operation, {
    required String category,
    required bool applyToLabel,
    required bool counted,
  }) async {
    final uid = ref.read(currentUidProvider);
    final keys = ref.read(financeKeyStoreProvider);
    final repository = ref.read(financeRepositoryProvider);
    final vault = ref.read(financeVaultProvider).value;
    final settings = ref.read(financeSettingsProvider).value;
    final now = ref.read(clockProvider)();
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      if (uid == null) throw FinanceFailure.signedOut;
      if (vault == null || settings == null) throw FinanceFailure.storage;
      final key = await keys.read(uid);
      if (key == null) throw FinanceFailure.foreignData;
      final plan = planRecategorization(
        months: vault.months,
        settings: settings,
        operation: operation,
        category: category,
        applyToLabel: applyToLabel,
        counted: counted,
      );
      if (plan.isEmpty) return;
      await Future.wait([
        if (plan.changedMonths.isNotEmpty)
          repository.saveMonths(uid, key, months: plan.changedMonths, now: now),
        if (plan.settings case final next?)
          repository.saveSettings(uid, key, next, now: now),
      ]);
    });
    if (ref.mounted) state = result;
  }
}

final financeEditorProvider =
    AsyncNotifierProvider.autoDispose<FinanceEditor, void>(FinanceEditor.new);
