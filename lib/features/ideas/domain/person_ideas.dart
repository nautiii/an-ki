import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:flutter/foundation.dart';

/// Les idées d'une personne, telles que sa page les montre.
class const PersonIdeas({
  /// Encore à offrir, dans l'ordre où elles ont été notées : la plus récente
  /// en dernier, juste au-dessus du champ d'ajout.
  required final List<Idea> open,

  /// Déjà offertes, la plus récemment offerte d'abord.
  required final List<Idea> given,
}) {
  static const empty = PersonIdeas(open: [], given: []);

  bool get isEmpty => open.isEmpty && given.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is PersonIdeas &&
      listEquals(other.open, open) &&
      listEquals(other.given, given);

  @override
  int get hashCode => Object.hash(Object.hashAll(open), Object.hashAll(given));
}

/// Les idées de [personId] parmi [ideas], hormis celles de [hidden] (une
/// suppression en attente de « Annuler ») : les ouvertes par `createdAt`
/// croissant, les offertes par `givenAt` décroissant ; à égalité, par id,
/// pour un ordre stable.
PersonIdeas personIdeas(
  Iterable<Idea> ideas,
  String personId, {
  Set<String> hidden = const {},
}) {
  final open = <Idea>[];
  final given = <Idea>[];
  for (final idea in ideas) {
    if (idea.personId != personId || hidden.contains(idea.id)) continue;
    (idea.isGiven ? given : open).add(idea);
  }
  open.sort((a, b) {
    final byDate = a.createdAt.compareTo(b.createdAt);
    return byDate != 0 ? byDate : a.id.compareTo(b.id);
  });
  given.sort((a, b) {
    final byDate = b.givenAt!.compareTo(a.givenAt!);
    return byDate != 0 ? byDate : a.id.compareTo(b.id);
  });
  return PersonIdeas(open: open, given: given);
}

/// Jours avant l'anniversaire où les idées se rappellent (le héros de
/// l'accueil ; plus tard la notification) : de J-7 à J-1.
const giftIdeasLeadDays = 7;

/// Les idées se montrent [daysLeft] jours avant l'anniversaire : de J-7 à
/// J-1, jamais le jour J, qui est aux vœux.
bool showsGiftIdeas(int daysLeft) =>
    daysLeft >= 1 && daysLeft <= giftIdeasLeadDays;
