import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/data/finance_cipher.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/data/statement_file_picker.dart';
import 'package:an_ki/features/finances/domain/bourso_statement.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/statement_import.dart';
import 'package:an_ki/features/finances/providers/finance_month_view.dart';
import 'package:an_ki/features/finances/providers/finance_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Import d'un relevé BoursoBank : le choix du fichier et sa lecture sont
/// attendus, l'écriture non (optimiste, elle n'attend que l'accusé du
/// serveur, jamais hors ligne).
///
/// État : le compte rendu du dernier import, null avant (ou quand
/// l'utilisateur renonce) ; une [FinanceFailure] en erreur, y compris une
/// écriture refusée après coup.
class StatementImporter extends AsyncNotifier<ImportReport?> {
  @override
  FutureOr<ImportReport?> build() => null;

  /// Fait choisir un relevé, le lit et range ses opérations ; renvoie le
  /// compte rendu, null si l'utilisateur renonce ou en cas d'échec (l'état
  /// porte alors la [FinanceFailure], que l'écran annonce).
  Future<ImportReport?> pickAndImport() async {
    if (state.isLoading) return null;
    final uid = ref.read(currentUidProvider);
    final picker = ref.read(statementFilePickerProvider);
    final keys = ref.read(financeKeyStoreProvider);
    final cipher = ref.read(financeCipherProvider);
    final repository = ref.read(financeRepositoryProvider);
    final now = ref.read(clockProvider)();
    final today = ref.read(todayProvider);
    final vaultFuture = ref.read(financeVaultProvider.future);
    final settingsFuture = ref.read(financeSettingsProvider.future);
    state = const AsyncLoading();
    try {
      if (uid == null) throw FinanceFailure.signedOut;
      final bytes = await picker.pickStatement();
      if (bytes == null) {
        if (ref.mounted) state = const AsyncData(null);
        return null;
      }
      final statement = parseBoursoStatement(decodeStatement(bytes));
      final vault = await vaultFuture;
      final settings = await settingsFuture;
      // Des mois scellés ailleurs : rien ne s'écrit par-dessus, l'écran
      // propose de les effacer d'abord.
      if (vault.unreadable.isNotEmpty) throw FinanceFailure.foreignData;
      var key = await keys.read(uid);
      final created = key == null;
      if (key == null) {
        // Le cache peut être vide alors que le serveur a des mois scellés
        // ailleurs (autre téléphone, réinstallation, hors ligne) : une clé
        // neuve les écraserait.
        if (await repository.hasData(uid)) throw FinanceFailure.foreignData;
        key = cipher.newKey();
        await keys.write(uid, key);
      }
      final plan = planImport(
        statement: statement,
        existing: vault.months,
        settings: settings,
        today: today,
      );
      final writes = Future.wait([
        if (plan.changedMonths.isNotEmpty || plan.expiredMonths.isNotEmpty)
          repository.saveMonths(
            uid,
            key,
            months: plan.changedMonths,
            deleted: plan.expiredMonths,
            now: now,
          ),
        repository.saveSettings(
          uid,
          key,
          settings.copyWith(lastImportAt: now),
          now: now,
        ),
      ]);
      // Un refus du serveur, plus tard, est annoncé par l'écran.
      unawaited(
        writes.then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) {
            if (ref.mounted) state = AsyncError(error, stackTrace);
          },
        ),
      );
      if (!ref.mounted) return plan.report;
      // La clé neuve ouvre les mois qui viennent d'être écrits.
      if (created) ref.invalidate(financeKeyProvider);
      ref
          .read(selectedFinanceMonthProvider.notifier)
          .show(plan.report.latestMonth);
      state = AsyncData(plan.report);
      return plan.report;
    } catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return null;
    }
  }
}

final statementImporterProvider =
    AsyncNotifierProvider.autoDispose<StatementImporter, ImportReport?>(
      StatementImporter.new,
    );
