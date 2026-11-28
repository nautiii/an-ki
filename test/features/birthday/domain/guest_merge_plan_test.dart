import 'dart:typed_data';

import 'package:an_ki/features/birthday/domain/birth_date.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/domain/birthday_category.dart';
import 'package:an_ki/features/birthday/domain/guest_merge_plan.dart';
import 'package:an_ki/features/birthday/domain/reminder_lead.dart';
import 'package:flutter_test/flutter_test.dart';

Birthday _person(
  String id,
  String name, {
  int month = 10,
  int day = 9,
  int? year,
  List<String> categories = const [],
  Uint8List? picture,
  List<int> wishedYears = const [],
  Set<ReminderLead>? reminders,
  String? wishMessage,
}) => Birthday(
  id: id,
  name: name,
  surname: '',
  date: BirthDate(year: year, month: month, day: day),
  categories: categories,
  picture: picture,
  wishedYears: wishedYears,
  reminders: reminders,
  wishMessage: wishMessage,
);

BirthdayCategory _group(String id, String name) =>
    BirthdayCategory(id: id, name: name, icon: 1);

void main() {
  test('moves the guest birthdays the account does not have', () {
    final plan = planGuestMerge(
      guest: [_person('b1', 'Léa'), _person('b2', 'Tom', month: 2, day: 1)],
      guestGroups: const [],
      target: [_person('t1', 'Zoé')],
      targetGroups: const [],
    );

    expect(plan.moves, {'b1': <String>[], 'b2': <String>[]});
    expect(plan.duplicates, isEmpty);
    expect(plan.keptFor, isEmpty);
    expect(plan.newGroups, isEmpty);
  });

  test('deletes a person the account already has, like the import', () {
    final plan = planGuestMerge(
      // Même personne : casse, accents, tiret et année n'y changent rien.
      guest: [_person('b1', 'Lea-Marie', year: 1990)],
      guestGroups: const [],
      target: [_person('t1', 'léa marie')],
      targetGroups: const [],
    );

    expect(plan.moves, isEmpty);
    expect(plan.duplicates, ['b1']);
    expect(plan.keptFor, {'b1': 't1'});
  });

  test('keeps one of two guest records of the same person', () {
    final plan = planGuestMerge(
      guest: [_person('b1', 'Léa'), _person('b2', 'Lea')],
      guestGroups: const [],
      target: const [],
      targetGroups: const [],
    );

    expect(plan.moves.keys, ['b1']);
    expect(plan.duplicates, ['b2']);
    expect(plan.keptFor, {'b2': 'b1'});
  });

  test('joins a guest group to the account one of the same name, else '
      'recreates it', () {
    final escalade = _group('g1', 'Escalade');
    final voisins = _group('g2', 'Voisins');

    final plan = planGuestMerge(
      guest: [
        _person('b1', 'Léa', categories: ['g1', 'g2', 'family', 'gone']),
      ],
      guestGroups: [escalade, voisins],
      target: const [],
      targetGroups: [_group('t1', 'escalade ')],
    );

    // Prédéfini ou inconnu de l'invité, un groupe garde son id.
    expect(plan.moves, {
      'b1': ['t1', 'g2', 'family', 'gone'],
    });
    expect(plan.newGroups, [voisins]);
  });

  test('lists a group once when two guest groups join the same one', () {
    final plan = planGuestMerge(
      guest: [
        _person('b1', 'Léa', categories: ['g1', 'g2']),
      ],
      guestGroups: [_group('g1', 'Amis'), _group('g2', 'amis')],
      target: const [],
      targetGroups: [_group('t1', 'Amis')],
    );

    expect(plan.moves, {
      'b1': ['t1'],
    });
  });

  group('fills the record kept (ux D29)', () {
    final photo = Uint8List.fromList([1, 2, 3]);
    final other = Uint8List.fromList([4, 5]);

    test('with what the duplicate had and it lacked', () {
      final plan = planGuestMerge(
        guest: [
          _person(
            'b1',
            'Léa',
            picture: photo,
            wishedYears: [2025, 2023],
            reminders: {ReminderLead.weekBefore},
            wishMessage: 'Bises !',
          ),
        ],
        guestGroups: const [],
        target: [
          _person('t1', 'Léa', wishedYears: [2025]),
        ],
        targetGroups: const [],
      );

      expect(plan.fills, {
        't1': BirthdayFill(
          picture: photo,
          wishedYears: const [2023],
          reminders: const {ReminderLead.weekBefore},
          wishMessage: 'Bises !',
        ),
      });
    });

    test('never over what it already has', () {
      final plan = planGuestMerge(
        guest: [
          _person(
            'b1',
            'Léa',
            picture: other,
            wishedYears: [2025],
            reminders: {ReminderLead.weekBefore},
            wishMessage: 'Bises !',
          ),
        ],
        guestGroups: const [],
        target: [
          _person(
            't1',
            'Léa',
            picture: photo,
            wishedYears: [2025],
            reminders: {ReminderLead.sameDay},
            wishMessage: 'Coucou',
          ),
        ],
        targetGroups: const [],
      );

      expect(plan.fills, isEmpty);
    });

    test('never with « no reminder », a choice the account did not make', () {
      final plan = planGuestMerge(
        guest: [_person('b1', 'Léa', reminders: const {})],
        guestGroups: const [],
        target: [_person('t1', 'Léa')],
        targetGroups: const [],
      );

      expect(plan.fills, isEmpty);
    });

    test('never with reminders the account turned off', () {
      final plan = planGuestMerge(
        guest: [
          _person('b1', 'Léa', reminders: {ReminderLead.weekBefore}),
        ],
        guestGroups: const [],
        target: [_person('t1', 'Léa', reminders: const {})],
        targetGroups: const [],
      );

      expect(plan.fills, isEmpty);
    });

    test('from the first duplicate that has it, every wished year kept', () {
      final plan = planGuestMerge(
        guest: [
          _person('b1', 'Léa'),
          _person('b2', 'Lea', wishedYears: [2024]),
          _person('b3', 'LEA', picture: photo, wishedYears: [2022]),
          _person('b4', 'léa', picture: other),
        ],
        guestGroups: const [],
        target: const [],
        targetGroups: const [],
      );

      // La fiche gardée est la première de l'invité, reprise par le compte.
      expect(plan.moves.keys, ['b1']);
      expect(plan.fills, {
        'b1': BirthdayFill(picture: photo, wishedYears: const [2022, 2024]),
      });
    });
  });

  test('plans are equal by value', () {
    GuestMergePlan plan() => planGuestMerge(
      guest: [
        _person('b1', 'Léa', categories: ['g1']),
      ],
      guestGroups: [_group('g1', 'Amis')],
      target: const [],
      targetGroups: const [],
    );

    expect(plan(), plan());
    expect(plan().hashCode, plan().hashCode);
  });
}
