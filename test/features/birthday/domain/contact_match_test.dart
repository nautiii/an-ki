import 'package:an_ki/features/birthday/domain/contact_link.dart';
import 'package:an_ki/features/birthday/domain/contact_match.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('same name: case, accents, hyphens and word order aside', () {
    expect(isSameName('Léa Martin', 'MARTIN  lea'), isTrue);
    expect(isSameName('Jean-Paul Roy', 'jean paul roy'), isTrue);
    expect(isSameName('Mamie', 'Mamie'), isTrue);
  });

  test('a part of the name, or no name, is not enough', () {
    expect(isSameName('Léa Martin', 'Léa'), isFalse);
    expect(isSameName('Léa', 'Léa Martin'), isFalse);
    expect(isSameName('', ''), isFalse);
  });

  ({String number, bool mobile, bool primary}) phone(
    String number, {
    bool mobile = false,
    bool primary = false,
  }) => (number: number, mobile: mobile, primary: primary);

  test('takes a mobile, the default one first, else the default number', () {
    String? number(List<({String number, bool mobile, bool primary})> phones) =>
        linkFromContacts([(name: 'Léa', phones: phones)])?.number;

    expect(
      number([
        phone('01'),
        phone('06', mobile: true),
        phone('02', primary: true),
      ]),
      '06',
    );
    expect(
      number([
        phone('06', mobile: true),
        phone('07', mobile: true, primary: true),
      ]),
      '07',
    );
    expect(number([phone('01'), phone('02', primary: true)]), '02');
    expect(number([phone('01'), phone('06', mobile: true)]), '06');
    expect(number([phone('01'), phone('02')]), '01');
    expect(number([]), isNull);
  });

  test('two contacts of that name: linked only on the same line', () {
    ContactLink? link(String first, String second) => linkFromContacts([
      (name: 'Léa Martin', phones: [phone(first)]),
      (name: 'LEA MARTIN', phones: [phone(second)]),
    ]);

    expect(
      link('06 12 34 56 78', '+33 6 12 34 56 78'),
      const ContactLink(number: '06 12 34 56 78', contactName: 'Léa Martin'),
    );
    expect(link('06 12 34 56 78', '06 99 99 99 99'), isNull);
  });
}
