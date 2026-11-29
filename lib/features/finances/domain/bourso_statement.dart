import 'dart:convert';

import 'package:an_ki/core/text/text_folding.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:flutter/foundation.dart';

/// Une ligne d'un relevé, telle que le fichier la donne. Seul ce qui sert
/// est lu : ni numéro ni libellé de compte, ni solde.
class const StatementLine({
  required final DateTime day,
  required final int amountCents,
  required final String rawLabel,
  final String? suggestedLabel,
  final String? category,
  final String? parentCategory,
}) {
  @override
  bool operator ==(Object other) =>
      other is StatementLine &&
      other.day == day &&
      other.amountCents == amountCents &&
      other.rawLabel == rawLabel &&
      other.suggestedLabel == suggestedLabel &&
      other.category == category &&
      other.parentCategory == parentCategory;

  @override
  int get hashCode => Object.hash(
    day,
    amountCents,
    rawLabel,
    suggestedLabel,
    category,
    parentCategory,
  );
}

/// Un relevé lu : ses lignes dans l'ordre du fichier, et le nombre de lignes
/// sautées parce que leur date ou leur montant ne se lisait pas.
class const Statement({
  required final List<StatementLine> lines,
  required final int skippedLines,
}) {
  @override
  bool operator ==(Object other) =>
      other is Statement &&
      listEquals(other.lines, lines) &&
      other.skippedLines == skippedLines;

  @override
  int get hashCode => Object.hash(Object.hashAll(lines), skippedLines);
}

/// Texte d'un fichier de relevé : UTF-8, avec ou sans BOM ; sinon Latin-1,
/// l'encodage des exports pensés pour Excel.
String decodeStatement(Uint8List bytes) {
  final hasBom =
      bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF;
  final body = hasBom ? Uint8List.sublistView(bytes, 3) : bytes;
  try {
    return utf8.decode(body);
  } on FormatException {
    return latin1.decode(body);
  }
}

/// Relevé de compte BoursoBank lu depuis [text], l'export CSV de ses
/// opérations. Deux présentations sont reconnues : les en-têtes anglais
/// (`dateOp;dateVal;label;category;categoryParent;supplierFound;amount;…`)
/// et les en-têtes français de 2026 (`Date Opération`, `Libellé`,
/// `Libellé Suggéré`, `Catégorie`, `Catégorie Parente`…), où le montant est
/// la première des deux colonnes « Solde » quand aucune ne s'appelle
/// « Montant ». Les colonnes se trouvent par leur nom, dans n'importe quel
/// ordre.
///
/// Lève [FinanceFailure.unknownFormat] quand l'en-tête n'a pas de date, de
/// libellé ou de montant, [FinanceFailure.emptyStatement] quand aucune ligne
/// ne se lit.
Statement parseBoursoStatement(String text) {
  var body = text;
  String? delimiter;
  // Indication « sep=; » d'Excel en première ligne.
  final firstBreak = text.indexOf('\n');
  final firstLine = (firstBreak < 0 ? text : text.substring(0, firstBreak))
      .trim();
  if (RegExp(r'^sep=[;,\t]$', caseSensitive: false).hasMatch(firstLine)) {
    delimiter = firstLine[4];
    body = firstBreak < 0 ? '' : text.substring(firstBreak + 1);
  }
  final rows = _rows(
    body,
    delimiter ?? _delimiterOf(body),
  ).where((row) => row.any((cell) => cell.trim().isNotEmpty)).toList();
  if (rows.isEmpty) throw FinanceFailure.unknownFormat;

  final columns = _Columns.of(rows.first);
  if (columns == null) throw FinanceFailure.unknownFormat;

  final lines = <StatementLine>[];
  var skipped = 0;
  for (final row in rows.skip(1)) {
    final day = parseStatementDay(columns.cell(row, columns.date));
    final amount = parseAmountCents(columns.cell(row, columns.amount));
    if (day == null || amount == null) {
      skipped++;
      continue;
    }
    lines.add(
      StatementLine(
        day: day,
        amountCents: amount,
        rawLabel: columns.cell(row, columns.label).trim(),
        suggestedLabel: _nonEmpty(columns.cell(row, columns.suggestedLabel)),
        category: _nonEmpty(columns.cell(row, columns.category)),
        parentCategory: _nonEmpty(columns.cell(row, columns.parentCategory)),
      ),
    );
  }
  if (lines.isEmpty) throw FinanceFailure.emptyStatement;
  return Statement(lines: lines, skippedLines: skipped);
}

/// Jour écrit `2026-11-28` (heure éventuelle ignorée), `28/11/2026` ou
/// `28/11/26` ; null pour une date qui n'existe pas ou un autre format.
@visibleForTesting
DateTime? parseStatementDay(String text) {
  final value = text.trim();
  final int year;
  final int month;
  final int day;
  if (RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:[T ].*)?$').firstMatch(value)
      case final match?) {
    year = int.parse(match.group(1)!);
    month = int.parse(match.group(2)!);
    day = int.parse(match.group(3)!);
  } else if (RegExp(r'^(\d{2})/(\d{2})/(\d{2}|\d{4})$').firstMatch(value)
      case final match?) {
    day = int.parse(match.group(1)!);
    month = int.parse(match.group(2)!);
    final written = match.group(3)!;
    year = written.length == 2 ? 2000 + int.parse(written) : int.parse(written);
  } else {
    return null;
  }
  final date = DateTime(year, month, day);
  return date.year == year && date.month == month && date.day == day
      ? date
      : null;
}

/// Montant en centimes : `-12,50`, `-1 234,56` (signe moins typographique
/// et espaces insécables compris), `1234.5`, `+80 €` ; un séparateur suivi
/// de trois chiffres groupe les milliers. Null pour tout autre texte.
@visibleForTesting
int? parseAmountCents(String text) {
  var value = text
      .replaceAll(RegExp('[\\s\u00A0\u202F]'), '')
      .replaceAll('€', '')
      .replaceAll(RegExp('eur', caseSensitive: false), '')
      .replaceAll('\u2212', '-');
  var sign = 1;
  if (value.startsWith('-')) {
    sign = -1;
    value = value.substring(1);
  } else if (value.startsWith('+')) {
    value = value.substring(1);
  }
  if (!RegExp(r'^[0-9.,]+$').hasMatch(value) ||
      !RegExp(r'[0-9]').hasMatch(value)) {
    return null;
  }
  final separator = value.lastIndexOf(RegExp('[.,]'));
  var whole = value;
  var fraction = '';
  if (separator >= 0 && value.length - separator - 1 <= 2) {
    whole = value.substring(0, separator);
    fraction = value.substring(separator + 1);
  }
  // Les séparateurs restants groupent les milliers : trois chiffres chacun.
  final groups = whole.split(RegExp('[.,]'));
  if (groups.length > 1 &&
      (groups.first.isEmpty || groups.skip(1).any((g) => g.length != 3))) {
    return null;
  }
  whole = groups.join();
  if (whole.isEmpty) whole = '0';
  if (!RegExp(r'^\d+$').hasMatch(whole) ||
      !RegExp(r'^\d*$').hasMatch(fraction)) {
    return null;
  }
  final cents = int.parse(whole) * 100 + int.parse(fraction.padRight(2, '0'));
  return sign * cents;
}

/// Colonnes utiles d'un relevé, par position ; -1 quand elle manque.
class const _Columns({
  required final int date,
  required final int label,
  required final int amount,
  required final int suggestedLabel,
  required final int category,
  required final int parentCategory,
}) {
  static const _dates = {'dateop', 'dateoperation', 'datedoperation'};
  static const _labels = {'label', 'libelle', 'libelleoperation'};
  static const _suggested = {'supplierfound', 'libellesuggere'};
  static const _categories = {'category', 'categorie'};
  static const _parents = {'categoryparent', 'categorieparente'};
  static const _amounts = {'amount', 'montant'};

  /// Colonnes de l'en-tête [header] ; null sans date, libellé ou montant.
  static _Columns? of(List<String> header) {
    final names = [for (final cell in header) _normalize(cell)];
    int find(Set<String> candidates) => names.indexWhere(candidates.contains);
    var amount = find(_amounts);
    if (amount < 0) {
      // Export de 2026 : « Solde » deux fois, le montant d'abord, puis le
      // solde du compte.
      final balances = [
        for (final (index, name) in names.indexed)
          if (name == 'solde') index,
      ];
      if (balances.length >= 2) amount = balances.first;
    }
    final columns = _Columns(
      date: find(_dates),
      label: find(_labels),
      amount: amount,
      suggestedLabel: find(_suggested),
      category: find(_categories),
      parentCategory: find(_parents),
    );
    return columns.date < 0 || columns.label < 0 || columns.amount < 0
        ? null
        : columns;
  }

  /// Contenu de la colonne [index] de [row] ; vide quand elle manque.
  String cell(List<String> row, int index) =>
      index >= 0 && index < row.length ? row[index] : '';

  /// Nom de colonne réduit à ses lettres et chiffres, sans accents ni
  /// majuscules : « Date Opération » → `dateoperation`.
  static String _normalize(String name) =>
      foldForMatching(name).replaceAll(RegExp('[^a-z0-9]'), '');
}

String? _nonEmpty(String text) {
  final value = text.trim();
  return value.isEmpty ? null : value;
}

/// Séparateur de la première ligne : le plus fréquent hors guillemets parmi
/// le point-virgule, la tabulation et la virgule (point-virgule à égalité).
String _delimiterOf(String text) {
  final counts = {';': 0, '\t': 0, ',': 0};
  var quoted = false;
  for (var index = 0; index < text.length; index++) {
    final char = text[index];
    if (char == '"') quoted = !quoted;
    if (!quoted && (char == '\n' || char == '\r')) break;
    if (!quoted && counts.containsKey(char)) counts[char] = counts[char]! + 1;
  }
  var best = ';';
  for (final MapEntry(key: delimiter, value: count) in counts.entries) {
    if (count > counts[best]!) best = delimiter;
  }
  return best;
}

/// Lignes et cellules d'un texte CSV (RFC 4180) : guillemets doublés,
/// séparateurs et retours à la ligne permis entre guillemets.
List<List<String>> _rows(String text, String delimiter) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  var index = 0;
  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  void endRow() {
    endCell();
    rows.add(row);
    row = <String>[];
  }

  while (index < text.length) {
    final char = text[index];
    if (quoted) {
      if (char == '"') {
        if (index + 1 < text.length && text[index + 1] == '"') {
          cell.write('"');
          index++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(char);
      }
    } else if (char == '"') {
      quoted = true;
    } else if (char == delimiter) {
      endCell();
    } else if (char == '\r' || char == '\n') {
      endRow();
      if (char == '\r' && index + 1 < text.length && text[index + 1] == '\n') {
        index++;
      }
    } else {
      cell.write(char);
    }
    index++;
  }
  if (cell.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}
