import 'package:an_ki/features/books/domain/release_date.dart';
import 'package:flutter/foundation.dart';

/// Une série de livres que l'utilisateur suit (One Piece, Blacksad…).
///
/// Modèle de domaine : Dart pur, immuable. Le mapping Firestore vit dans le
/// repository.
class const Series({
  required final String id,
  required final String name,

  /// Clés de rapprochement (voir `seriesKey`) : celle du nom, plus celles de
  /// ses anciens noms après un renommage ou une fusion. Un scan est rangé dans
  /// la série qui porte la clé de son nom.
  required final List<String> keys,

  /// Vrai quand la série est terminée et que l'utilisateur l'a close : plus
  /// rien à acheter hors trous, plus de date à chercher.
  required final bool complete,

  /// Ce qu'on sait du prochain tome ; null tant que personne n'a cherché.
  final NextVolumeInfo? next,

  /// Image de la série cherchée chez AniList (D15) ; null tant que personne
  /// n'a cherché.
  final SeriesArtwork? artwork,

  /// L'édition que la série collectionne, lue dans la notice BnF de son
  /// dernier tome ; null tant que personne ne l'a lue.
  final SeriesEdition? edition,
}) {
  @override
  bool operator ==(Object other) =>
      other is Series &&
      other.id == id &&
      other.name == name &&
      listEquals(other.keys, keys) &&
      other.complete == complete &&
      other.next == next &&
      other.artwork == artwork &&
      other.edition == edition;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    Object.hashAll(keys),
    complete,
    next,
    artwork,
    edition,
  );
}

/// L'édition d'une série, d'après la notice BnF d'un de ses tomes : une
/// édition nommée (« Éd. grimoire » de L'Atelier des Sorciers) porte le même
/// titre et la même numérotation que l'édition courante ; seule cette
/// mention les distingue.
class const SeriesEdition({
  /// Le nom de l'édition, en mots repliés (`grimoire`, `collector`) ; null
  /// pour l'édition courante.
  final String? name,

  /// ISBN du tome dont la notice a été lue : un tome plus haut la fait
  /// relire.
  required final String isbn,

  /// Depuis quand la série est dans cette édition (la première lecture de ce
  /// nom) : ce qu'un catalogue a dit avant ne vaut plus.
  required final DateTime since,

  /// Vrai quand la BnF n'avait pas de notice pour [isbn] et qu'aucune
  /// édition n'était connue : l'édition reste inconnue (rien n'est écarté)
  /// jusqu'au tome suivant, sans relire la BnF à chaque ouverture.
  final bool unknown = false,
}) {
  @override
  bool operator ==(Object other) =>
      other is SeriesEdition &&
      other.name == name &&
      other.isbn == isbn &&
      other.since == since &&
      other.unknown == unknown;

  @override
  int get hashCode => Object.hash(name, isbn, since, unknown);
}

/// Ce qu'AniList a répondu pour l'image d'une série, gardé sur la série pour
/// ne pas redemander à chaque ouverture et pour se lire hors ligne.
class const SeriesArtwork({
  /// Adresse de l'image ; null quand aucun titre ne correspondait.
  final String? url,

  /// Nom de la série au moment de la recherche : un renommage la relance.
  required final String forName,

  /// Quand AniList a été interrogé.
  required final DateTime checkedAt,

  /// Le dernier tome de l'œuvre quand AniList la dit terminée et que son
  /// titre entier désigne la série ; null sinon (en cours, ou pas sûr).
  final int? lastVolume,

  /// Vrai quand cette recherche a lu le statut de l'œuvre ([lastVolume]) ;
  /// faux pour une image cherchée avant : elle est redemandée une fois.
  final bool endChecked = false,
}) {
  @override
  bool operator ==(Object other) =>
      other is SeriesArtwork &&
      other.url == url &&
      other.forName == forName &&
      other.checkedAt == checkedAt &&
      other.lastVolume == lastVolume &&
      other.endChecked == endChecked;

  @override
  int get hashCode =>
      Object.hash(url, forName, checkedAt, lastVolume, endChecked);
}

/// Ce qu'une source dit du prochain tome d'une série, gardé sur la série pour
/// être lu hors ligne et synchronisé.
class const NextVolumeInfo({
  /// Numéro du tome concerné.
  required final int number,

  /// Ce que la source affirme de ce tome.
  required final ReleaseStatus status,

  /// Date de sortie, au jour ou au mois ; null quand la source n'en donne
  /// pas. Jamais estimée d'après le rythme de la série.
  final ReleaseDate? date,

  /// D'où vient l'information.
  required final ReleaseSource source,

  /// Quand la source a été interrogée (ou l'utilisateur a saisi la date).
  required final DateTime checkedAt,

  /// Couverture de ce tome, quand une source en sert une (BnF, Decitre,
  /// Google Books) ; null tant qu'aucune n'en a servi.
  final String? coverUrl,
}) {
  @override
  bool operator ==(Object other) =>
      other is NextVolumeInfo &&
      other.number == number &&
      other.status == status &&
      other.date == date &&
      other.source == source &&
      other.checkedAt == checkedAt &&
      other.coverUrl == coverUrl;

  @override
  int get hashCode =>
      Object.hash(number, status, date, source, checkedAt, coverUrl);
}

/// Ce qu'une source affirme d'un tome : le nom est stocké tel quel.
enum ReleaseStatus {
  /// Le tome est paru (la BnF en a une notice, ou sa date est passée).
  released,

  /// Le tome est annoncé pour plus tard ; la date accompagne.
  announced,

  /// La source n'en sait rien.
  unknown,
}

/// Qui a fourni l'information sur le prochain tome ; le nom est stocké tel
/// quel.
enum ReleaseSource { bnf, googleBooks, user }
