import 'package:an_ki/core/text/text_folding.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/domain/birthday_category.dart';
import 'package:an_ki/features/birthday/domain/contact_import_preview.dart';
import 'package:an_ki/features/birthday/domain/reminder_lead.dart';
import 'package:flutter/foundation.dart';

/// Ce que devient l'agenda d'un invité dans le compte Google qu'il ouvre
/// (B5.5) : ses anniversaires passent au compte, sauf ceux que le compte
/// connaît déjà ; ses groupes rejoignent ceux du compte de même nom, ou y
/// sont recréés.
class const GuestMergePlan({
  /// Anniversaires de l'invité repris par le compte : id → ses groupes, ceux
  /// de l'invité remplacés par leurs équivalents du compte.
  required final Map<String, List<String>> moves,

  /// Anniversaires de l'invité que le compte a déjà (même personne), ou qu'il
  /// avait lui-même en double : effacés, la fiche gardée l'emporte.
  required final List<String> duplicates,

  /// Chaque doublon de [duplicates] → la fiche gardée pour cette personne :
  /// celle du compte, ou la première de l'invité. Ce qui ne vit que sur le
  /// téléphone (la liaison à un contact) y passe.
  required final Map<String, String> keptFor,

  /// Groupes de l'invité sans équivalent dans le compte : recréés chez lui,
  /// sous leur id.
  required final List<BirthdayCategory> newGroups,

  /// Fiche gardée → ce que ses doublons lui apportent (ux D29) : ce qui lui
  /// manque et qu'un doublon avait. Absente quand ils n'apportent rien.
  final Map<String, BirthdayFill> fills = const {},
}) {
  @override
  bool operator ==(Object other) =>
      other is GuestMergePlan &&
      other.moves.length == moves.length &&
      moves.entries.every(
        (move) => listEquals(other.moves[move.key], move.value),
      ) &&
      listEquals(other.duplicates, duplicates) &&
      mapEquals(other.keptFor, keptFor) &&
      listEquals(other.newGroups, newGroups) &&
      mapEquals(other.fills, fills);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(moves.keys),
    Object.hashAll(duplicates),
    Object.hashAll(newGroups),
    Object.hashAll(fills.keys),
  );
}

/// Ce qu'une fiche gardée reçoit de ses doublons effacés : jamais ce qu'elle
/// a déjà. Chaque champ null (ou vide) la laisse telle quelle.
class const BirthdayFill({
  /// La photo d'un doublon, quand la fiche n'en a pas.
  final Uint8List? picture,

  /// Les années souhaitées d'un doublon qu'elle n'a pas, triées : elles
  /// s'ajoutent aux siennes.
  final List<int> wishedYears = const [],

  /// Les rappels propres d'un doublon, quand la fiche suit le réglage par
  /// défaut. Jamais « aucun rappel » : couper les rappels d'une personne
  /// reste un choix fait sur le compte lui-même.
  final Set<ReminderLead>? reminders,

  /// Le message de vœu propre d'un doublon, quand la fiche n'en a pas.
  final String? wishMessage,
}) {
  /// Vrai quand rien ne change la fiche.
  bool get isEmpty =>
      picture == null &&
      wishedYears.isEmpty &&
      reminders == null &&
      wishMessage == null;

  @override
  bool operator ==(Object other) =>
      other is BirthdayFill &&
      listEquals(other.picture, picture) &&
      listEquals(other.wishedYears, wishedYears) &&
      setEquals(other.reminders, reminders) &&
      other.wishMessage == wishMessage;

  @override
  int get hashCode => Object.hash(
    picture?.length,
    Object.hashAll(wishedYears),
    switch (reminders) {
      final leads? => Object.hashAllUnordered(leads),
      null => null,
    },
    wishMessage,
  );
}

/// Ce que les doublons [duplicates] apportent à la fiche gardée [kept] : le
/// premier qui a ce qui lui manque l'emporte, les années souhaitées
/// s'ajoutent toutes.
BirthdayFill _fillFrom(Birthday kept, Iterable<Birthday> duplicates) {
  Uint8List? picture;
  Set<ReminderLead>? reminders;
  String? wishMessage;
  final years = <int>{};
  for (final duplicate in duplicates) {
    picture ??= kept.picture == null ? duplicate.picture : null;
    if (kept.reminders == null && (duplicate.reminders?.isNotEmpty ?? false)) {
      reminders ??= duplicate.reminders;
    }
    wishMessage ??= kept.wishMessage == null ? duplicate.wishMessage : null;
    years.addAll(duplicate.wishedYears);
  }
  return BirthdayFill(
    picture: picture,
    wishedYears: (years..removeAll(kept.wishedYears)).toList()..sort(),
    reminders: reminders,
    wishMessage: wishMessage,
  );
}

/// Prépare la reprise par un compte ([target], ses groupes [targetGroups])
/// des anniversaires [guest] d'un invité et de ses groupes [guestGroups].
///
/// Même personne : la règle de l'import ([personKey]). Même groupe : même nom
/// replié ([foldForMatching]). Un groupe prédéfini, ou inconnu de l'invité,
/// garde son id.
GuestMergePlan planGuestMerge({
  required List<Birthday> guest,
  required List<BirthdayCategory> guestGroups,
  required List<Birthday> target,
  required List<BirthdayCategory> targetGroups,
}) {
  final targetGroupIds = {
    for (final group in targetGroups) foldForMatching(group.name): group.id,
  };
  final groupIds = <String, String>{};
  final newGroups = <BirthdayCategory>[];
  for (final group in guestGroups) {
    if (targetGroupIds[foldForMatching(group.name)] case final same?) {
      groupIds[group.id] = same;
    } else {
      newGroups.add(group);
    }
  }

  final known = {
    for (final birthday in target)
      personKey(birthday.fullName, birthday.date): birthday,
  };
  final moves = <String, List<String>>{};
  final duplicates = <String>[];
  final keptFor = <String, String>{};
  // Fiche gardée → ses doublons, dans l'ordre de l'invité.
  final duplicatesOf = <String, List<Birthday>>{};
  final keptById = <String, Birthday>{};
  for (final birthday in guest) {
    // Deux fiches de l'invité pour la même personne : la seconde est un
    // doublon de la première.
    final key = personKey(birthday.fullName, birthday.date);
    if (known[key] case final kept?) {
      duplicates.add(birthday.id);
      keptFor[birthday.id] = kept.id;
      keptById[kept.id] = kept;
      (duplicatesOf[kept.id] ??= []).add(birthday);
      continue;
    }
    known[key] = birthday;
    moves[birthday.id] = {
      for (final id in birthday.categories) groupIds[id] ?? id,
    }.toList();
  }
  return GuestMergePlan(
    moves: moves,
    duplicates: duplicates,
    keptFor: keptFor,
    newGroups: newGroups,
    fills: {
      for (final MapEntry(key: id, value: others) in duplicatesOf.entries)
        if (_fillFrom(keptById[id]!, others) case final fill when !fill.isEmpty)
          id: fill,
    },
  );
}
