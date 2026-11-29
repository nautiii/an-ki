import 'package:an_ki/features/finances/domain/bourso_statement.dart';

/// Libellé affiché d'une ligne de relevé : celui que suggère la banque (le
/// nom du commerçant), sinon le sien ; nettoyé l'un comme l'autre
/// ([cleanBankLabel]).
String displayLabel(StatementLine line) {
  final suggested = cleanBankLabel(line.suggestedLabel ?? '');
  return suggested.isNotEmpty ? suggested : cleanBankLabel(line.rawLabel);
}

/// [raw] sans ce qui n'a rien à faire dans AnKi : la date d'une carte en
/// tête (« CARTE 12/11/26 »), ses quatre derniers chiffres (« CB*1234 »,
/// « X1234 »), un IBAN, une suite de six chiffres ou plus (références,
/// numéros). Le texte d'origine s'il ne reste rien.
String cleanBankLabel(String raw) {
  final cleaned = raw
      .replaceFirst(
        RegExp(r'^CARTE\s+\d{2}/\d{2}(/\d{2,4})?\s+', caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'\bCB\s?\*\s?\d{4}\b', caseSensitive: false), '')
      .replaceAll(RegExp(r'\bX+\d{4}\b', caseSensitive: false), '')
      // IBAN, d'un bloc ou par groupes de quatre.
      .replaceAll(RegExp(r'\b[A-Z]{2}\d{2}[A-Z0-9]{11,30}\b'), '')
      .replaceAll(
        RegExp(r'\b[A-Z]{2}\d{2}(?: [A-Z0-9]{4}){2,7}(?: [A-Z0-9]{1,4})?\b'),
        '',
      )
      .replaceAll(RegExp(r'\d{6,}'), '')
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .join(' ');
  return cleaned.isEmpty ? raw.trim() : cleaned;
}
