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
/// chemin.
///
/// Convertit documents ↔ domaine, photo base64 comprise. Ni logique métier,
/// ni texte d'UI, ni état.
class BirthdayRepository {
  BirthdayRepository({required this._firestore});

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _own(String uid) =>
      _firestore.collection('user').doc(uid).collection('birthdays');

  /// Anniversaires de [uid] en temps réel. Un document sans date lisible est
  /// ignoré plutôt que de faire échouer toute la liste.
  Stream<List<Birthday>> watchBirthdays(String uid) =>
      _own(uid).snapshots().map(_birthdaysFrom);

  /// Id d'un nouvel anniversaire, tiré sur place : l'app le connaît sans
  /// attendre le serveur, hors ligne compris.
  String newBirthdayId() => _firestore.collection('user').doc().id;

  /// Crée l'anniversaire [birthdayId] ([newBirthdayId]) : `set`, pour qu'une
  /// nouvelle tentative ne le double pas.
  Future<void> createBirthday(
    String uid,
    String birthdayId,
    BirthdayDraft draft,
  ) => _own(uid).doc(birthdayId).set(_draftToMap(draft, update: false));

  /// Crée plusieurs anniversaires (import de contacts), par lots d'écritures
  /// envoyés d'un coup : Firestore les applique au cache local immédiatement,
  /// le Future attend le serveur.
  Future<void> createBirthdays(String uid, List<BirthdayDraft> drafts) =>
      _firestore.writeInBatches(
        drafts,
        (batch, draft) => batch.set(
          _own(uid).doc(newBirthdayId()),
          _draftToMap(draft, update: false),
        ),
      );

  /// Remplace les champs saisis ; la photo n'est réécrite que si le brouillon
  /// en apporte une nouvelle. Les rappels et le message de vœu propres restent
  /// tels quels.
  Future<void> updateBirthday(
    String uid,
    String birthdayId,
    BirthdayDraft draft,
  ) => _own(uid).doc(birthdayId).update(_draftToMap(draft, update: true));

  /// Rappels propres à la personne : null revient au réglage par défaut
  /// (champ effacé), vide n'en envoie aucun.
  Future<void> updateReminders(
    String uid,
    String birthdayId,
    Set<ReminderLead>? reminders,
  ) => _own(uid).doc(birthdayId).update({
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
    String? message,
  ) =>
      _own(uid)
          .doc(birthdayId)
          .update({'wishMessage': message ?? FieldValue.delete()});

  /// Marque l'anniversaire de [year] souhaité. `arrayUnion` n'ajoute l'année
  /// qu'une fois et ne touche à aucun autre champ ; la propriété du document
  /// est vérifiée par les règles Firestore.
  Future<void> markWished(String uid, String birthdayId, int year) =>
      _own(uid).doc(birthdayId).update({
        'wishedYears': FieldValue.arrayUnion([year]),
      });

  /// Retire [year] des années souhaitées (« Annuler »).
  Future<void> unmarkWished(String uid, String birthdayId, int year) =>
      _own(uid).doc(birthdayId).update({
        'wishedYears': FieldValue.arrayRemove([year]),
      });

  /// Supprime un anniversaire. La propriété du document est vérifiée par les
  /// règles Firestore : pas de lecture préalable, qui retarderait l'écriture.
  Future<void> deleteBirthday(String uid, String birthdayId) =>
      _own(uid).doc(birthdayId).delete();

  /// Anniversaires de [uid] lus une fois (le serveur, ou le cache hors ligne).
  Future<List<Birthday>> fetchBirthdays(String uid) async =>
      _birthdaysFrom(await _own(uid).get());

  /// Marque les anniversaires de [uid], un invité, pour le compte Google
  /// [email] qui va les reprendre ([takeOver]), et les renvoie. Lus sur le
  /// serveur : hors ligne, échoue avant d'écrire ; le Future attend l'accusé
  /// du serveur, la marque doit y être avant que la session change.
  Future<List<Birthday>> markForTransfer(String uid, String email) async {
    final snapshot = await _own(uid)
        .get(const GetOptions(source: Source.server));
    await _firestore.writeInBatches(
      snapshot.docs,
      (batch, doc) => batch.update(doc.reference, {'transferTo': email}),
    );
    return _birthdaysFrom(snapshot);
  }

  /// Reprend pour [uid] des anniversaires que l'invité [guestUid] a marqués
  /// pour lui ([markForTransfer]) et dont [guestBirthdays] garde le contenu
  /// (le compte ne peut pas les lire) : ceux de [moves] sont copiés sous
  /// `user/{uid}/birthdays`, aux mêmes ids, avec les groupes donnés ; les
  /// fiches gardées de [fills], copiées ou déjà au compte, reçoivent ce que
  /// leurs doublons leur apportent ; puis les fiches de l'invité, copiées ou
  /// en double ([duplicates]), sont effacées. Les copies d'abord,
  /// jusqu'à l'accusé du serveur : un échec n'efface rien.
  Future<void> takeOver(
    String uid, {
    required String guestUid,
    required List<Birthday> guestBirthdays,
    required Map<String, List<String>> moves,
    required Iterable<String> duplicates,
    Map<String, BirthdayFill> fills = const {},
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
    ], (batch, id) => batch.delete(_own(guestUid).doc(id)));
  }

  /// Efface tous les anniversaires de [uid] (suppression du compte), par
  /// lots d'écritures : un gros import de contacts dépasse vite la limite
  /// d'un lot. Lu sur le serveur : hors ligne, l'effacement
  /// échoue avant de commencer (le cache peut être partiel, et ses écritures
  /// n'aboutiraient pas).
  Future<void> deleteAllUserBirthdays(String uid) async {
    final snapshot = await _own(uid)
        .get(const GetOptions(source: Source.server));
    await _firestore.writeInBatches(
      snapshot.docs,
      (batch, doc) => batch.delete(doc.reference),
    );
  }
}

final birthdayRepositoryProvider = Provider<BirthdayRepository>(
  (ref) => BirthdayRepository(firestore: ref.watch(firestoreProvider)),
);

// Conversion Firestore ↔ domaine : privée au data layer. Lecture tolérante
// (champ absent → valeur par défaut) pour survivre aux anciens documents.
List<Birthday> _birthdaysFrom(QuerySnapshot<Map<String, dynamic>> snapshot) => [
  for (final doc in snapshot.docs) ?_birthdayFromDoc(doc),
];

Birthday? _birthdayFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
  final data = doc.data() ?? const <String, dynamic>{};
  final date = _dateFrom(data);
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

/// Date de naissance d'un document : `day` et `month`, `year` absent
/// quand on l'ignore ; null si elle n'existe pas au calendrier.
BirthDate? _dateFrom(Map<String, dynamic> data) {
  if ((data['day'], data['month']) case (final int day, final int month)) {
    final year = switch (data['year']) {
      final int year => year,
      _ => null,
    };
    if (month < 1 || month > 12 || day < 1) return null;
    // Sans année, une année bissextile : le 29 février existe.
    if (day > DateTime(year ?? _leapYear, month + 1, 0).day) return null;
    return BirthDate(year: year, month: month, day: day);
  }
  return null;
}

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

/// Année bissextile où vérifier une date sans année : le 29 février existe.
const _leapYear = 2000;

/// Date de naissance d'un document : `year` seulement s'il est connu.
Map<String, int> _dateToMap(BirthDate date) => {
  'day': date.day,
  'month': date.month,
  'year': ?date.year,
};

/// Champs saisis d'un brouillon : la modification ([update]) efface l'année
/// quand elle n'est plus connue (`update` ne touche que les champs donnés).
Map<String, Object> _draftToMap(BirthdayDraft draft, {required bool update}) =>
    {
      'name': draft.name.trim(),
      'surname': draft.surname.trim(),
      ..._dateToMap(draft.date),
      if (update && draft.date.year == null) 'year': FieldValue.delete(),
      'categories': draft.categories,
      if (draft.picture case final picture?) 'picture': base64Encode(picture),
    };
