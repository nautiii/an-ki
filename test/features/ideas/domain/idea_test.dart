import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/domain/idea_draft.dart';
import 'package:flutter_test/flutter_test.dart';

Idea _idea({String title = 'Théière', String? url, DateTime? givenAt}) => Idea(
  id: 'i1',
  personId: 'p1',
  title: title,
  url: url,
  createdAt: DateTime(2026, 12, 2),
  givenAt: givenAt,
);

void main() {
  test('a link alone reads as its domain', () {
    final idea = _idea(title: '', url: 'https://www.fnac.com/a/1');
    expect(idea.label, 'fnac.com');
    expect(idea.domain, 'fnac.com');
  });

  test('text without link has no domain', () {
    expect(_idea().domain, isNull);
    expect(_idea().label, 'Théière');
  });

  test('its text parses back into the same title and link', () {
    for (final idea in [
      _idea(),
      _idea(url: 'https://x.fr/t'),
      _idea(title: '', url: 'https://x.fr/t'),
      // Un second lien resté dans le titre ne prend pas la place du premier.
      _idea(title: 'Lampe ou https://b.fr', url: 'https://a.fr'),
    ]) {
      expect(
        parseIdeaText(idea.text),
        IdeaDraft(title: idea.title, url: idea.url),
      );
    }
  });

  test('is given once it has a date', () {
    expect(_idea().isGiven, isFalse);
    expect(_idea(givenAt: DateTime(2026, 12, 24)).isGiven, isTrue);
  });
}
