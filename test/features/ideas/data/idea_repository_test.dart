import 'package:an_ki/features/ideas/data/idea_repository.dart';
import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/domain/idea_draft.dart';
import 'package:an_ki/features/ideas/domain/idea_failure.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

final _noted = DateTime(2026, 12, 1, 9, 30);

void main() {
  late FakeFirebaseFirestore db;
  late IdeaRepository repository;

  CollectionReference<Map<String, dynamic>> ideasOf(String uid) =>
      db.collection('user').doc(uid).collection('ideas');

  setUp(() {
    db = FakeFirebaseFirestore();
    repository = IdeaRepository(firestore: db);
  });

  group('reading', () {
    test('streams the ideas of one user only', () async {
      await ideasOf('u1').doc('i1').set({
        'personId': 'lea',
        'title': 'Lampe',
        'url': 'https://etsy.com/l',
        'createdAt': Timestamp.fromDate(_noted),
        'givenAt': Timestamp.fromDate(DateTime(2026, 12, 24)),
      });
      await ideasOf('u2').doc('i2').set({'personId': 'tom', 'title': 'Gants'});

      expect(await repository.watchIdeas('u1').first, [
        Idea(
          id: 'i1',
          personId: 'lea',
          title: 'Lampe',
          url: 'https://etsy.com/l',
          createdAt: _noted,
          givenAt: DateTime(2026, 12, 24),
        ),
      ]);
    });

    test('reads old or partial documents with their defaults', () async {
      await ideasOf('u1').doc('i1').set({'personId': 'lea'});
      await ideasOf('u1').doc('i2').set({
        'personId': 'lea',
        'title': 42,
        'url': '',
        'createdAt': 'hier',
        // Réservés aux étapes suivantes : ignorés.
        'source': 'suggested',
        'offers': <Object?>[],
      });

      final ideas = await repository.watchIdeas('u1').first;
      expect(ideas, hasLength(2));
      for (final idea in ideas) {
        expect(idea.title, '');
        expect(idea.url, isNull);
        expect(idea.createdAt, DateTime.fromMillisecondsSinceEpoch(0));
        expect(idea.givenAt, isNull);
      }
    });

    test('skips an idea without a person', () async {
      await ideasOf('u1').doc('i1').set({'title': 'À trier'});

      expect(await repository.watchIdeas('u1').first, isEmpty);
    });
  });

  group('writing', () {
    test(
      'creates an idea under its client id, link omitted when absent',
      () async {
        final id = repository.newIdeaId('u1');
        await repository.createIdea(
          'u1',
          id,
          personId: 'lea',
          draft: const IdeaDraft(title: 'Théière'),
          createdAt: _noted,
        );

        final doc = await ideasOf('u1').doc(id).get();
        expect(doc.data(), {
          'personId': 'lea',
          'title': 'Théière',
          'createdAt': Timestamp.fromDate(_noted),
        });
      },
    );

    test('edits the text and drops a removed link', () async {
      await repository.createIdea(
        'u1',
        'i1',
        personId: 'lea',
        draft: const IdeaDraft(title: 'Lampe', url: 'https://etsy.com/l'),
        createdAt: _noted,
      );

      await repository.updateIdea(
        'u1',
        'i1',
        const IdeaDraft(title: 'Lampe en céramique'),
      );

      final data = (await ideasOf('u1').doc('i1').get()).data()!;
      expect(data['title'], 'Lampe en céramique');
      expect(data.containsKey('url'), isFalse);
    });

    test('marks an idea given, then takes it back', () async {
      await repository.createIdea(
        'u1',
        'i1',
        personId: 'lea',
        draft: const IdeaDraft(title: 'Lampe'),
        createdAt: _noted,
      );

      await repository.setGiven('u1', 'i1', DateTime(2026, 12, 24));
      expect(
        (await ideasOf('u1').doc('i1').get()).data()!['givenAt'],
        Timestamp.fromDate(DateTime(2026, 12, 24)),
      );

      await repository.clearGiven('u1', 'i1');
      expect(
        (await ideasOf('u1').doc('i1').get()).data()!.containsKey('givenAt'),
        isFalse,
      );
    });

    test('deletes one idea, or all the ideas of one person', () async {
      for (final (id, person) in [
        ('i1', 'lea'),
        ('i2', 'lea'),
        ('i3', 'tom'),
      ]) {
        await ideasOf('u1').doc(id).set({'personId': person, 'title': id});
      }
      await ideasOf('u2').doc('i4').set({'personId': 'lea', 'title': 'x'});

      await repository.deleteIdea('u1', 'i3');
      await repository.deleteIdeasOf('u1', 'lea');

      expect((await ideasOf('u1').get()).docs, isEmpty);
      expect((await ideasOf('u2').get()).docs, hasLength(1));
    });

    test('translates a refused write into IdeaFailure', () async {
      final doc = ideasOf('u1').doc('i1');
      whenCalling(Invocation.method(#delete, null))
          .on(doc)
          .thenThrow(
            FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
            ),
          );

      await expectLater(
        repository.deleteIdea('u1', 'i1'),
        throwsA(IdeaFailure.failed),
      );
    });
  });

  group('account', () {
    test('erases every idea of the account, nobody else', () async {
      for (var i = 0; i < 3; i++) {
        await ideasOf('u1').doc('i$i').set({'personId': 'p$i', 'title': 't'});
      }
      await ideasOf('u2').doc('x').set({'personId': 'p', 'title': 't'});

      await repository.deleteAllUserIdeas('u1');

      expect((await ideasOf('u1').get()).docs, isEmpty);
      expect((await ideasOf('u2').get()).docs, hasLength(1));
    });

    test('marks a guest\'s ideas, then the account takes them over, '
        'each following its kept person', () async {
      await ideasOf('guest').doc('i1').set({
        'personId': 'lea-guest',
        'title': 'Lampe',
        'url': 'https://etsy.com/l',
        'createdAt': Timestamp.fromDate(_noted),
      });
      await ideasOf('guest').doc('i2').set({
        'personId': 'tom',
        'title': 'Gants',
        'createdAt': Timestamp.fromDate(_noted),
        'givenAt': Timestamp.fromDate(DateTime(2026, 12, 24)),
      });

      final marked = await repository.markForTransfer('guest', 'b@gmail.com');
      expect(marked, hasLength(2));
      for (final doc in (await ideasOf('guest').get()).docs) {
        expect(doc.data()['transferTo'], 'b@gmail.com');
      }

      await repository.takeOver(
        'bob',
        guestUid: 'guest',
        ideas: marked,
        keptPeople: {'lea-guest': 'lea-bob'},
      );

      expect((await ideasOf('guest').get()).docs, isEmpty);
      final taken = {
        for (final doc in (await ideasOf('bob').get()).docs) doc.id: doc.data(),
      };
      expect(taken['i1'], {
        'personId': 'lea-bob',
        'title': 'Lampe',
        'url': 'https://etsy.com/l',
        'createdAt': Timestamp.fromDate(_noted),
      });
      expect(taken['i2'], {
        'personId': 'tom',
        'title': 'Gants',
        'createdAt': Timestamp.fromDate(_noted),
        'givenAt': Timestamp.fromDate(DateTime(2026, 12, 24)),
      });
    });
  });
}
