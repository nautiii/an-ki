import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/ideas/data/idea_repository.dart';
import 'package:an_ki/features/ideas/data/link_opener.dart';
import 'package:an_ki/features/ideas/domain/idea_draft.dart';
import 'package:an_ki/features/ideas/domain/idea_failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Écritures sur les idées cadeaux (ViewModel des actions) et état de la
/// dernière : `AsyncLoading` pendant l'écriture, `AsyncError` portant un
/// [IdeaFailure] si elle échoue, sinon `AsyncData`.
///
/// Écritures optimistes : l'UI n'attend pas ces méthodes. Firestore applique
/// l'écriture au cache tout de suite (le flux d'idées se met à jour) et ne
/// résout le Future qu'à l'accusé du serveur, jamais hors ligne. La section
/// des idées écoute ce provider pour signaler un échec.
class IdeaEditor extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Note [draft] pour [personId], datée de maintenant : elle prend place
  /// en bas de la liste. Un brouillon invalide n'écrit rien.
  Future<void> add(String personId, IdeaDraft draft) {
    if (!draft.isValid) return Future.value();
    final now = ref.read(clockProvider)();
    return _write((uid, repository) {
      return repository.createIdea(
        uid,
        repository.newIdeaId(uid),
        personId: personId,
        draft: draft,
        createdAt: now,
      );
    });
  }

  /// Remplace le texte et le lien de [ideaId]. Un brouillon invalide n'écrit
  /// rien.
  Future<void> edit(String ideaId, IdeaDraft draft) {
    if (!draft.isValid) return Future.value();
    return _write(
      (uid, repository) => repository.updateIdea(uid, ideaId, draft),
    );
  }

  /// Marque [ideaId] offerte, maintenant.
  Future<void> markGiven(String ideaId) {
    final now = ref.read(clockProvider)();
    return _write((uid, repository) => repository.setGiven(uid, ideaId, now));
  }

  /// La remet parmi les idées.
  Future<void> unmarkGiven(String ideaId) =>
      _write((uid, repository) => repository.clearGiven(uid, ideaId));

  /// Supprime [ideaId]. [uid] est le compte connecté quand la suppression a
  /// commencé : différée par « Annuler », elle est abandonnée si le compte a
  /// changé entre-temps.
  Future<void> delete(String ideaId, {required String? uid}) async {
    if (uid == null || uid != ref.read(currentUidProvider)) return;
    await _write((uid, repository) => repository.deleteIdea(uid, ideaId));
  }

  /// Ouvre [url] hors d'AnKi ; faux quand aucune app ne le prend. Ne touche
  /// pas à l'état des écritures.
  Future<bool> openLink(String url) async {
    try {
      await ref.read(linkOpenerProvider).open(url);
      return true;
    } on IdeaFailure {
      return false;
    }
  }

  /// Exécute une écriture pour l'utilisateur courant et publie son issue.
  /// Hors session, ne fait rien.
  Future<void> _write(
    Future<void> Function(String uid, IdeaRepository repository) write,
  ) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    final repository = ref.read(ideaRepositoryProvider);
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() => write(uid, repository));
    // Le provider a pu être libéré pendant l'attente (page fermée).
    if (ref.mounted) state = result;
  }
}

final ideaEditorProvider = AsyncNotifierProvider.autoDispose<IdeaEditor, void>(
  IdeaEditor.new,
);
