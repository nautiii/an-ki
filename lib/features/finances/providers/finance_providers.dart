import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_key.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/finance_vault.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Données déchiffrées : `autoDispose`, elles ne vivent que tant qu'un écran
// déverrouillé les montre. Finances refermé ou quitté, elles quittent la
// mémoire.

/// Clé de Finances du compte connecté sur ce téléphone ; null s'il n'en a
/// pas (rien importé ici). Une erreur ([FinanceFailure.keyStorage]) quand le
/// stockage sécurisé ne répond pas.
final financeKeyProvider = FutureProvider.autoDispose<FinanceKey?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return null;
  return ref.watch(financeKeyStoreProvider).read(uid);
});

/// Mois de Finances du compte connecté, ouverts sur ce téléphone ; ceux
/// qu'il ne peut pas ouvrir sont nommés à part.
final financeVaultProvider = StreamProvider.autoDispose<FinanceVault>((
  ref,
) async* {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) {
    yield FinanceVault.empty;
    return;
  }
  // Tout se lit avant l'attente : après elle, le provider a pu être
  // reconstruit (clé relue), et son `ref` ne sert plus.
  final repository = ref.watch(financeRepositoryProvider);
  final key = await ref.watch(financeKeyProvider.future);
  if (!ref.mounted) return;
  yield* repository.watchMonths(uid, key);
});

/// Réglages de Finances du compte connecté : règles par libellé, catégories
/// hors budget, dernier import.
final financeSettingsProvider = StreamProvider.autoDispose<FinanceSettings>((
  ref,
) async* {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) {
    yield FinanceSettings.empty;
    return;
  }
  final repository = ref.watch(financeRepositoryProvider);
  final key = await ref.watch(financeKeyProvider.future);
  if (!ref.mounted) return;
  yield* repository.watchSettings(uid, key);
});
