import 'package:an_ki/core/providers/pending_ids.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/ideas/data/idea_repository.dart';
import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/domain/person_ideas.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Idées cadeaux de l'utilisateur courant, toutes personnes confondues, en
/// temps réel ; liste vide hors session. Dérivé de [currentUidProvider] :
/// connexion, changement de compte et déconnexion relancent ou coupent
/// l'abonnement.
final ideasProvider = StreamProvider<List<Idea>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(ideaRepositoryProvider).watchIdeas(uid);
});

/// Idées supprimées mais encore rattrapables (« Annuler ») : masquées
/// ([PendingIds]).
final pendingIdeaDeletionsProvider = NotifierProvider<PendingIds, Set<String>>(
  () => PendingIds(currentUidProvider),
);

/// Les idées d'une personne, pour sa page : chargement et erreur du flux tels
/// quels, puis ses idées ouvertes et offertes ([personIdeas]), sans celles
/// en cours de suppression.
final personIdeasProvider = Provider.autoDispose
    .family<AsyncValue<PersonIdeas>, String>((ref, personId) {
      final hidden = ref.watch(pendingIdeaDeletionsProvider);
      return ref
          .watch(ideasProvider)
          .whenData((ideas) => personIdeas(ideas, personId, hidden: hidden));
    });
