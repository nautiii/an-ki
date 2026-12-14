import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/domain/person_ideas.dart';
import 'package:flutter_test/flutter_test.dart';

Idea _idea(
  String id, {
  String personId = 'lea',
  required int day,
  int? givenDay,
}) => Idea(
  id: id,
  personId: personId,
  title: id,
  createdAt: DateTime(2026, 11, day),
  givenAt: givenDay == null ? null : DateTime(2026, 12, givenDay),
);

void main() {
  test('gift ideas show from seven days before to the day before', () {
    expect(
      [for (var days = 0; days <= 8; days++) showsGiftIdeas(days)],
      [false, true, true, true, true, true, true, true, false],
    );
  });

  test('open ideas keep the order they were noted in, newest last', () {
    final ideas = [_idea('c', day: 3), _idea('a', day: 1), _idea('b', day: 2)];

    expect(personIdeas(ideas, 'lea').open.map((idea) => idea.id), [
      'a',
      'b',
      'c',
    ]);
  });

  test('given ideas come most recently given first', () {
    final ideas = [
      _idea('a', day: 1, givenDay: 2),
      _idea('b', day: 2, givenDay: 20),
      _idea('c', day: 3),
    ];

    final result = personIdeas(ideas, 'lea');
    expect(result.given.map((idea) => idea.id), ['b', 'a']);
    expect(result.open.map((idea) => idea.id), ['c']);
  });

  test('keeps only the ideas of that person, hidden ones aside', () {
    final ideas = [
      _idea('a', day: 1),
      _idea('b', day: 2, personId: 'tom'),
      _idea('c', day: 3),
    ];

    final result = personIdeas(ideas, 'lea', hidden: {'c'});
    expect(result.open.map((idea) => idea.id), ['a']);
    expect(personIdeas(ideas, 'max').isEmpty, isTrue);
  });

  test('same date: ordered by id, so the list never jumps', () {
    final ideas = [_idea('b', day: 1), _idea('a', day: 1)];

    expect(personIdeas(ideas, 'lea').open.map((idea) => idea.id), ['a', 'b']);
  });
}
