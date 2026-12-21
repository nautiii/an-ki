import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/data/birthday_repository.dart';
import 'package:an_ki/features/birthday/data/category_repository.dart';
import 'package:an_ki/features/birthday/domain/birth_date.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/domain/birthday_category.dart';
import 'package:an_ki/features/birthday/providers/birthday_provider.dart';
import 'package:an_ki/features/birthday/providers/category_editor.dart';
import 'package:an_ki/features/birthday/providers/category_provider.dart';
import 'package:an_ki/features/user/data/user_repository.dart';
import 'package:an_ki/features/user/domain/user_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

const _book = BirthdayCategory(
  id: 'book',
  name: 'Club de lecture',
  icon: 42,
  tone: 4,
);

Birthday _tagged(String id, List<String> categories) => Birthday(
  id: id,
  name: 'P$id',
  surname: '',
  date: const BirthDate(month: 1, day: 1),
  categories: categories,
);

void main() {
  late RecordingCategoryRepository categories;
  late RecordingBirthdayRepository birthdays;

  Future<ProviderContainer> makeContainer({
    String? uid = 'u',
    UserProfile? profile,
  }) async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        userRepositoryProvider.overrideWithValue(
          RecordingUserRepository(stored: profile),
        ),
        categoryRepositoryProvider.overrideWithValue(categories),
        birthdayRepositoryProvider.overrideWithValue(birthdays),
        currentUidProvider.overrideWithValue(uid),
      ],
    );
    // Provider autoDispose : un listener le garde en vie pendant le test.
    container
      ..listen(categoryEditorProvider, (_, _) {})
      ..listen(birthdaysProvider, (_, _) {})
      ..listen(ownCategoriesProvider, (_, _) {});
    await container.read(birthdaysProvider.future);
    await container.read(ownCategoriesProvider.future);
    return container;
  }

  setUp(() {
    categories = RecordingCategoryRepository(const [], own: const [_book]);
    birthdays = RecordingBirthdayRepository(
      initial: [
        _tagged('1', ['book', 'fam']),
        _tagged('2', ['fam']),
        _tagged('3', ['book', 'goat']),
      ],
    );
  });

  group('create', () {
    test('creates a private group and returns its id at once', () async {
      final container = await makeContainer();

      final id = container
          .read(categoryEditorProvider.notifier)
          .create(' Voisins ', icon: 42, tone: 4);

      expect(id, 'new-cat-1');
      await pumpEventQueue();
      expect(categories.created, [
        const BirthdayCategory(
          id: 'new-cat-1',
          name: 'Voisins',
          icon: 42,
          tone: 4,
        ),
      ]);
      expect(categories.createdFor, ['u']);
      expect(container.read(categoryEditorProvider), isA<AsyncData<void>>());
    });

    test('creates nothing without a session', () async {
      final container = await makeContainer(uid: null);

      final id = container
          .read(categoryEditorProvider.notifier)
          .create('Voisins', icon: 42, tone: 4);

      expect(id, isNull);
      await pumpEventQueue();
      expect(categories.created, isEmpty);
    });

    test('publishes a failed write as an AsyncError', () async {
      categories = RecordingCategoryRepository(
        const [],
        failure: Exception('permission-denied'),
      );
      final container = await makeContainer();

      container
          .read(categoryEditorProvider.notifier)
          .create('Voisins', icon: 42, tone: 4);
      await pumpEventQueue();

      expect(container.read(categoryEditorProvider).hasError, isTrue);
    });
  });

  group('edit', () {
    test('rewrites the group with a trimmed name', () async {
      final container = await makeContainer();

      container
          .read(categoryEditorProvider.notifier)
          .edit(
            const BirthdayCategory(
              id: 'book',
              name: ' Lecture ',
              icon: 42,
              tone: 9,
            ),
          );
      await pumpEventQueue();

      expect(categories.edited, [
        const BirthdayCategory(id: 'book', name: 'Lecture', icon: 42, tone: 9),
      ]);
    });

    test('edits nothing without a session', () async {
      final container = await makeContainer(uid: null);

      container.read(categoryEditorProvider.notifier).edit(_book);
      await pumpEventQueue();

      expect(categories.edited, isEmpty);
    });
  });

  group('remove', () {
    test('deletes an own group and drops it from its birthdays', () async {
      final container = await makeContainer();

      await container
          .read(categoryEditorProvider.notifier)
          .remove('book', uid: 'u');

      expect(categories.deleted, ['book']);
      expect(categories.deletedCarriers, {
        'book': ['1', '3'],
      });
      expect(container.read(categoryEditorProvider), isA<AsyncData<void>>());
    });

    test('drops it from the old path while the profile lacks m10', () async {
      final container = await makeContainer(
        profile: const UserProfile(id: 'u', name: '', surname: ''),
      );

      await container
          .read(categoryEditorProvider.notifier)
          .remove('book', uid: 'u');

      expect(categories.deletedCarriersLegacy, {'book': true});
    });

    test('drops it from the new path once the profile has m10', () async {
      final container = await makeContainer(
        profile: const UserProfile(
          id: 'u',
          name: '',
          surname: '',
          migrations: {'m10'},
        ),
      );

      await container
          .read(categoryEditorProvider.notifier)
          .remove('book', uid: 'u');

      expect(categories.deletedCarriersLegacy, {'book': false});
    });

    test('touches no birthday when none carries the group', () async {
      categories = RecordingCategoryRepository(
        const [],
        own: const [
          BirthdayCategory(id: 'doggo', name: 'Chiens', icon: 1, tone: 1),
        ],
      );
      final container = await makeContainer();

      await container
          .read(categoryEditorProvider.notifier)
          .remove('doggo', uid: 'u');

      expect(categories.deleted, ['doggo']);
      expect(categories.deletedCarriers, {'doggo': isEmpty});
    });

    test('does nothing without a session', () async {
      final container = await makeContainer(uid: null);

      await container
          .read(categoryEditorProvider.notifier)
          .remove('book', uid: null);

      expect(categories.deleted, isEmpty);
      expect(categories.deletedCarriers, isEmpty);
    });

    test('drops a removal started on another account', () async {
      final container = await makeContainer(uid: 'other');

      await container
          .read(categoryEditorProvider.notifier)
          .remove('book', uid: 'u');

      expect(categories.deleted, isEmpty);
      expect(categories.deletedCarriers, isEmpty);
      expect(container.read(categoryEditorProvider), isA<AsyncData<void>>());
    });

    test('publishes a failed removal as an AsyncError', () async {
      categories = RecordingCategoryRepository(
        const [],
        own: const [_book],
        failure: Exception('unavailable'),
      );
      final container = await makeContainer();

      await container
          .read(categoryEditorProvider.notifier)
          .remove('book', uid: 'u');

      expect(container.read(categoryEditorProvider).hasError, isTrue);
      expect(categories.deletedCarriers, isEmpty);
    });

    test("leaves a group that isn't private alone", () async {
      final container = await makeContainer();

      await container
          .read(categoryEditorProvider.notifier)
          .remove('fam', uid: 'u');

      expect(categories.deleted, isEmpty);
      expect(categories.deletedCarriers, isEmpty);
      expect(container.read(categoryEditorProvider), isA<AsyncData<void>>());
    });
  });
}
