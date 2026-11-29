import 'dart:convert';
import 'dart:typed_data';

import 'package:an_ki/features/finances/domain/bourso_statement.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/finance_fakes.dart';

void main() {
  group('decodeStatement', () {
    test('reads UTF-8, with or without a byte order mark', () {
      const text = 'Libellé;Catégorie';
      expect(decodeStatement(Uint8List.fromList(utf8.encode(text))), text);
      expect(
        decodeStatement(
          Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(text)]),
        ),
        text,
      );
    });

    test('falls back to Latin-1 for an export made for Excel', () {
      expect(
        decodeStatement(Uint8List.fromList(latin1.encode('Libellé'))),
        'Libellé',
      );
    });
  });

  group('parseBoursoStatement', () {
    test('reads the English headers, skipping account details', () {
      final statement = parseBoursoStatement(fictitiousEnglishStatement);

      expect(statement.skippedLines, 0);
      expect(statement.lines, [
        StatementLine(
          day: DateTime(2026, 11, 27),
          amountCents: -1250,
          rawLabel: 'CARTE 26/11/26 PRIMEUR DU COIN CB*0000',
          suggestedLabel: 'Primeur du coin',
          category: 'Fruits et légumes',
          parentCategory: 'Alimentation',
        ),
        StatementLine(
          day: DateTime(2026, 11, 25),
          amountCents: 210000,
          rawLabel: 'VIR SALAIRE EXEMPLE SA',
          category: 'Salaires',
          parentCategory: 'Revenus',
        ),
      ]);
    });

    test('reads the French headers of 2026: the first « Solde » is the '
        'amount', () {
      expect(parseBoursoStatement(fictitiousFrenchStatement).lines, [
        StatementLine(
          day: DateTime(2026, 11, 28),
          amountCents: -420,
          rawLabel: 'CARTE 27/11/26 BOULANGERIE LUNE CB*0000',
          suggestedLabel: 'Boulangerie Lune',
          category: 'Boulangerie',
          parentCategory: 'Alimentation',
        ),
      ]);
    });

    test('prefers a « Montant » column, whatever the column order', () {
      const export =
          'Montant;Libellé;Date opération;Solde\r\n'
          '-8,00;CINEMA ETOILE;03/11/2026;100,00\r\n';
      final line = parseBoursoStatement(export).lines.single;

      expect(line.amountCents, -800);
      expect(line.rawLabel, 'CINEMA ETOILE');
      expect(line.day, DateTime(2026, 11, 3));
      expect(line.category, isNull);
    });

    test('keeps quoted separators, quotes and line breaks in a cell', () {
      const export =
          'dateOp;label;amount\n'
          '2026-11-02;"CAFE ""LE PETIT""; COMPTOIR\nPARIS";-3,10\n';

      expect(
        parseBoursoStatement(export).lines.single.rawLabel,
        'CAFE "LE PETIT"; COMPTOIR\nPARIS',
      );
    });

    test('follows the « sep= » hint and a comma or tab delimiter', () {
      expect(
        parseBoursoStatement(
          'sep=,\ndateOp,label,amount\n2026-11-02,KIOSQUE,"-1,50"\n',
        ).lines.single.amountCents,
        -150,
      );
      expect(
        parseBoursoStatement(
          'dateOp\tlabel\tamount\n2026-11-02\tKIOSQUE\t-2.40\n',
        ).lines.single.amountCents,
        -240,
      );
    });

    test('skips blank lines and counts unreadable ones', () {
      const export =
          'dateOp;label;amount\n'
          '\n'
          '2026-11-31;DATE IMPOSSIBLE;-1,00\n'
          'demain;DATE ILLISIBLE;-1,00\n'
          '2026-11-02;MONTANT ILLISIBLE;beaucoup\n'
          '2026-11-02;KIOSQUE;-1,00\n';
      final statement = parseBoursoStatement(export);

      expect(statement.lines, hasLength(1));
      expect(statement.skippedLines, 3);
    });

    test('refuses a file without date, label or amount columns', () {
      expect(
        () => parseBoursoStatement('Nom;Prénom\nLune;Léa\n'),
        throwsA(FinanceFailure.unknownFormat),
      );
      expect(
        () => parseBoursoStatement('Date Opération;Libellé;Solde\n'),
        throwsA(FinanceFailure.unknownFormat),
      );
      expect(
        () => parseBoursoStatement(''),
        throwsA(FinanceFailure.unknownFormat),
      );
    });

    test('refuses a statement without a readable line', () {
      expect(
        () => parseBoursoStatement('dateOp;label;amount\n'),
        throwsA(FinanceFailure.emptyStatement),
      );
      expect(
        () => parseBoursoStatement('dateOp;label;amount\nx;y;z\n'),
        throwsA(FinanceFailure.emptyStatement),
      );
    });
  });

  group('parseStatementDay', () {
    test('reads ISO, French and short French dates', () {
      expect(parseStatementDay('2026-11-28'), DateTime(2026, 11, 28));
      expect(parseStatementDay('2026-11-28T10:00:00'), DateTime(2026, 11, 28));
      expect(parseStatementDay(' 28/11/2026 '), DateTime(2026, 11, 28));
      expect(parseStatementDay('28/11/26'), DateTime(2026, 11, 28));
    });

    test('refuses a day that does not exist or another format', () {
      expect(parseStatementDay('2026-02-30'), isNull);
      expect(parseStatementDay('31/04/2026'), isNull);
      expect(parseStatementDay('11/28'), isNull);
      expect(parseStatementDay(''), isNull);
    });
  });

  group('parseAmountCents', () {
    test('reads signs, decimal commas or points and grouped thousands', () {
      expect(parseAmountCents('-12,50'), -1250);
      expect(parseAmountCents('\u22121\u00A0234,56'), -123456);
      expect(parseAmountCents('1 234.5'), 123450);
      expect(parseAmountCents('+80 €'), 8000);
      expect(parseAmountCents('1.234,56'), 123456);
      expect(parseAmountCents('1,234.56'), 123456);
      expect(parseAmountCents('1.234'), 123400);
      expect(parseAmountCents('0,07'), 7);
      expect(parseAmountCents('12 EUR'), 1200);
    });

    test('refuses anything else', () {
      expect(parseAmountCents(''), isNull);
      expect(parseAmountCents('-'), isNull);
      expect(parseAmountCents('12a'), isNull);
      expect(parseAmountCents('1,2,3,4'), isNull);
    });
  });
}
