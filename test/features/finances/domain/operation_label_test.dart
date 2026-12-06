import 'package:an_ki/features/finances/domain/bourso_statement.dart';
import 'package:an_ki/features/finances/domain/operation_label.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cleanBankLabel', () {
    test('drops the card date, its last digits and long numbers', () {
      expect(
        cleanBankLabel('CARTE 26/11/26 PRIMEUR DU COIN CB*0000'),
        'PRIMEUR DU COIN',
      );
      expect(cleanBankLabel('CARTE 03/11 KIOSQUE X0000'), 'KIOSQUE');
      expect(cleanBankLabel('CARTE 28/11/26'), '');
      expect(
        cleanBankLabel('PRLV SEPA ASSURANCE EXEMPLE 000000123456 REF'),
        'PRLV SEPA ASSURANCE EXEMPLE REF',
      );
    });

    test('drops an IBAN, spaced or not, in any case', () {
      expect(
        cleanBankLabel('VIR FR7600000000000000000000000 LOYER'),
        'VIR LOYER',
      );
      expect(
        cleanBankLabel('VIR FR76 0000 0000 0000 0000 0000 000 LOYER'),
        'VIR LOYER',
      );
      expect(
        cleanBankLabel('VIR FR76  0000  0000  0000  0000  0000  000 LOYER'),
        'VIR LOYER',
      );
      expect(
        cleanBankLabel('vir fr76 0000 0000 01ab cdef ghij k00 loyer'),
        'vir loyer',
      );
    });

    test('drops a card number, grouped or masked', () {
      expect(
        cleanBankLabel('PAIEMENT 4974 0000 0000 0000 BOUTIQUE'),
        'PAIEMENT BOUTIQUE',
      );
      expect(
        cleanBankLabel('PAIEMENT 4974-00XX-XXXX-0000 BOUTIQUE'),
        'PAIEMENT BOUTIQUE',
      );
      expect(
        cleanBankLabel('PAIEMENT 497400XXXXXX0000 BOUTIQUE'),
        'PAIEMENT BOUTIQUE',
      );
      expect(cleanBankLabel('PAIEMENT ****0000 BOUTIQUE'), 'PAIEMENT BOUTIQUE');
      expect(cleanBankLabel('BOUTIQUE CB****0000'), 'BOUTIQUE');
      expect(cleanBankLabel('BOUTIQUE xxxxxx0000'), 'BOUTIQUE');
      expect(
        cleanBankLabel('PAIEMENT 3700 000000 00000 BOUTIQUE'),
        'PAIEMENT BOUTIQUE',
      );
      // Aucun chiffre de la carte ne survit.
      for (final label in [
        'PAIEMENT 4974 0000 0000 0001 BOUTIQUE',
        'PAIEMENT 497400XXXXXX0001 BOUTIQUE',
      ]) {
        expect(cleanBankLabel(label), isNot(contains('0001')));
      }
    });

    test('blanks between the groups do not protect a card number', () {
      for (final label in [
        'PAIEMENT 4974  0000  0000  0000 BOUTIQUE',
        'PAIEMENT 4974\t0000\t0000\t0000 BOUTIQUE',
        'PAIEMENT 4974 0000 0000 0000 BOUTIQUE',
        'PAIEMENT 4974/0000/0000/0000 BOUTIQUE',
        'PAIEMENT 4974  XXXX  XXXX  0000 BOUTIQUE',
      ]) {
        expect(cleanBankLabel(label), 'PAIEMENT BOUTIQUE', reason: label);
      }
    });

    test('drops references and numbers written in groups', () {
      expect(
        cleanBankLabel('PRLV SEPA EXEMPLE RUM 1A2B3C4D5E6F7G'),
        'PRLV SEPA EXEMPLE RUM',
      );
      expect(
        cleanBankLabel('PRLV SEPA EXEMPLE ICS FR00ZZZ000000'),
        'PRLV SEPA EXEMPLE ICS',
      );
      expect(cleanBankLabel('VIR TEL 06 00 00 00 00 MERCI'), 'VIR TEL MERCI');
      expect(cleanBankLabel('REF 000 000 000 00 LOYER'), 'REF LOYER');
      expect(
        cleanBankLabel('CONTRAT N 00000-00000 ASSURANCE'),
        'CONTRAT N ASSURANCE',
      );
      for (final reference in [
        '000 000',
        '0000 0000',
        '000/000/000',
        '00.000.000',
        '00-00-00-00-00',
        '000-000-000',
        '0000-000000',
      ]) {
        expect(cleanBankLabel('REF $reference LOYER'), 'REF LOYER');
      }
      // Le prix de la prudence : des nombres voisins partent aussi.
      expect(cleanBankLabel('BOUTIQUE 2026 2027'), 'BOUTIQUE');
      expect(cleanBankLabel('BOUTIQUE 2026 2027 2028'), 'BOUTIQUE');
    });

    test('keeps the words and short numbers around them', () {
      for (final label in [
        'MAX1234 STORE',
        'XBOX2000 N0012',
        'TAXI 75011 PARIS',
        'ACHAT 2026-11-28 XXL',
        'LIVRAISON 28.11.2026',
        'ACHAT 28/11/2026',
        'RETRAIT DAB 28/11/26 PARIS',
        'PIZZA 2 4 6',
        'IPHONE15 PRO 256',
        'AB12 CAFE BIOS PARC NORD',
        'PC24 PARC AUTO',
      ]) {
        expect(cleanBankLabel(label), label);
      }
    });

    test('nothing when only numbers were there, never the raw text', () {
      expect(cleanBankLabel(' 1234567 '), '');
      expect(cleanBankLabel('FR7600000000000000000000000'), '');
      expect(cleanBankLabel('4974 0000 0000 0000'), '');
      expect(cleanBankLabel('CB*0000'), '');
      expect(cleanBankLabel('06 00 00 00 00'), '');
    });
  });

  group('displayLabel', () {
    StatementLine line({required String raw, String? suggested}) =>
        StatementLine(
          day: DateTime(2026, 11, 2),
          amountCents: -100,
          rawLabel: raw,
          suggestedLabel: suggested,
        );

    test('prefers the merchant the bank suggests', () {
      expect(
        displayLabel(
          line(raw: 'CARTE 01/11/26 BOUL LUNE CB*0000', suggested: 'Lune'),
        ),
        'Lune',
      );
    });

    test('falls back to the cleaned bank label', () {
      expect(
        displayLabel(line(raw: 'CARTE 01/11/26 BOUL LUNE CB*0000')),
        'BOUL LUNE',
      );
      expect(displayLabel(line(raw: 'KIOSQUE', suggested: '  ')), 'KIOSQUE');
    });

    test('nothing when neither label keeps a word', () {
      expect(displayLabel(line(raw: '00000000000', suggested: '000000')), '');
    });
  });
}
