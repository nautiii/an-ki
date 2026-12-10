import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/ideas/data/idea_repository.dart';
import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/domain/idea_failure.dart';
import 'package:an_ki/features/ideas/domain/person_ideas.dart';
import 'package:an_ki/features/ideas/providers/ideas_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

Idea _idea(String id, String personId, int day) => Idea(
  id: id,
  personId: personId,
  title: id,
  createdAt: DateTime(2026, 11, day),
);

void main() {
  late RecordingIdeaRepository repository;

  ProviderContainer makeContainer({String? uid = 'u1'}) =>
      ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          ideaRepositoryProvider.overrideWithValue(repository),
          currentUidProvider.overrideWithValue(uid),
        ],
      );

  setUp(() {
    repository = RecordingIdeaRepository(
      ideas: [_idea('b', 'lea', 2), _idea('a', 'lea', 1), _idea('c', 'tom', 3)],
    );
  });

  test('gives the ideas of one person, in the order noted, minus the '
      'pending deletions', () async {
    final container = makeContainer();
    container.listen(personIdeasProvider('lea'), (_, _) {});
    List<String>? open() => container
        .read(personIdeasProvider('lea'))
        .value
        ?.open
        .map((idea) => idea.id)
        .toList();
    expect(
      container.read(personIdeasProvider('lea')),
      isA<AsyncLoading<PersonIdeas>>(),
    );

    await container.read(ideasProvider.future);
    expect(open(), ['a', 'b']);

    container.read(pendingIdeaDeletionsProvider.notifier).hide('a');
    expect(open(), ['b']);
  });

  test('is empty without a session', () async {
    final container = makeContainer(uid: null);
    container.listen(personIdeasProvider('lea'), (_, _) {});

    expect(await container.read(ideasProvider.future), isEmpty);
    expect(container.read(personIdeasProvider('lea')).value?.isEmpty, isTrue);
  });

  test('passes a stream error on', () async {
    repository.readFailure = IdeaFailure.failed;
    final container = makeContainer();
    container.listen(personIdeasProvider('lea'), (_, _) {});

    await expectLater(
      container.read(ideasProvider.future),
      throwsA(IdeaFailure.failed),
    );
    expect(container.read(personIdeasProvider('lea')).hasError, isTrue);
  });
}
