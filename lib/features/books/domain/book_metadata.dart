import 'package:an_ki/features/books/domain/series_key.dart';
import 'package:flutter/foundation.dart';

/// Ce qu'un catalogue (BnF, Google Books) sait d'un livre à partir de son
/// ISBN.
///
/// Ni description ni résumé : trop lourds, et les CGU de Google interdisent
/// d'en garder une copie.
class const BookMetadata({
  required final String title,
  final String? subtitle,
  required final List<String> authors,
  final String? publisher,

  /// Date de parution telle que la source la donne (`2013`, `2013-06-28`).
  final String? publishedDate,
  final String? imageUrl,

  /// Titre de la série quand la source le structure (BnF 225, 461, 200 `$h`), sans le
  /// numéro.
  final String? seriesTitle,

  /// Numéro du tome dans la série, quand la source le structure et qu'il est
  /// entier.
  final int? seriesNumber,

  /// Vrai quand la collection de l'éditeur (BnF 225) numérote ce tome dans
  /// cette série : un tome courant. Un art-book ou un coffret que la BnF
  /// rattache aussi à la série (461) ne l'est pas.
  final bool numberedInCollection = false,

  /// ISBN-13 normalisé que la source donne pour ce livre : ce qu'on garde
  /// d'un tome trouvé par son titre (`searchVolume`), pas par son ISBN.
  final String? isbn,

  /// Adresse où la BnF sert peut-être la couverture de ce livre, à vérifier :
  /// sans couverture, elle y répond une erreur.
  final String? catalogCoverUrl,

  /// Ce que la notice de la BnF dit du genre du livre : vrai pour une bande
  /// dessinée, faux quand elle le classe ailleurs (le roman « Moments »,
  /// numéroté « Tokyo ghoul ; 1 » dans la collection des romans ; un
  /// art-book) ; null quand elle n'en dit pas assez (Google, notices
  /// d'éditeur).
  final bool? comics,

  /// L'édition nommée du livre (BnF 205 : « Éd. grimoire » → `grimoire`,
  /// voir `editionNameOf`) ; null pour l'édition courante, ou quand la
  /// source ne le dit pas (Google).
  final String? edition,
}) {
  @override
  bool operator ==(Object other) =>
      other is BookMetadata &&
      other.title == title &&
      other.subtitle == subtitle &&
      listEquals(other.authors, authors) &&
      other.publisher == publisher &&
      other.publishedDate == publishedDate &&
      other.imageUrl == imageUrl &&
      other.seriesTitle == seriesTitle &&
      other.seriesNumber == seriesNumber &&
      other.numberedInCollection == numberedInCollection &&
      other.isbn == isbn &&
      other.catalogCoverUrl == catalogCoverUrl &&
      other.comics == comics &&
      other.edition == edition;

  @override
  int get hashCode => Object.hash(
    title,
    subtitle,
    Object.hashAll(authors),
    publisher,
    publishedDate,
    imageUrl,
    seriesTitle,
    seriesNumber,
    numberedInCollection,
    isbn,
    catalogCoverUrl,
    comics,
    edition,
  );
}

/// Fusionne ce que la BnF et Google Books savent d'un même ISBN ; null quand
/// aucune des deux ne le connaît.
///
/// - Série, numéro, titre, sous-titre, éditeur et auteurs : la BnF d'abord
///   (notices catalographiques), Google pour ce qui lui manque. La série et son
///   numéro vont ensemble, le titre et son sous-titre aussi : jamais un champ
///   de l'une complétant l'autre à contresens. Quand les titres diffèrent et
///   que la BnF n'a pas de série, ce que Google dit du titre (« Les Aventures
///   de Tintin » + « Tome 11 ») se perd : l'appelant peut aussi passer
///   `guessVolume` sur la réponse de Google seule.
/// - Couverture : Google ; celle que la BnF sert peut-être reste à vérifier
///   (`catalogCoverUrl`, `VolumeLookup`).
/// - Genre (`comics`) et édition : ceux de la BnF, seule à les dire.
/// - Date de parution : celle de la BnF, sauf si Google la donne plus précise
///   pour la même année (la BnF n'a souvent que l'année).
BookMetadata? mergeMetadata(BookMetadata? bnf, BookMetadata? google) {
  if (bnf == null) return google;
  if (google == null) return bnf;

  final useBnfSeries = bnf.seriesTitle != null;
  final authors = bnf.authors.isNotEmpty ? bnf.authors : google.authors;
  // Le sous-titre de Google complète le titre de Google, pas celui de la BnF :
  // « Le secret de la Licorne » + « Tome 11 : … » (Google, titre « Les
  // Aventures de Tintin ») ferait de ce titre une série. Il ne passe que si les
  // deux titres disent la même chose.
  final sameTitle =
      bnf.title.isEmpty || seriesKey(bnf.title) == seriesKey(google.title);
  return BookMetadata(
    title: bnf.title.isNotEmpty ? bnf.title : google.title,
    subtitle: bnf.subtitle ?? (sameTitle ? google.subtitle : null),
    authors: authors,
    publisher: bnf.publisher ?? google.publisher,
    publishedDate: _morePrecise(bnf.publishedDate, google.publishedDate),
    imageUrl: google.imageUrl ?? bnf.imageUrl,
    seriesTitle: useBnfSeries ? bnf.seriesTitle : google.seriesTitle,
    seriesNumber: useBnfSeries ? bnf.seriesNumber : google.seriesNumber,
    numberedInCollection: useBnfSeries && bnf.numberedInCollection,
    isbn: bnf.isbn ?? google.isbn,
    catalogCoverUrl: bnf.catalogCoverUrl ?? google.catalogCoverUrl,
    comics: bnf.comics ?? google.comics,
    edition: bnf.edition,
  );
}

/// [bnf], sauf si [google] la précise pour la même année (`2013` → `2013-06`).
String? _morePrecise(String? bnf, String? google) {
  if (bnf == null) return google;
  if (google != null && google.length > bnf.length && google.startsWith(bnf)) {
    return google;
  }
  return bnf;
}
