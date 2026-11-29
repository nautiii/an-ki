import 'package:an_ki/core/providers/user_data_hooks.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Effaceur des données de Finances (suppression du compte) : ses mois et
/// ses réglages sur le serveur, puis la clé de ce téléphone, au mieux : sans
/// les documents, une clé restée ne scelle plus rien. Branché par `app/`
/// dans le registre des modules.
final financeDataEraserProvider = Provider<UserDataEraser>((ref) {
  final repository = ref.watch(financeRepositoryProvider);
  final keys = ref.watch(financeKeyStoreProvider);
  return (String uid) async {
    await repository.deleteAllUserData(uid);
    try {
      await keys.delete(uid);
    } on FinanceFailure {
      // Stockage sécurisé indisponible : la suppression du compte continue.
    }
  };
});
