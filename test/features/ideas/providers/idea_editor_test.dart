import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/ideas/data/idea_repository.dart';
import 'package:an_ki/features/ideas/data/link_opener.dart';
import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/domain/idea_draft.dart';
import 'package:an_ki/features/ideas/domain/idea_failure.dart';
import 'package:an_ki/features/ideas/providers/idea_editor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

final _now = DateTime(2026, 12, 10, 18, 30);

Idea _lamp({DateTime? givenAt}) => Idea(
  id: 'i1',
  personId: 'lea',
  title: 'Lampe',
  createdAt: DateTime(2026, 11, 2),
  givenAt: givenAt,
);

void main() {
  late RecordingIdeaRepository repository;
  late FakeLinkOpener links;

  ProviderContainer makeContainer({String? uid = 'u1'}) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        ideaRepositoryProvider.overrideWithValue(repository),
        linkOpenerProvider.overrideWithValue(links),
        currentUidProvider.overrideWithValue(uid),
        clockProvider.overrideWithValue(() => _now),
      ],
    );
    // Provider autoDispose : un listener le garde en vie pendant le test.
    container.listen(ideaEditorProvider, (_, _) {});
    return container;
  }

  setUp(() {
    repository = RecordingIdeaRepository(ideas: [_lamp()]);
    links = FakeLinkOpener();
  });

  test('notes an idea for the person, dated now', () async {
    final editor = makeContainer().read(ideaEditorProvider.notifier);

    await editor.add('lea', parseIdeaText('Théière https://x.fr/t'));

    final added = repository.ideas.last;
    expect(added.personId, 'lea');
    expect(added.title, 'Théière');
    expect(added.url, 'https://x.fr/t');
    expect(added.createdAt, _now);
  });

  test('an invalid draft writes nothing', () async {
    final editor = makeContainer().read(ideaEditorProvider.notifier);

    await editor.add('lea', parseIdeaText('   '));
    await editor.edit('i1', parseIdeaText('a' * 301));

    expect(repository.calls, isEmpty);
  });

  test('edits, gives, takes back', () async {
    final editor = makeContainer().read(ideaEditorProvider.notifier);

    await editor.edit('i1', const IdeaDraft(title: 'Lampe en céramique'));
    await editor.markGiven('i1');
    expect(repository.ideas.single.givenAt, _now);
    await editor.unmarkGiven('i1');

    expect(repository.calls, ['update i1', 'given i1', 'ungiven i1']);
    expect(repository.ideas.single.title, 'Lampe en céramique');
    expect(repository.ideas.single.givenAt, isNull);
  });

  test('deletes for the account that started the deletion only', () async {
    final container = makeContainer(uid: 'u2');

    await container.read(ideaEditorProvider.notifier).delete('i1', uid: 'u1');
    expect(repository.calls, isEmpty);

    await container.read(ideaEditorProvider.notifier).delete('i1', uid: 'u2');
    expect(repository.ideas, isEmpty);
  });

  test('without a session, writes nothing', () async {
    final editor = makeContainer(uid: null).read(ideaEditorProvider.notifier);

    await editor.add('lea', const IdeaDraft(title: 'Gants'));

    expect(repository.calls, isEmpty);
  });

  test('publishes a refused write as an IdeaFailure', () async {
    repository.failure = IdeaFailure.failed;
    final container = makeContainer();

    await container.read(ideaEditorProvider.notifier).markGiven('i1');

    expect(
      container.read(ideaEditorProvider),
      isA<AsyncError<void>>().having(
        (state) => state.error,
        'error',
        IdeaFailure.failed,
      ),
    );
  });

  test('opens a link, or says it could not', () async {
    final container = makeContainer();
    final editor = container.read(ideaEditorProvider.notifier);

    expect(await editor.openLink('https://x.fr/t'), isTrue);
    expect(links.opened, ['https://x.fr/t']);

    links.fails = true;
    expect(await editor.openLink('https://x.fr/t'), isFalse);
    // Un lien qui ne s'ouvre pas n'est pas une écriture en échec.
    expect(container.read(ideaEditorProvider), isA<AsyncData<void>>());
  });
}
