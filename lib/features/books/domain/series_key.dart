import 'package:an_ki/core/text/text_folding.dart';
import 'package:an_ki/features/books/domain/series.dart';

/// Clé de rapprochement d'un nom de série : un scan rejoint la série dont une
/// clé égale la sienne (voir `Series.keys`).
///
/// Le nom est replié par [foldForMatching] (casse, accents, tirets), puis la
/// ponctuation devient une espace : « L'Attaque des Titans » et « l attaque des
/// titans » se rapprochent, « One Piece » et « One-Piece » aussi. Les mots
/// restent : « Dragon Ball Perfect Edition » est une autre série que
/// « Dragon Ball ».
String seriesKey(String name) =>
    foldForMatching(name.replaceAll(_punctuation, ' ').replaceAll(_marks, ''));

/// Tout sauf lettres, chiffres et accents combinants (l'espace est replié
/// ensuite).
final _punctuation = RegExp(r'[^\p{L}\p{N}\p{M}\s]', unicode: true);

/// Accents combinants d'un texte décomposé (NFD) : « e » + U+0301 vaut « é ».
final _marks = RegExp(r'\p{M}', unicode: true);

/// Anciens noms cherchés au plus quand le nom de la série ne trouve rien.
const formerNamesPerSearch = 2;

/// Les anciens noms de [series] sous lesquels la chercher dans les
/// catalogues quand son nom ne trouve rien : ses clés (`Series.keys`) autres
/// que celle de son nom, la plus récente d'abord (un renommage ou une fusion
/// ajoute la sienne à la fin), [limit] au plus. Un renommage reste ainsi
/// cosmétique : « Atelier des Sorcières : Edition Grimoire » se cherche
/// encore comme « l atelier des sorciers », le titre des notices.
List<String> formerNamesOf(Series series, {int limit = formerNamesPerSearch}) {
  final current = seriesKey(series.name);
  final seen = {current};
  return [
    for (final key in series.keys.reversed)
      if (key.trim().isNotEmpty && seen.add(key)) key,
  ].take(limit).toList();
}

/// Les noms sous lesquels chercher [series] dans les catalogues, dans
/// l'ordre : son nom, puis ses anciens noms ([formerNamesOf]).
List<String> catalogNamesOf(Series series) => [
  series.name,
  ...formerNamesOf(series),
];
