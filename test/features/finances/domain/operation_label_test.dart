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
      expect(
        cleanBankLabel('PRLV SEPA ASSURANCE EXEMPLE 000000123456 REF'),
        'PRLV SEPA ASSURANCE EXEMPLE REF',
      );
    });

    test('drops an IBAN, spaced or not', () {
      expect(
        cleanBankLabel('VIR FR7600000000000000000000000 LOYER'),
        'VIR LOYER',
      );
      expect(
        cleanBankLabel('VIR FR76 0000 0000 0000 0000 0000 000 LOYER'),
        'VIR LOYER',
      );
    });

    test('keeps the original text when nothing would remain', () {
      expect(cleanBankLabel(' 1234567 '), '1234567');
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
  });
}
