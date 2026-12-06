import 'package:an_ki/features/finances/domain/bourso_statement.dart';

/// Libellé affiché d'une ligne de relevé : celui que suggère la banque (le
/// nom du commerçant), sinon le sien ; nettoyé l'un comme l'autre
/// ([cleanBankLabel]). Vide quand il ne reste rien de l'un ni de l'autre.
String displayLabel(StatementLine line) {
  final suggested = cleanBankLabel(line.suggestedLabel ?? '');
  return suggested.isNotEmpty ? suggested : cleanBankLabel(line.rawLabel);
}

/// [raw] sans ce qui n'a rien à faire dans AnKi : la date d'une carte en
/// tête (« CARTE 12/11/26 »), un numéro de carte, entier ou masqué
/// (« CB*1234 », « X1234 », « 497412XXXXXX1234 », « 4974 1234 5678 9012 »),
/// un IBAN, un numéro ou une référence de six chiffres ou plus, d'un bloc
/// (« 0012345678 », « RUM1A2B3C4D5E6 ») ou en groupes (« 06 12 34 56 78 »,
/// « 123/456/789 »). Vide s'il ne reste rien : jamais le texte d'origine,
/// qui garderait ces numéros.
///
/// Les blancs sont réduits d'abord : deux espaces, une tabulation ou une
/// espace insécable entre deux groupes ne les protègent pas. Le prix de
/// cette prudence : des nombres voisins qui font six chiffres ensemble
/// partent aussi (« 2026 2027 », « LOT 12 14 16 ») ; seules les dates
/// restent. Un numéro de carte en clair collé au mot suivant y laisse ses
/// quatre derniers chiffres (« 0000BOUTIQUE ») : aucune banque n'en
/// imprime.
String cleanBankLabel(String raw) => raw
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim()
    .replaceFirst(_cardDate, '')
    .replaceAll(_cardEnd, '')
    // L'IBAN avant les numéros de carte, dont ses groupes ont la forme.
    .replaceAllMapped(_iban, _withDigits(8))
    .replaceAll(_cardNumber, '')
    .replaceAll(_maskedCard, '')
    .replaceAllMapped(_groupedDigits, _unlessDate)
    .replaceAllMapped(_word, _withDigits(6))
    .split(' ')
    .where((word) => word.isNotEmpty)
    .join(' ');

/// Date d'un paiement par carte, en tête : « CARTE 12/11/26 ».
final _cardDate = RegExp(
  r'^CARTE \d{2}/\d{2}(?:/\d{2,4})?(?: |$)',
  caseSensitive: false,
);

/// Fin d'un numéro de carte : « CB*1234 », « CB ****1234 ».
final _cardEnd = RegExp(r'\bCB ?\*+ ?\d{4}\b', caseSensitive: false);

/// IBAN d'un bloc ou par groupes de quatre, effacé avec huit chiffres au
/// moins : « AB12 CAFE BIOS PARC » reste.
final _iban = RegExp(
  r'\b[A-Z]{2}\d{2}'
  r'(?:[A-Z0-9]{11,30}|(?: [A-Z0-9]{4}){2,7}(?: [A-Z0-9]{1,4})?)\b',
  caseSensitive: false,
);

/// Numéro de carte par groupes de quatre, en clair ou masqué :
/// « 4974 1234 5678 9012 », « 4974-12XX-XXXX-9012 ».
final _cardNumber = RegExp(
  r'(?<![A-Z0-9*])[0-9X*]{4}(?:[ ./_-][0-9X*]{4}){2,4}(?![A-Z0-9*])',
  caseSensitive: false,
);

/// Numéro masqué d'un bloc, terminé par ses quatre derniers chiffres :
/// « X1234 », « ****1234 », « 497412XXXXXX1234 ».
final _maskedCard = RegExp(
  r'(?<![A-Z0-9])[0-9X*]*[X*][0-9X*]*\d{4}(?![A-Z0-9])',
  caseSensitive: false,
);

/// Nombres voisins, séparés par une espace, un point, une barre ou un
/// tiret : un téléphone (« 06 12 34 56 78 »), une référence
/// (« 123/456/789 », « 12345-67890 »). Effacés à partir de six chiffres,
/// sauf une date ([_unlessDate]).
final _groupedDigits = RegExp(
  r'(?<![A-Z0-9])\d+(?:[ ./-]\d+)+(?![A-Z0-9])',
  caseSensitive: false,
);

/// Une date : « 28/11 », « 28/11/26 », « 28.11.2026 », « 2026-11-28 ».
final _date = RegExp(
  r'^(?:(?:0?[1-9]|[12]\d|3[01])[./-](?:0?[1-9]|1[0-2])(?:[./-](?:\d{2}|\d{4}))?'
  r'|\d{4}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12]\d|3[01]))$',
);

/// Remplacement de [_groupedDigits] : une date reste, comme des nombres de
/// moins de six chiffres en tout.
String _unlessDate(Match match) =>
    _date.hasMatch(match[0]!) ? match[0]! : _withDigits(6)(match);

/// Un mot de lettres et de chiffres, effacé à partir de six chiffres : un
/// numéro de compte, une référence de mandat (« RUM1A2B3C4D5E6 »).
final _word = RegExp('[A-Z0-9]+', caseSensitive: false);

final _digit = RegExp(r'\d');

/// Remplacement qui efface une correspondance d'au moins [count] chiffres,
/// et garde les autres telles quelles.
String Function(Match) _withDigits(int count) => (match) {
  final text = match[0]!;
  return _digit.allMatches(text).length >= count ? '' : text;
};
