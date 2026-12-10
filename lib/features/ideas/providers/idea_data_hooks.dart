import 'package:an_ki/core/providers/user_data_hooks.dart';
import 'package:an_ki/features/ideas/data/idea_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Effaceur des idées d'un compte (suppression du compte). Branché par
/// `app/` dans l'effaceur du module Anniversaires.
final ideaDataEraserProvider = Provider<UserDataEraser>(
  (ref) => ref.watch(ideaRepositoryProvider).deleteAllUserIdeas,
);

/// Effaceur des idées d'une personne, quand sa fiche est supprimée. Branché
/// par `app/` dans le registre des modules.
final ideaPersonEraserProvider = Provider<PersonDataEraser>(
  (ref) => ref.watch(ideaRepositoryProvider).deleteIdeasOf,
);

/// Reprise des idées d'un invité par un compte Google existant : l'invité
/// les marque et les lit (sur le serveur) avant la connexion ; le compte
/// cible, une fois ouvert, les copie sous son chemin, chacune pour la fiche
/// gardée de sa personne, puis efface celles de l'invité. Branchée par
/// `app/` dans le registre des modules.
final ideaGuestTransferProvider = Provider<GuestDataTransfer>((ref) {
  final repository = ref.watch(ideaRepositoryProvider);
  return (String guestUid, String email) async {
    final marked = await repository.markForTransfer(guestUid, email);
    return (String targetUid, Map<String, String> keptPeople) async {
      if (marked.isEmpty) return;
      await repository.takeOver(
        targetUid,
        guestUid: guestUid,
        ideas: marked,
        keptPeople: keptPeople,
      );
    };
  };
});
