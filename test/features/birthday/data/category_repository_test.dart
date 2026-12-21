import 'package:an_ki/features/birthday/data/category_repository.dart';
import 'package:an_ki/features/birthday/domain/birthday_category.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late CategoryRepository repository;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    repository = CategoryRepository(firestore: firestore);
  });

  group('watchCategories', () {
    test('maps every predefined category, and only them', () async {
      final family = await firestore.collection('category').add({
        'name': 'Family',
        'icon': 1,
        'predefined': true,
      });
      final friend = await firestore.collection('category').add({
        'name': 'Friend',
        'icon': 2,
        'predefined': true,
      });
      // Ancien groupe partagé, désormais copié chez son propriétaire.
      await firestore.collection('category').add({'name': 'Club', 'icon': 3});

      final categories = await repository.watchCategories().first;

      expect(categories.toSet(), {
        BirthdayCategory(id: family.id, name: 'Family', icon: 1),
        BirthdayCategory(id: friend.id, name: 'Friend', icon: 2),
      });
    });

    test('falls back to defaults for an old document', () async {
      await firestore.collection('category').add({'predefined': true});

      final category = (await repository.watchCategories().first).single;

      expect(category.name, '');
      expect(category.icon, Icons.category.codePoint);
    });
  });

  test('newCategoryId generates distinct local ids', () {
    final first = repository.newCategoryId();

    expect(first, isNotEmpty);
    expect(repository.newCategoryId(), isNot(first));
  });

  CollectionReference<Map<String, dynamic>> own(String uid) =>
      firestore.collection('user').doc(uid).collection('categories');

  group('private groups', () {
    test('createCategory stores the group under its owner', () async {
      final id = repository.newCategoryId();

      await repository.createCategory(
        'u1',
        BirthdayCategory(id: id, name: 'Voisins', icon: 42, tone: 4),
      );

      final doc = await own('u1').doc(id).get();
      expect(doc.data(), {'name': 'Voisins', 'icon': 42, 'tone': 4});
      final shared = await firestore.collection('category').get();
      expect(shared.docs, isEmpty);
    });

    test('a group without tone is stored without the field', () async {
      await repository.createCategory(
        'u1',
        const BirthdayCategory(id: 'g', name: 'Voisins', icon: 42),
      );

      expect((await own('u1').doc('g').get()).data(), {
        'name': 'Voisins',
        'icon': 42,
      });
    });

    test('watchOwnCategories streams only the owner groups', () async {
      await own('u1')
          .doc('mine')
          .set({'name': 'Voisins', 'icon': 1, 'tone': 4});
      await own('u2').doc('theirs').set({'name': 'Secret', 'icon': 2});

      final groups = await repository.watchOwnCategories('u1').first;

      expect(groups, [
        const BirthdayCategory(id: 'mine', name: 'Voisins', icon: 1, tone: 4),
      ]);
    });

    test('updateCategory rewrites the name and the tone', () async {
      await own('u1').doc('g').set({'name': 'Voisins', 'icon': 42, 'tone': 4});

      await repository.updateCategory(
        'u1',
        const BirthdayCategory(id: 'g', name: 'Voisinage', icon: 42, tone: 9),
      );

      expect((await own('u1').doc('g').get()).data(), {
        'name': 'Voisinage',
        'icon': 42,
        'tone': 9,
      });
    });

    test('deleteCategory erases one group of its owner', () async {
      await own('u1').doc('a').set({'name': 'A', 'icon': 1});
      await own('u1').doc('b').set({'name': 'B', 'icon': 1});

      await repository.deleteCategory('u1', 'a');

      final left = await own('u1').get();
      expect(left.docs.map((doc) => doc.id), ['b']);
    });

    CollectionReference<Map<String, dynamic>> birthdays({
      bool legacy = false,
    }) => legacy
        ? firestore.collection('birthday')
        : firestore.collection('user').doc('u1').collection('birthdays');

    Future<String> person(
      List<String> categories, {
      bool legacy = false,
    }) async => (await birthdays(legacy: legacy).add({
      if (legacy) ...{
        'uid': 'u1',
        'date': Timestamp.fromDate(DateTime(1990)),
      } else ...{
        'day': 1,
        'month': 1,
        'year': 1990,
      },
      'name': 'P',
      'surname': '',
      'categories': categories,
    })).id;

    Future<List<dynamic>> categoriesOf(
      String id, {
      bool legacy = false,
    }) async =>
        (await birthdays(legacy: legacy).doc(id).get()).data()!['categories']
            as List<dynamic>;

    test('deleteCategory drops the group from its carriers only', () async {
      await own('u1').doc('book').set({'name': 'Livres', 'icon': 1});
      final lea = await person(['book', 'family']);
      final tom = await person(['book']);
      final other = await person(['book']);

      await repository.deleteCategory('u1', 'book', carriers: [lea, tom]);

      expect((await own('u1').get()).docs, isEmpty);
      expect(await categoriesOf(lea), ['family']);
      expect(await categoriesOf(tom), isEmpty);
      expect(await categoriesOf(other), ['book']);
    });

    test('deleteCategory updates the old birthdays before M10', () async {
      await own('u1').doc('book').set({'name': 'Livres', 'icon': 1});
      final old = await person(['book', 'family'], legacy: true);
      final fresh = await person(['book']);

      await repository.deleteCategory(
        'u1',
        'book',
        carriers: [old],
        legacyBirthdays: true,
      );

      expect(await categoriesOf(old, legacy: true), ['family']);
      // Rien sous user/ : le porteur ancien n'y existe pas.
      expect(await categoriesOf(fresh), ['book']);
      expect((await birthdays().get()).docs, hasLength(1));
    });

    test('deleteCategory without carriers only erases the group', () async {
      await own('u1').doc('book').set({'name': 'Livres', 'icon': 1});
      final lea = await person(['book']);

      await repository.deleteCategory('u1', 'book');

      expect((await own('u1').get()).docs, isEmpty);
      expect(await categoriesOf(lea), ['book']);
    });

    test('deleteCategory spans several batches', () async {
      await own('u1').doc('book').set({'name': 'Livres', 'icon': 1});
      final ids = [
        for (var i = 0; i < 600; i++) await person(['book']),
      ];

      await repository.deleteCategory('u1', 'book', carriers: ids);

      expect((await own('u1').get()).docs, isEmpty);
      final left = await birthdays().get();
      expect(left.docs, hasLength(600));
      expect(
        left.docs.every((doc) => (doc.data()['categories'] as List).isEmpty),
        isTrue,
      );
    });

    test('deleteAllUserCategories erases the owner groups only', () async {
      await own('u1').doc('a').set({'name': 'A', 'icon': 1});
      await own('u1').doc('b').set({'name': 'B', 'icon': 1});
      await own('u2').doc('c').set({'name': 'C', 'icon': 1});

      await repository.deleteAllUserCategories('u1');

      expect((await own('u1').get()).docs, isEmpty);
      expect((await own('u2').get()).docs, hasLength(1));
    });
  });

  test('reads the tone of a shared category when it has one', () async {
    await firestore.collection('category').doc('x').set({
      'name': 'Sport',
      'icon': 1,
      'tone': 9,
      'predefined': true,
    });

    final category = (await repository.watchCategories().first).single;

    expect(category.tone, 9);
  });

  group('guest move (B5.5)', () {
    CollectionReference<Map<String, dynamic>> own(String uid) =>
        firestore.collection('user').doc(uid).collection('categories');

    test('marks the guest groups and returns them', () async {
      await own('guest').doc('g1').set({'name': 'Escalade', 'icon': 1});

      final marked = await repository.markForTransfer('guest', 'lea@gmail.com');

      expect(marked, [
        const BirthdayCategory(id: 'g1', name: 'Escalade', icon: 1),
      ]);
      expect(
        (await own('guest').doc('g1').get()).data()?['transferTo'],
        'lea@gmail.com',
      );
    });

    test('fetches a user groups once', () async {
      await own('target').doc('t1').set({'name': 'Voisins', 'icon': 2});

      expect(await repository.fetchOwnCategories('target'), [
        const BirthdayCategory(id: 't1', name: 'Voisins', icon: 2),
      ]);
    });

    test(
      'recreates copies under their id, then deletes the guest groups',
      () async {
        await own('guest').doc('g1').set({'name': 'Escalade', 'icon': 1});
        await own('guest').doc('g2').set({'name': 'Voisins', 'icon': 2});

        await repository.takeOver(
          'target',
          guestUid: 'guest',
          copies: const [
            BirthdayCategory(id: 'g2', name: 'Voisins', icon: 2, tone: 3),
          ],
          guestGroupIds: ['g1', 'g2'],
        );

        expect((await own('guest').get()).docs, isEmpty);
        expect((await own('target').doc('g2').get()).data(), {
          'name': 'Voisins',
          'icon': 2,
          'tone': 3,
        });
      },
    );
  });
}
