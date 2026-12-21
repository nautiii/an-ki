import 'dart:convert';
import 'dart:typed_data';

import 'package:an_ki/core/extensions/firestore_extensions.dart';
import 'package:an_ki/core/providers/firebase_providers.dart';
import 'package:an_ki/features/birthday/domain/birth_date.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/domain/birthday_draft.dart';
import 'package:an_ki/features/birthday/domain/guest_merge_plan.dart';
import 'package:an_ki/features/birthday/domain/reminder_lead.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Anniversaires d'un compte : `user/{uid}/birthdays`, propriétaire par le
/// chemin (M10). Tant que le compte n'y est pas passé (`legacy`), l'ancienne
/// collection `birthday`, dont les documents portent le `uid` de leur
/// propriétaire (chaque requête filtre dessus) ; l'appelant sait où en est
/// le compte (`legacyBirthdaysProvider`).
///
/// Convertit documents ↔ domaine, photo base64 comprise. Ni logique métier,
/// ni texte d'UI, ni état.
class BirthdayRepository {
  BirthdayRepository({required this._firestore});

  final FirebaseFirestore _firestore;

  /// Anniversaires de [uid] depuis M10.
  CollectionReference<Map<String, dynamic>> _own(String uid) =>
      _firestore.collection('user').doc(uid).collection('birthdays');

  /// Ancienne collection, d'avant M10 : propriétaire par le champ `uid`.
  CollectionReference<Map<String, dynamic>> get _legacy =>
      _firestore.collection('birthday');

  /// Tous les anniversaires de [uid], là où ils sont.
  Query<Map<String, dynamic>> _all(String uid, {required bool legacy}) =>
      legacy ? _legacy.where('uid', isEqualTo: uid) : _own(uid);

  /// L'anniversaire [birthdayId] de [uid], là où il est.
  DocumentReference<Map<String, dynamic>> _doc(
    String uid,
    String birthdayId, {
    required bool legacy,
  }) => legacy ? _legacy.doc(birthdayId) : _own(uid).doc(birthdayId);

  /// Anniversaires de [uid] en temps réel. Un document sans date lisible est
  /// ignoré plutôt que de faire échouer toute la liste.
  Stream<List<Birthday>> watchBirthdays(String uid, {bool legacy = false}) =>
      _all(
        uid,
        legacy: legacy,
      ).snapshots().map((snapshot) => _birthdaysFrom(snapshot, legacy: legacy));

  /// Id d'un nouvel anniversaire, tiré sur place : l'app le connaît sans
  /// attendre le serveur, hors ligne compris. Le même aux deux chemins.
  String newBirthdayId() => _legacy.doc().id;

  /// Crée l'anniversaire [birthdayId] ([newBirthdayId]) : `set`, pour qu'une
  /// nouvelle tentative ne le double pas.
  Future<void> createBirthday(
    String uid,
    String birthdayId,
    BirthdayDraft draft, {
    bool legacy = false,
  }) => _doc(
    uid,
    birthdayId,
    legacy: legacy,
  ).set(_draftToMap(draft, uid: uid, legacy: legacy, update: false));

  /// Crée plusieurs anniversaires (import de contacts), par lots d'écritures
  /// envoyés d'un coup : Firestore les applique au cache local immédiatement,
  /// le Future attend le serveur.
  Future<void> createBirthdays(
    String uid,
    List<BirthdayDraft> drafts, {
    bool legacy = false,
  }) => _firestore.writeInBatches(
    drafts,
    (batch, draft) => batch.set(
      _doc(uid, newBirthdayId(), legacy: legacy),
      _draftToMap(draft, uid: uid, legacy: legacy, update: false),
    ),
  );

  /// Remplace les champs saisis ; la photo n'est réécrite que si le brouillon
  /// en apporte une nouvelle. Les rappels et le message de vœu propres restent
  /// tels quels.
  Future<void> updateBirthday(
    String uid,
    String birthdayId,
    BirthdayDraft draft, {
    bool legacy = false,
  }) => _doc(
    uid,
    birthdayId,
    legacy: legacy,
  ).update(_draftToMap(draft, uid: uid, legacy: legacy, update: true));

  /// Rappels propres à la personne : null revient au réglage par défaut
  /// (champ effacé), vide n'en envoie aucun.
  Future<void> updateReminders(
    String uid,
    String birthdayId,
    Set<ReminderLead>? reminders, {
    bool legacy = false,
  }) => _doc(uid, birthdayId, legacy: legacy).update({
    'reminders': switch (reminders) {
      final leads? => _remindersToList(leads),
      null => FieldValue.delete(),
    },
  });

  /// Message de vœu propre à la personne : null revient au message par
  /// défaut (champ effacé).
  Future<void> updateWishMessage(
    String uid,
    String birthdayId,
    String? message, {
    bool legacy = false,
  }) => _doc(
    uid,
    birthdayId,
    legacy: legacy,
  ).update({'wishMessage': message ?? FieldValue.delete()});

  /// Marque l'anniversaire de [year] souhaité. `arrayUnion` n'ajoute l'année
  /// qu'une fois et ne touche à aucun autre champ ; la propriété du document
  /// est vérifiée par les règles Firestore.
  Future<void> markWished(
    String uid,
    String birthdayId,
    int year, {
    bool legacy = false,
  }) => _doc(uid, birthdayId, legacy: legacy).update({
    'wishedYears': FieldValue.arrayUnion([year]),
  });

  /// Retire [year] des années souhaitées (« Annuler »).
  Future<void> unmarkWished(
    String uid,
    String birthdayId,
    int year, {
    bool legacy = false,
  }) => _doc(uid, birthdayId, legacy: legacy).update({
    'wishedYears': FieldValue.arrayRemove([year]),
  });

  /// Supprime un anniversaire. La propriété du document est vérifiée par les
  /// règles Firestore : pas de lecture préalable, qui retarderait l'écriture.
  Future<void> deleteBirthday(
    String uid,
    String birthdayId, {
    bool legacy = false,
  }) => _doc(uid, birthdayId, legacy: legacy).delete();

  /// Anniversaires de [uid] lus une fois (le serveur, ou le cache hors ligne).
  Future<List<Birthday>> fetchBirthdays(
    String uid, {
    bool legacy = false,
  }) async =>
      _birthdaysFrom(await _all(uid, legacy: legacy).get(), legacy: legacy);

  /// Copie sous `user/{uid}/birthdays` (M10) les anniversaires que [uid] a
  /// encore dans l'ancienne collection, aux mêmes ids, sauf ceux déjà
  /// copiés. Une fiche déjà au nouveau chemin peut y avoir changé (un autre
  /// appareil, une reprise d'invité) : elle n'est jamais écrasée, et
  /// refaite, la copie n'écrit rien. Lus sur le serveur : hors ligne, échoue
  /// avant d'écrire (le cache peut être partiel). Les anciens restent, de
  /// quoi revenir en arrière.
  ///
  /// Rend la main les lectures faites et les fiches écrites dans le cache :
  /// le nombre copié, et l'accusé du serveur à attendre ([acknowledged]).
  Future<({int copied, Future<void> acknowledged})> copyLegacyBirthdays(
    String uid,
  ) async {
    const server = GetOptions(source: Source.server);
    final legacy = await _legacy.where('uid', isEqualTo: uid).get(server);
    final copied = {
      for (final doc in (await _own(uid).get(server)).docs) doc.id,
    };
    final copies = [
      for (final doc in legacy.docs)
        if (!copied.contains(doc.id))
          if (_migrated(doc.data()) case final data?) (id: doc.id, data: data),
    ];
    // Documents entiers, photos comprises : des lots plus petits.
    final acknowledged = _firestore.writeInBatches(
      copies,
      (batch, copy) => batch.set(_own(uid).doc(copy.id), copy.data),
      perBatch: BatchedWrites.wholeDocumentsPerBatch,
    );
    return (copied: copies.length, acknowledged: acknowledged);
  }

  /// Marque les anniversaires de [uid], un invité, pour le compte Google
  /// [email] qui va les reprendre ([takeOver]), et les renvoie. Lus sur le
  /// serveur : hors ligne, échoue avant d'écrire ; le Future attend l'accusé
  /// du serveur, la marque doit y être avant que la session change.
  Future<List<Birthday>> markForTransfer(
    String uid,
    String email, {
    bool legacy = false,
  }) async {
    final snapshot = await _all(
      uid,
      legacy: legacy,
    ).get(const GetOptions(source: Source.server));
    await _firestore.writeInBatches(
      snapshot.docs,
      (batch, doc) => batch.update(doc.reference, {'transferTo': email}),
    );
    return _birthdaysFrom(snapshot, legacy: legacy);
  }

  /// Reprend pour [uid] des anniversaires que l'invité [guestUid] a marqués
  /// pour lui ([markForTransfer]) et dont [guestBirthdays] garde le contenu
  /// (le compte ne peut pas les lire) : ceux de [moves] sont copiés sous
  /// `user/{uid}/birthdays`, aux mêmes ids, avec les groupes donnés ; les
  /// fiches gardées de [fills], copiées ou déjà au compte, reçoivent ce que
  /// leurs doublons leur apportent ; puis les fiches de l'invité, copiées ou
  /// en double ([duplicates]), sont effacées, là où il les avait
  /// ([guestLegacy]). Les copies d'abord, jusqu'à l'accusé du serveur : un
  /// échec n'efface rien.
  Future<void> takeOver(
    String uid, {
    required String guestUid,
    required List<Birthday> guestBirthdays,
    required Map<String, List<String>> moves,
    required Iterable<String> duplicates,
    Map<String, BirthdayFill> fills = const {},
    bool guestLegacy = false,
  }) async {
    final guest = {
      for (final birthday in guestBirthdays) birthday.id: birthday,
    };
    final moved = {
      for (final MapEntry(key: id, value: categories) in moves.entries)
        if (guest[id] case final birthday?) id: (birthday, categories),
    };
    // Documents entiers, photos comprises : des lots plus petits.
    await _firestore.writeInBatches<void Function(WriteBatch)>(
      [
        for (final MapEntry(key: id, value: (birthday, categories))
            in moved.entries)
          (batch) => batch.set(
            _own(uid).doc(id),
            _birthdayToMap(birthday, categories: categories, fill: fills[id]),
          ),
        for (final MapEntry(key: id, value: fill) in fills.entries)
          if (!moves.containsKey(id))
            (batch) => batch.update(_own(uid).doc(id), _fillToMap(fill)),
      ],
      (batch, write) => write(batch),
      perBatch: BatchedWrites.wholeDocumentsPerBatch,
    );
    await _firestore.writeInBatches([
      ...moved.keys,
      ...duplicates,
    ], (batch, id) => batch.delete(_doc(guestUid, id, legacy: guestLegacy)));
  }

  /// Efface tous les anniversaires de [uid] (suppression du compte), aux
  /// deux chemins, par lots d'écritures : un gros import de contacts dépasse
  /// vite la limite d'un lot. Lu sur le serveur : hors ligne, l'effacement
  /// échoue avant de commencer (le cache peut être partiel, et ses écritures
  /// n'aboutiraient pas).
  Future<void> deleteAllUserBirthdays(String uid) async {
    const server = GetOptions(source: Source.server);
    final own = await _own(uid).get(server);
    final legacy = await _legacy.where('uid', isEqualTo: uid).get(server);
    await _firestore.writeInBatches([
      ...own.docs,
      ...legacy.docs,
    ], (batch, doc) => batch.delete(doc.reference));
  }
}

final birthdayRepositoryProvider = Provider<BirthdayRepository>(
  (ref) => BirthdayRepository(firestore: ref.watch(firestoreProvider)),
);

// Conversion Firestore ↔ domaine : privée au data layer. Lecture tolérante
// (champ absent → valeur par défaut) pour survivre aux anciens documents.
List<Birthday> _birthdaysFrom(
  QuerySnapshot<Map<String, dynamic>> snapshot, {
  required bool legacy,
}) => [for (final doc in snapshot.docs) ?_birthdayFromDoc(doc, legacy: legacy)];

Birthday? _birthdayFromDoc(
  DocumentSnapshot<Map<String, dynamic>> doc, {
  required bool legacy,
}) {
  final data = doc.data() ?? const <String, dynamic>{};
  final date = legacy ? _legacyDateFrom(data) : _dateFrom(data);
  if (date == null) return null;
  return Birthday(
    id: doc.id,
    name: data['name'] as String? ?? '',
    surname: data['surname'] as String? ?? '',
    date: date,
    categories: List<String>.from(
      data['categories'] as List<dynamic>? ?? const [],
    ),
    picture: _decodePicture(data['picture'] as String?),
    // Absent des documents écrits avant « souhaité » : jamais souhaité.
    wishedYears: [
      for (final year in data['wishedYears'] as List<dynamic>? ?? const [])
        if (year is int) year,
    ],
    reminders: _remindersFrom(data['reminders']),
    // Absent, ou vide : le message par défaut.
    wishMessage: switch (data['wishMessage']) {
      final String message when message.trim().isNotEmpty => message,
      _ => null,
    },
  );
}

/// Date de naissance d'un document M10 : `day` et `month`, `year` absent
/// quand on l'ignore ; null si elle n'existe pas au calendrier.
BirthDate? _dateFrom(Map<String, dynamic> data) {
  if ((data['day'], data['month']) case (final int day, final int month)) {
    final year = switch (data['year']) {
      final int year => year,
      _ => null,
    };
    if (month < 1 || month > 12 || day < 1) return null;
    // Sans année, une année bissextile : le 29 février existe.
    if (day > DateTime(year ?? _unknownYear, month + 1, 0).day) return null;
    return BirthDate(year: year, month: month, day: day);
  }
  return null;
}

/// Date de naissance d'un ancien document : minuit local d'un `date`, dont
/// l'année ne compte pas si `yearKnown` est faux.
BirthDate? _legacyDateFrom(Map<String, dynamic> data) {
  if (data['date'] case final Timestamp timestamp) {
    final date = timestamp.toDate();
    // Absent des documents écrits avant l'année facultative : année connue.
    final yearKnown = data['yearKnown'] as bool? ?? true;
    return BirthDate(
      year: yearKnown ? date.year : null,
      month: date.month,
      day: date.day,
    );
  }
  return null;
}

/// Un ancien document dans la forme de M10 : la date en jour, mois et année,
/// lue dans le fuseau du téléphone (le jour que l'app affichait) ; sans
/// `uid` (le chemin le dit), `date`, `yearKnown` ni marque de transfert. Les
/// autres champs passent tels quels. Null sans date : l'app ne le montrait
/// pas.
Map<String, Object?>? _migrated(Map<String, dynamic> data) {
  final date = _legacyDateFrom(data);
  if (date == null) return null;
  return {
    for (final MapEntry(:key, :value) in data.entries)
      if (!_legacyOnly.contains(key)) key: value,
    ..._dateToMap(date),
  };
}

/// Champs des anciens documents que la forme de M10 n'a plus.
const _legacyOnly = {'uid', 'date', 'yearKnown', 'transferTo'};

/// Rappels propres à la personne : absent (documents d'avant B6, ou réglage
/// par défaut) → null ; un nom inconnu (version plus récente) est ignoré.
Set<ReminderLead>? _remindersFrom(Object? stored) {
  if (stored is! List<dynamic>) return null;
  final leads = ReminderLead.values.asNameMap();
  return {for (final name in stored) ?leads[name]};
}

/// Rappels propres écrits dans l'ordre des [ReminderLead], par leur nom.
List<String> _remindersToList(Set<ReminderLead> leads) => [
  for (final lead in ReminderLead.values)
    if (leads.contains(lead)) lead.name,
];

/// Les champs qu'une fiche gardée reçoit de ses doublons : les années
/// souhaitées s'ajoutent aux siennes (`arrayUnion`), le reste ne vient que
/// là où il manque.
Map<String, Object> _fillToMap(BirthdayFill fill) => {
  if (fill.picture case final picture?) 'picture': base64Encode(picture),
  if (fill.wishedYears.isNotEmpty)
    'wishedYears': FieldValue.arrayUnion(fill.wishedYears),
  if (fill.reminders case final leads?) 'reminders': _remindersToList(leads),
  'wishMessage': ?fill.wishMessage,
};

/// Une fiche reprise d'un invité, entière (le compte qui la copie ne lit pas
/// l'original), avec ses nouveaux [categories] et ce que lui apportent ses
/// doublons ([fill] : les années souhaitées s'ajoutent, le reste remplace ce
/// qui manquait).
Map<String, Object> _birthdayToMap(
  Birthday birthday, {
  required List<String> categories,
  BirthdayFill? fill,
}) {
  final picture = fill?.picture ?? birthday.picture;
  final reminders = fill?.reminders ?? birthday.reminders;
  final wishedYears = {...birthday.wishedYears, ...?fill?.wishedYears};
  return {
    'name': birthday.name,
    'surname': birthday.surname,
    ..._dateToMap(birthday.date),
    'categories': categories,
    'picture': ?(picture == null ? null : base64Encode(picture)),
    'wishedYears': [...wishedYears]..sort(),
    'reminders': ?(reminders == null ? null : _remindersToList(reminders)),
    'wishMessage': ?(fill?.wishMessage ?? birthday.wishMessage),
  };
}

/// Photo stockée en base64 dans le document ; null si absente ou corrompue.
Uint8List? _decodePicture(String? encoded) {
  if (encoded == null) return null;
  try {
    return base64Decode(encoded);
  } on FormatException {
    return null;
  }
}

/// Année d'un ancien document dont l'année de naissance est inconnue :
/// bissextile, pour que le 29 février tienne ; `yearKnown: false` dit de
/// l'ignorer.
const _unknownYear = 2000;

/// Date de naissance dans la forme de M10 : `year` seulement s'il est connu.
Map<String, int> _dateToMap(BirthDate date) => {
  'day': date.day,
  'month': date.month,
  'year': ?date.year,
};

/// Champs saisis d'un brouillon, à leur place. Ancien chemin : `date` à
/// minuit local, `yearKnown` toujours écrit (une modification qui ajoute
/// l'année doit effacer un `false` précédent : `update` ne touche que les
/// champs donnés) et le `uid`. Nouveau chemin : jour, mois, et l'année, que
/// la modification ([update]) efface quand elle n'est plus connue.
Map<String, Object> _draftToMap(
  BirthdayDraft draft, {
  required String uid,
  required bool legacy,
  required bool update,
}) => {
  'name': draft.name.trim(),
  'surname': draft.surname.trim(),
  if (legacy) ...{
    'date': Timestamp.fromDate(
      DateTime(
        draft.date.year ?? _unknownYear,
        draft.date.month,
        draft.date.day,
      ),
    ),
    'yearKnown': draft.date.year != null,
    'uid': uid,
  } else ...{
    'day': draft.date.day,
    'month': draft.date.month,
    if (draft.date.year case final year?)
      'year': year
    else if (update)
      'year': FieldValue.delete(),
  },
  'categories': draft.categories,
  if (draft.picture case final picture?) 'picture': base64Encode(picture),
};
