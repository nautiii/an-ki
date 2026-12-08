import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/series_key.dart';
import 'package:an_ki/features/books/domain/shelf.dart';

/// Séries dont l'édition est lue au plus à chaque ouverture de l'étagère.
const editionChecksPerOpening = 20;

/// Le nom de l'édition que dit la mention [statement] d'une notice (BnF 205,
/// ou 225 `$i`/`$e`), en mots repliés : « Éd. grimoire » → `grimoire`,
/// « Edition Hokage » → `hokage`, « Éd. collector grand format » →
/// `collector grand format`. Null pour une mention qui ne nomme pas
/// d'édition à part : « Nouvelle édition française » (les tomes courants de
/// One Piece), « 2e éd. revue et corrigée ».
String? editionNameOf(String statement) {
  final words = [
    for (final word in seriesKey(statement).split(' '))
      if (word.isNotEmpty &&
          !_digit.hasMatch(word) &&
          !_genericWords.contains(word))
        word,
  ];
  return words.isEmpty ? null : words.join(' ');
}

/// Vrai quand [text] (un `$i` ou `$e` de la collection, BnF 225) parle
/// d'une édition : « Édition grimoire ». Ces sous-champs portent d'ordinaire
/// un titre de partie ou un complément sans rapport.
bool isEditionStatement(String text) =>
    seriesKey(text).split(' ').any(_editionWords.contains);

/// Les mots d'une mention d'édition qui ne la nomment pas.
const _genericWords = {
  ..._editionWords,
  'nouvelle',
  'nouv',
  'nouveau',
  'francaise',
  'francais',
  'fr',
  'revue',
  'revisee',
  'corrigee',
  'augmentee',
  'reimpression',
  'reimp',
  'reed',
  'reedition',
  'originale',
  'version',
  'presentation',
  'traduction',
  'integrale',
  'texte',
  'premiere',
  'deuxieme',
  'troisieme',
  'seconde',
  'de',
  'la',
  'le',
  'l',
  'en',
  'et',
  'du',
  'des',
};

/// Les mots qui disent « édition ».
const _editionWords = {'ed', 'edition', 'editions'};

final _digit = RegExp(r'\d');

/// L'ISBN du tome de [entry] dont lire l'édition : le plus haut numéro qui
/// en a un (de deux éditions, la dernière ajoutée) ; null sans tome à ISBN.
String? editionSourceOf(ShelfEntry entry) {
  for (final volume in entry.volumes.reversed) {
    if (volume.isbn case final isbn? when isbn.isNotEmpty) return isbn;
  }
  return null;
}

/// Vrai quand l'édition de [entry] est à lire : jamais lue, ou lue sur un
/// autre tome que [editionSourceOf] (un tome plus haut, peut-être d'une
/// autre édition).
bool needsEditionCheck(ShelfEntry entry) {
  final isbn = editionSourceOf(entry);
  return isbn != null && entry.series.edition?.isbn != isbn;
}

/// Les séries de [entries] dont l'édition est à lire, [limit] au plus, dans
/// l'ordre reçu.
List<ShelfEntry> editionsToCheck(
  Iterable<ShelfEntry> entries, {
  int limit = editionChecksPerOpening,
}) => [
  for (final entry in entries)
    if (needsEditionCheck(entry)) entry,
].take(limit).toList();

/// L'édition de [series] d'après [record], la notice BnF du tome [isbn], lue
/// à [now]. Sans notice, l'édition d'avant reste ; sans édition d'avant,
/// elle est inconnue (`unknown` : rien n'est écarté), jamais « la courante »
/// : le dépôt légal tarde souvent, et un tome Grimoire tout juste paru
/// figerait la série dans l'édition courante. Le même nom qu'avant garde sa
/// date (`since`).
SeriesEdition editionRead(
  Series series,
  String isbn,
  BookMetadata? record,
  DateTime now,
) {
  final previous = series.edition;
  if (record == null) {
    return previous == null
        ? SeriesEdition(isbn: isbn, since: now, unknown: true)
        : SeriesEdition(
            name: previous.name,
            isbn: isbn,
            since: previous.since,
            unknown: previous.unknown,
          );
  }
  final name = record.edition;
  return SeriesEdition(
    name: name,
    isbn: isbn,
    since: previous != null && !previous.unknown && previous.name == name
        ? previous.since
        : now,
  );
}

/// Vrai quand [record] est de l'édition [edition] : la même édition nommée,
/// ou aucune pour l'édition courante. Toujours vrai tant que l'édition n'a
/// pas été lue (null) ou qu'elle est inconnue (`unknown`). Une notice Google, qui ne dit pas l'édition, n'est
/// donc jamais d'une édition nommée.
bool sameEdition(SeriesEdition? edition, BookMetadata record) =>
    edition == null || edition.unknown || record.edition == edition.name;

/// Vrai quand [info] a été dite par un catalogue avant que [series] ne
/// passe à son édition nommée : elle parlait peut-être d'une autre édition
/// (L'Atelier des Sorciers Grimoire 7 « paru » : le tome 7 courant, de 2020).
bool predatesEdition(Series series, NextVolumeInfo info) {
  final edition = series.edition;
  return edition?.name != null &&
      info.source != ReleaseSource.user &&
      info.checkedAt.isBefore(edition!.since);
}

/// Ce qu'on cherche dans les catalogues pour [series] : ses noms
/// ([catalogNamesOf]) ; pour une édition nommée, chacun sans le mot
/// « édition » (la BnF l'abrège en « Éd. », et `bib.title all` veut tous
/// les mots) et suivi du nom de l'édition quand il n'y est pas
/// (« l atelier des sorciers grimoire » ne ramène que cette édition).
List<String> catalogQueriesOf(Series series) {
  final edition = series.edition?.name;
  if (edition == null) return catalogNamesOf(series);
  return [for (final name in catalogNamesOf(series)) ?_queryOf(name, edition)];
}

/// [name] replié sans les mots « édition », suivi de [edition] quand il n'y
/// est pas ; null quand il ne reste rien.
String? _queryOf(String name, String edition) {
  final words = [
    for (final word in seriesKey(name).split(' '))
      if (word.isNotEmpty && !_editionWords.contains(word)) word,
  ];
  if (words.isEmpty) return null;
  final query = words.join(' ');
  return ' $query '.contains(' $edition ') ? query : '$query $edition';
}
