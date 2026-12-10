import 'package:an_ki/features/ideas/domain/idea_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseIdeaText', () {
    test('keeps plain text, spaces tightened', () {
      expect(
        parseIdeaText('  Une   théière\nen fonte '),
        const IdeaDraft(title: 'Une théière en fonte'),
      );
    });

    test('takes a link at the end out of the text', () {
      expect(
        parseIdeaText(
          'Lampe de chevet en céramique https://www.etsy.com/fr/listing/1234567',
        ),
        const IdeaDraft(
          title: 'Lampe de chevet en céramique',
          url: 'https://www.etsy.com/fr/listing/1234567',
        ),
      );
    });

    test('takes a link at the start or in the middle out of the text', () {
      expect(
        parseIdeaText('https://fnac.com/a/1 casque audio'),
        const IdeaDraft(title: 'casque audio', url: 'https://fnac.com/a/1'),
      );
      expect(
        parseIdeaText('Casque https://fnac.com/a/1 en promo'),
        const IdeaDraft(title: 'Casque en promo', url: 'https://fnac.com/a/1'),
      );
    });

    test('a link alone keeps an empty text', () {
      final draft = parseIdeaText(' https://www.fnac.com/a/123 ');
      expect(
        draft,
        const IdeaDraft(title: '', url: 'https://www.fnac.com/a/123'),
      );
      expect(draft.isValid, isTrue);
    });

    test('leaves the punctuation that follows a link in the text', () {
      expect(
        parseIdeaText('Un livre (https://x.fr/livre).'),
        const IdeaDraft(title: 'Un livre.', url: 'https://x.fr/livre'),
      );
      expect(
        parseIdeaText('Voir https://x.fr/a, ou mieux.'),
        const IdeaDraft(title: 'Voir, ou mieux.', url: 'https://x.fr/a'),
      );
      expect(
        parseIdeaText('https://x.fr/a.'),
        const IdeaDraft(title: '', url: 'https://x.fr/a'),
      );
    });

    test('keeps a parenthesis that belongs to the link', () {
      expect(
        parseIdeaText('https://fr.wikipedia.org/wiki/Th%C3%A9_(boisson)'),
        const IdeaDraft(
          title: '',
          url: 'https://fr.wikipedia.org/wiki/Th%C3%A9_(boisson)',
        ),
      );
    });

    test('drops a separator left at the end', () {
      expect(
        parseIdeaText('Lampe : https://x.fr/l'),
        const IdeaDraft(title: 'Lampe', url: 'https://x.fr/l'),
      );
    });

    test('takes the first link only; the second stays in the text', () {
      expect(
        parseIdeaText('Jeu https://a.fr/1 ou https://b.fr/2'),
        const IdeaDraft(title: 'Jeu ou https://b.fr/2', url: 'https://a.fr/1'),
      );
    });

    test('reads the scheme whatever its case', () {
      expect(parseIdeaText('Gants HTTPS://shop.fr/g').url, 'HTTPS://shop.fr/g');
    });

    test('other schemes and links inside a word stay text', () {
      expect(
        parseIdeaText('mailto:lea@example.com intent://x'),
        const IdeaDraft(title: 'mailto:lea@example.com intent://x'),
      );
      expect(
        parseIdeaText('voirhttps://x.fr'),
        const IdeaDraft(title: 'voirhttps://x.fr'),
      );
      expect(parseIdeaText('https:// rien').url, isNull);
    });
  });

  group('IdeaDraft', () {
    test('is empty without text nor link', () {
      expect(parseIdeaText('   ').isEmpty, isTrue);
      expect(parseIdeaText('   ').isValid, isFalse);
    });

    test('refuses a text over 300 characters, link excluded', () {
      final long = 'a' * 301;
      expect(parseIdeaText(long).isTooLong, isTrue);
      expect(parseIdeaText(long).isValid, isFalse);
      expect(
        parseIdeaText('${'a' * 300} https://x.fr/${'b' * 400}').isValid,
        isTrue,
      );
    });

    test('a link over 2048 characters stays text', () {
      final draft = parseIdeaText('https://x.fr/${'b' * 2048}');
      expect(draft.url, isNull);
    });
  });

  test('linkDomain drops www. and lowers the case', () {
    expect(linkDomain('https://WWW.Fnac.com/a/1'), 'fnac.com');
    expect(linkDomain('https://shop.etsy.com'), 'shop.etsy.com');
  });
}
