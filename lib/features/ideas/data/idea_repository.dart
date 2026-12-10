import 'dart:async';

import 'package:an_ki/core/extensions/firestore_extensions.dart';
import 'package:an_ki/core/providers/firebase_providers.dart';
import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/domain/idea_draft.dart';
import 'package:an_ki/features/ideas/domain/idea_failure.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final ideaRepositoryProvider = Provider<IdeaRepository>(
  (ref) => IdeaRepository(firestore: ref.watch(firestoreProvider)),
);

/// Idées cadeaux d'un utilisateur dans Firestore : `user/{uid}/ideas`, une
/// idée par document (skill firebase, `schema.md` §13).
///
/// Convertit documents ↔ domaine et traduit les erreurs de Firestore en
/// [IdeaFailure], sauf celles des méthodes de compte ([deleteAllUserIdeas],
/// [markForTransfer], [takeOver]) : leurs appelants (`settings`, par les
/// crochets des modules) lisent la `FirebaseException` (`unavailable` : hors
/// ligne). Ni logique métier, ni texte d'UI, ni état. Les écritures se
/// résolvent à l'accusé du serveur : l'UI ne les attend pas.
class IdeaRepository {
  IdeaRepository({required this._firestore});

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _ideas(String uid) =>
      _firestore.collection('user').doc(uid).collection('ideas');

  // --- Lecture ---

  /// Toutes les idées de [uid], en temps réel ; l'ordre est celui de
  /// Firestore, au domaine de trier (`personIdeas`). Une idée sans personne
  /// (réservé à une boîte « à trier ») est ignorée.
  Stream<List<Idea>> watchIdeas(String uid) =>
      _ideas(uid)
          .snapshots()
          .map((snapshot) => snapshot.docs.map(_ideaFromDoc).nonNulls.toList())
          .transform(
            StreamTransformer.fromHandlers(
              handleError: (error, stack, sink) => sink.addError(
                error is FirebaseException ? IdeaFailure.failed : error,
                stack,
              ),
            ),
          );

  // --- Écriture ---

  /// Id d'une nouvelle idée, tiré sur place : l'app le connaît sans attendre
  /// le serveur, hors ligne compris.
  String newIdeaId(String uid) => _ideas(uid).doc().id;

  /// Crée l'idée [ideaId] ([newIdeaId]) pour [personId] : `set`, pour
  /// qu'une nouvelle tentative ne la double pas.
  Future<void> createIdea(
    String uid,
    String ideaId, {
    required String personId,
    required IdeaDraft draft,
    required DateTime createdAt,
  }) => _guard(
    () => _ideas(uid).doc(ideaId).set({
      'personId': personId,
      'title': draft.title,
      'url': ?draft.url,
      'createdAt': Timestamp.fromDate(createdAt),
    }),
  );

  /// Remplace le texte et le lien ; un lien retiré est effacé du document.
  Future<void> updateIdea(String uid, String ideaId, IdeaDraft draft) => _guard(
    () => _ideas(uid).doc(ideaId).update({
      'title': draft.title,
      'url': draft.url ?? FieldValue.delete(),
    }),
  );

  /// Marque l'idée offerte, à [at].
  Future<void> setGiven(String uid, String ideaId, DateTime at) => _guard(
    () => _ideas(uid).doc(ideaId).update({'givenAt': Timestamp.fromDate(at)}),
  );

  /// La remet parmi les idées (« Annuler », « Remettre dans les idées »).
  Future<void> clearGiven(String uid, String ideaId) => _guard(
    () => _ideas(uid).doc(ideaId).update({'givenAt': FieldValue.delete()}),
  );

  Future<void> deleteIdea(String uid, String ideaId) =>
      _guard(() => _ideas(uid).doc(ideaId).delete());

  /// Efface les idées de [personId] (sa fiche vient d'être supprimée). Lues
  /// là où elles sont, cache compris : hors ligne, l'effacement part avec
  /// les autres écritures en attente.
  Future<void> deleteIdeasOf(String uid, String personId) => _guard(() async {
    final snapshot = await _ideas(uid)
        .where('personId', isEqualTo: personId)
        .get();
    await _firestore.writeInBatches(
      snapshot.docs,
      (batch, doc) => batch.delete(doc.reference),
    );
  });

  // --- Compte ---

  /// Efface toutes les idées de [uid] (suppression du compte). Lues sur le
  /// serveur : hors ligne, rien ne commence (`FirebaseException`
  /// `unavailable`).
  Future<void> deleteAllUserIdeas(String uid) async {
    final snapshot = await _ideas(uid).get(_server);
    await _firestore.writeInBatches(
      snapshot.docs,
      (batch, doc) => batch.delete(doc.reference),
    );
  }

  /// Marque les idées de [uid], un invité, pour le compte Google [email] qui
  /// va les reprendre ([takeOver]), et les renvoie : ce compte ne pourra pas
  /// les lire. Lues sur le serveur ; le Future attend l'accusé.
  Future<List<Idea>> markForTransfer(String uid, String email) async {
    final snapshot = await _ideas(uid).get(_server);
    await _firestore.writeInBatches(
      snapshot.docs,
      (batch, doc) => batch.update(doc.reference, {'transferTo': email}),
    );
    return snapshot.docs.map(_ideaFromDoc).nonNulls.toList();
  }

  /// Reprend pour [targetUid] les idées [ideas] de l'invité [guestUid] : les
  /// copie sous son chemin, chacune pour sa personne ou, si cette fiche était
  /// un doublon effacé, pour la fiche gardée ([keptPeople]) ; puis, la copie
  /// acquise, efface les documents marqués de l'invité.
  Future<void> takeOver(
    String targetUid, {
    required String guestUid,
    required List<Idea> ideas,
    required Map<String, String> keptPeople,
  }) async {
    await _firestore.writeInBatches(
      ideas,
      (batch, idea) => batch.set(_ideas(targetUid).doc(idea.id), {
        ..._ideaToMap(idea),
        'personId': keptPeople[idea.personId] ?? idea.personId,
      }),
    );
    await _firestore.writeInBatches(
      ideas,
      (batch, idea) => batch.delete(_ideas(guestUid).doc(idea.id)),
    );
  }
}

const _server = GetOptions(source: Source.server);

/// Exécute [operation] en traduisant les erreurs de Firestore en
/// [IdeaFailure.failed], pile d'appels gardée.
Future<T> _guard<T>(Future<T> Function() operation) async {
  try {
    return await operation();
  } on FirebaseException catch (_, stack) {
    Error.throwWithStackTrace(IdeaFailure.failed, stack);
  }
}

// --- Conversions, privées au data layer. Lecture tolérante : un champ
// absent ou d'un autre type prend sa valeur par défaut. ---

/// Une idée ; null sans personne (réservé, jamais écrit à l'étape 1).
Idea? _ideaFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
  final data = doc.data() ?? const <String, dynamic>{};
  final personId = data['personId'];
  if (personId is! String || personId.isEmpty) return null;
  return Idea(
    id: doc.id,
    personId: personId,
    title: switch (data['title']) {
      final String title => title,
      _ => '',
    },
    url: switch (data['url']) {
      final String url when url.isNotEmpty => url,
      _ => null,
    },
    // Absent : la plus ancienne.
    createdAt:
        _dateOf(data['createdAt']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    givenAt: _dateOf(data['givenAt']),
  );
}

DateTime? _dateOf(Object? stored) => switch (stored) {
  final Timestamp timestamp => timestamp.toDate(),
  _ => null,
};

Map<String, Object> _ideaToMap(Idea idea) => {
  'personId': idea.personId,
  'title': idea.title,
  'url': ?idea.url,
  'createdAt': Timestamp.fromDate(idea.createdAt),
  if (idea.givenAt case final givenAt?) 'givenAt': Timestamp.fromDate(givenAt),
};
