import 'package:an_ki/features/ideas/domain/idea_draft.dart';

/// Idée de cadeau pour une personne (B4) : un texte libre et, au besoin, un
/// lien ; offerte, elle garde le moment où elle l'a été.
///
/// Modèle de domaine : Dart pur, immuable. La conversion Firestore vit dans
/// `data/idea_repository.dart`.
class const Idea({
  required final String id,

  /// La personne à qui l'offrir (id de son anniversaire).
  required final String personId,

  /// Le texte, sans le lien ; vide pour un lien seul, montré par son domaine.
  required final String title,

  /// Lien http(s), null sans lien.
  final String? url,

  /// Moment où elle a été notée : l'ordre de la liste.
  required final DateTime createdAt,

  /// Moment où elle a été offerte ; null tant que c'est encore une idée.
  final DateTime? givenAt,
}) {
  /// Vrai une fois offerte.
  bool get isGiven => givenAt != null;

  /// Domaine du lien, sans `www.` (« fnac.com ») ; null sans lien.
  String? get domain => switch (url) {
    final link? => linkDomain(link),
    null => null,
  };

  /// Ce qui se lit dans la liste : le texte, ou le domaine d'un lien seul.
  String get label => title.isNotEmpty ? title : (domain ?? '');

  /// Le texte à modifier, lien compris : ce que [parseIdeaText] relit en la
  /// même idée. Le lien vient après le titre, sauf quand le titre contient
  /// lui-même un lien : le premier serait relu comme celui de l'idée.
  String get text {
    final link = url;
    if (link == null) return title;
    if (title.isEmpty) return link;
    final after = '$title $link';
    return parseIdeaText(after) == IdeaDraft(title: title, url: link)
        ? after
        : '$link $title';
  }

  @override
  bool operator ==(Object other) =>
      other is Idea &&
      other.id == id &&
      other.personId == personId &&
      other.title == title &&
      other.url == url &&
      other.createdAt == createdAt &&
      other.givenAt == givenAt;

  @override
  int get hashCode => Object.hash(id, personId, title, url, createdAt, givenAt);

  @override
  String toString() => 'Idea($id, $personId, "$title", $url, given: $givenAt)';
}
