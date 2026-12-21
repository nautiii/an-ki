import 'dart:convert';
import 'dart:typed_data';

import 'package:an_ki/features/birthday/data/birthday_repository.dart';
import 'package:an_ki/features/birthday/domain/birth_date.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/domain/birthday_draft.dart';
import 'package:an_ki/features/birthday/domain/guest_merge_plan.dart';
import 'package:an_ki/features/birthday/domain/reminder_lead.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late BirthdayRepository repository;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    repository = BirthdayRepository(firestore: firestore);
  });

  BirthdayDraft draft({
    String name = 'Alice',
    String surname = 'Wonderland',
    BirthDate date = const BirthDate(year: 1990, month: 5, day: 10),
    Uint8List? picture,
  }) => BirthdayDraft(
    name: name,
    surname: surname,
    date: date,
    categories: const ['family'],
    picture: picture,
  );

  /// Anniversaires de [uid] depuis M10.
  CollectionReference<Map<String, dynamic>> own(String uid) =>
      firestore.collection('user').doc(uid).collection('birthdays');

  /// Ancienne collection, d'avant M10.
  CollectionReference<Map<String, dynamic>> old() =>
      firestore.collection('birthday');

  /// Un document de M10 (1990-05-10 par défaut), chez `user-1` par défaut.
  Future<DocumentReference<Map<String, dynamic>>> seed(
    Map<String, dynamic> data, {
    String uid = 'user-1',
  }) => own(uid).add({'day': 10, 'month': 5, 'year': 1990, ...data});

  Future<Map<String, dynamic>> stored(
    String id, {
    String uid = 'user-1',
  }) async => (await own(uid).doc(id).get()).data()!;

  /// Un document d'avant M10, à `user-1`.
  Future<DocumentReference<Map<String, dynamic>>> seedOld(
    Map<String, dynamic> data,
  ) => old().add({'uid': 'user-1', ...data});

  Timestamp at(int year, int month, int day) =>
      Timestamp.fromDate(DateTime(year, month, day));

  group('watchBirthdays', () {
    test('only emits the birthdays of the given uid', () async {
      await seed({'name': 'Mine'});
      await seed({'name': 'Other'}, uid: 'user-2');

      final birthdays = await repository.watchBirthdays('user-1').first;

      expect(birthdays, hasLength(1));
      expect(birthdays.single.name, 'Mine');
    });

    test('maps every field, decoding the picture', () async {
      final ref = await seed({
        'name': 'Alice',
        'surname': 'Wonderland',
        'categories': ['family', 'friend'],
        'picture': base64Encode([1, 2, 3]),
      });

      final birthdays = await repository.watchBirthdays('user-1').first;

      expect(birthdays, [
        Birthday(
          id: ref.id,
          name: 'Alice',
          surname: 'Wonderland',
          date: const BirthDate(year: 1990, month: 5, day: 10),
          categories: const ['family', 'friend'],
          picture: Uint8List.fromList([1, 2, 3]),
        ),
      ]);
    });

    test('applies defaults to a document missing fields', () async {
      final ref = await own('user-1').add({'day': 1, 'month': 1, 'year': 1985});

      final birthdays = await repository.watchBirthdays('user-1').first;

      expect(birthdays, [
        Birthday(
          id: ref.id,
          name: '',
          surname: '',
          date: const BirthDate(year: 1985, month: 1, day: 1),
        ),
      ]);
    });

    test('reads an absent year as unknown', () async {
      await own('user-1').add({'name': 'Mamie', 'day': 15, 'month': 10});

      final birthday = (await repository.watchBirthdays('user-1').first).single;

      expect(birthday.date, const BirthDate(month: 10, day: 15));
    });

    test('reads a year that is not an int as unknown', () async {
      await own('user-1').add({'day': 15, 'month': 10, 'year': '1990'});

      final birthday = (await repository.watchBirthdays('user-1').first).single;

      expect(birthday.date, const BirthDate(month: 10, day: 15));
    });

    test('keeps 29 February without a year', () async {
      await own('user-1').add({'day': 29, 'month': 2});

      final birthday = (await repository.watchBirthdays('user-1').first).single;

      expect(birthday.date, const BirthDate(month: 2, day: 29));
    });

    test('skips a date that does not exist', () async {
      await own('user-1').add({'name': 'm13', 'day': 1, 'month': 13});
      await own('user-1').add({'name': 'd0', 'day': 0, 'month': 5});
      await own('user-1').add({'name': 'feb30', 'day': 30, 'month': 2});
      await own('user-1')
          .add({'name': 'feb29', 'day': 29, 'month': 2, 'year': 2001});
      await seed({'name': 'Fine'});

      final birthdays = await repository.watchBirthdays('user-1').first;

      expect(birthdays.map((b) => b.name), ['Fine']);
    });

    test('skips a document whose day is not an int', () async {
      await own('user-1').add({'name': 'Odd', 'day': '10', 'month': 5});
      await seed({'name': 'Fine'});

      final birthdays = await repository.watchBirthdays('user-1').first;

      expect(birthdays.map((b) => b.name), ['Fine']);
    });

    test('reads the years wished, skipping what is not a year', () async {
      await seed({
        'name': 'Alice',
        'wishedYears': [2024, 'oops', 2026],
      });

      final birthday = (await repository.watchBirthdays('user-1').first).single;

      expect(birthday.wishedYears, [2024, 2026]);
    });

    test('reads own reminders, skipping an unknown lead', () async {
      await seed({
        'reminders': ['dayBefore', 'hourBefore', 'sameDay'],
      });
      await seed({'reminders': <String>[]});

      final birthdays = await repository.watchBirthdays('user-1').first;

      expect(birthdays.map((b) => b.reminders), [
        {ReminderLead.dayBefore, ReminderLead.sameDay},
        // Liste vide : aucun rappel, pas le réglage par défaut.
        isEmpty,
      ]);
    });

    test('drops an undecodable picture', () async {
      await seed({'name': 'Alice', 'picture': '!!not base64!!'});

      final birthday = (await repository.watchBirthdays('user-1').first).single;

      expect(birthday.picture, isNull);
    });

    test('skips a document without a date instead of failing', () async {
      await own('user-1').add({'name': 'Broken'});
      await seed({'name': 'Fine'});

      final birthdays = await repository.watchBirthdays('user-1').first;

      expect(birthdays.map((b) => b.name), ['Fine']);
    });
  });

  group('createBirthday', () {
    test('draws a fresh id each time, before any write', () async {
      final first = repository.newBirthdayId();
      final second = repository.newBirthdayId();

      expect(first, isNot(second));
      expect((await own('user-1').get()).docs, isEmpty);
      expect((await old().get()).docs, isEmpty);
    });

    test('stores the trimmed draft, without uid, on the given id', () async {
      final id = repository.newBirthdayId();

      await repository.createBirthday(
        'user-1',
        id,
        draft(name: '  Alice  ', surname: ' Wonderland '),
      );

      final doc = (await own('user-1').get()).docs.single;
      expect(doc.id, id);
      expect(doc.data(), {
        'name': 'Alice',
        'surname': 'Wonderland',
        'day': 10,
        'month': 5,
        'year': 1990,
        'categories': ['family'],
      });
      expect((await old().get()).docs, isEmpty);
    });

    test('writes the same document again on a retry', () async {
      await repository.createBirthday('user-1', 'lea', draft());
      await repository.createBirthday('user-1', 'lea', draft());

      expect((await own('user-1').get()).docs, hasLength(1));
    });

    test('leaves the year out when unknown', () async {
      await repository.createBirthday(
        'user-1',
        'mamie',
        draft(date: const BirthDate(month: 2, day: 29)),
      );

      final data = (await own('user-1').get()).docs.single.data();
      expect(data['day'], 29);
      expect(data['month'], 2);
      expect(data.containsKey('year'), isFalse);
    });

    test('encodes the picture as base64 when provided', () async {
      final bytes = Uint8List.fromList([1, 2, 3, 4]);

      await repository.createBirthday('user-1', 'alice', draft(picture: bytes));

      final doc = (await own('user-1').get()).docs.single;
      expect(doc.data()['picture'], base64Encode(bytes));
    });
  });

  group('own reminders', () {
    test('are left out of a new birthday, which follows the default', () async {
      await repository.createBirthday('user-1', 'alice', draft());

      final doc = (await own('user-1').get()).docs.single;
      expect(doc.data().containsKey('reminders'), isFalse);
    });

    test('are stored by name, earliest first, alone', () async {
      final ref = await seed({'name': 'Old'});

      await repository.updateReminders('user-1', ref.id, {
        ReminderLead.sameDay,
        ReminderLead.monthBefore,
      });

      final data = await stored(ref.id);
      expect(data['reminders'], ['monthBefore', 'sameDay']);
      expect(data['name'], 'Old');
      expect(data.containsKey('uid'), isFalse);
    });

    test('store an empty list to mute the person', () async {
      final ref = await seed({'name': 'Old'});

      await repository.updateReminders('user-1', ref.id, const {});

      expect((await stored(ref.id))['reminders'], isEmpty);
    });

    test('are erased when the person goes back to the default', () async {
      final ref = await seed({'name': 'Old', 'reminders': <String>[]});

      await repository.updateReminders('user-1', ref.id, null);

      expect((await stored(ref.id)).containsKey('reminders'), isFalse);
    });

    test('are kept by an update of the other fields', () async {
      final ref = await seed({
        'name': 'Old',
        'reminders': ['dayBefore'],
      });

      await repository.updateBirthday('user-1', ref.id, draft(name: 'New'));

      final data = await stored(ref.id);
      expect(data['name'], 'New');
      expect(data['reminders'], ['dayBefore']);
    });
  });

  group('own wish message', () {
    test('is read, and absent from older documents', () async {
      await seed({'name': 'Old'});
      await seed({'name': 'Own', 'wishMessage': 'Coucou'});
      await seed({'name': 'Blank', 'wishMessage': '  '});

      final birthdays = await repository.fetchBirthdays('user-1');
      final messages = {
        for (final birthday in birthdays) birthday.name: birthday.wishMessage,
      };
      expect(messages, {'Old': null, 'Own': 'Coucou', 'Blank': null});
    });

    test('is stored alone', () async {
      final ref = await seed({'name': 'Old'});

      await repository.updateWishMessage('user-1', ref.id, 'Coucou');

      final data = await stored(ref.id);
      expect(data['wishMessage'], 'Coucou');
      expect(data['name'], 'Old');
      expect(data.containsKey('uid'), isFalse);
    });

    test('is erased when the person goes back to the default', () async {
      final ref = await seed({'name': 'Old', 'wishMessage': 'Coucou'});

      await repository.updateWishMessage('user-1', ref.id, null);

      expect((await stored(ref.id)).containsKey('wishMessage'), isFalse);
    });

    test('is kept by an update of the other fields', () async {
      final ref = await seed({'name': 'Old', 'wishMessage': 'Coucou'});

      await repository.updateBirthday('user-1', ref.id, draft(name: 'New'));

      expect((await stored(ref.id))['wishMessage'], 'Coucou');
    });
  });

  group('updateBirthday', () {
    test('overwrites the stored fields, without writing a uid', () async {
      final ref = await seed({'name': 'Old', 'surname': 'X'});

      await repository.updateBirthday('user-1', ref.id, draft(name: 'Updated'));

      final data = await stored(ref.id);
      expect(data['name'], 'Updated');
      expect(data['day'], 10);
      expect(data['month'], 5);
      expect(data['year'], 1990);
      expect(data.containsKey('uid'), isFalse);
    });

    test('deletes the year when the update removes it', () async {
      final ref = await seed({'name': 'Mamie'});

      await repository.updateBirthday(
        'user-1',
        ref.id,
        draft(date: const BirthDate(month: 10, day: 15)),
      );

      final data = await stored(ref.id);
      expect(data['day'], 15);
      expect(data['month'], 10);
      expect(data.containsKey('year'), isFalse);
    });

    test('writes the year when the update adds it', () async {
      final ref = await own('user-1')
          .add({'name': 'Mamie', 'day': 15, 'month': 10});

      await repository.updateBirthday('user-1', ref.id, draft());

      final data = await stored(ref.id);
      expect(data['year'], 1990);
      expect(data['day'], 10);
      expect(data['month'], 5);
    });

    test('keeps the stored picture when the draft has none', () async {
      final ref = await seed({'name': 'Old', 'picture': 'kept'});

      await repository.updateBirthday('user-1', ref.id, draft());

      expect((await stored(ref.id))['picture'], 'kept');
    });

    test('encodes a new picture when provided', () async {
      final ref = await seed({'name': 'Old'});
      final bytes = Uint8List.fromList([9, 9, 9]);

      await repository.updateBirthday('user-1', ref.id, draft(picture: bytes));

      expect((await stored(ref.id))['picture'], base64Encode(bytes));
    });

    test('keeps the years wished', () async {
      final ref = await seed({
        'name': 'Old',
        'wishedYears': [2025],
      });

      await repository.updateBirthday('user-1', ref.id, draft());

      expect((await stored(ref.id))['wishedYears'], [2025]);
    });
  });

  group('markWished and unmarkWished', () {
    test('add a year once and leave the other fields alone', () async {
      final ref = await seed({
        'name': 'Alice',
        'wishedYears': [2025],
      });

      await repository.markWished('user-1', ref.id, 2026);
      await repository.markWished('user-1', ref.id, 2026);

      final data = await stored(ref.id);
      expect(data['wishedYears'], [2025, 2026]);
      expect(data['name'], 'Alice');
    });

    test('mark a document written before wishes', () async {
      final ref = await seed({'name': 'Alice'});

      await repository.markWished('user-1', ref.id, 2026);

      expect((await stored(ref.id))['wishedYears'], [2026]);
    });

    test('remove only the year undone', () async {
      final ref = await seed({
        'name': 'Alice',
        'wishedYears': [2025, 2026],
      });

      await repository.unmarkWished('user-1', ref.id, 2026);

      expect((await stored(ref.id))['wishedYears'], [2025]);
    });
  });

  group('deleteBirthday', () {
    test('deletes a birthday of the account', () async {
      final ref = await seed({'name': 'X'});
      final other = await seed({'name': 'Y'});

      await repository.deleteBirthday('user-1', ref.id);

      expect((await own('user-1').doc(ref.id).get()).exists, isFalse);
      expect((await own('user-1').doc(other.id).get()).exists, isTrue);
    });
    // La propriété du document est vérifiée par les règles Firestore
    // (`firestore.rules`), pas par une lecture préalable côté client.
  });

  group('fetchBirthdays', () {
    test('reads the birthdays of the given uid once', () async {
      await seed({'name': 'Mine'});
      await seed({'name': 'Other'}, uid: 'user-2');

      final fetched = await repository.fetchBirthdays('user-1');

      expect(fetched.map((b) => b.name), ['Mine']);
    });
  });

  group('createBirthdays', () {
    test('stores every draft, without uid', () async {
      await repository.createBirthdays('user-1', [
        draft(name: 'A'),
        draft(name: 'B'),
      ]);

      final docs = (await own('user-1').get()).docs;
      expect(docs.map((d) => d.data()['name']), ['A', 'B']);
      expect(docs.any((d) => d.data().containsKey('uid')), isFalse);
      expect((await old().get()).docs, isEmpty);
    });

    test('splits more than 500 writes into several batches', () async {
      await repository.createBirthdays('user-1', [
        for (var i = 0; i < 501; i++) draft(name: 'P$i'),
      ]);

      expect((await own('user-1').get()).docs, hasLength(501));
    });
  });

  group('deleteAllUserBirthdays', () {
    test('removes every birthday of the uid, on both paths', () async {
      for (var i = 0; i < 3; i++) {
        await seed({'name': 'N$i'});
      }
      await seedOld({'name': 'Old', 'date': at(1990, 1, 1)});
      await seed({'name': 'Keep'}, uid: 'user-2');
      await old().add({
        'uid': 'user-2',
        'name': 'KeepOld',
        'date': at(1990, 1, 1),
      });

      await repository.deleteAllUserBirthdays('user-1');

      expect((await own('user-1').get()).docs, isEmpty);
      expect((await own('user-2').get()).docs, hasLength(1));
      final remaining = await old().get();
      expect(remaining.docs.map((d) => d.data()['uid']), ['user-2']);
    });

    test('erases more than 500 birthdays', () async {
      await repository.createBirthdays('user-1', [
        for (var i = 0; i < 501; i++) draft(name: 'P$i'),
      ]);

      await repository.deleteAllUserBirthdays('user-1');

      expect((await own('user-1').get()).docs, isEmpty);
    });
  });

  group('before M10 (legacy: true)', () {
    Future<Map<String, dynamic>> storedOld(String id) async =>
        (await old().doc(id).get()).data()!;

    test('the stream filters by uid and maps date and yearKnown', () async {
      await seedOld({'name': 'Mine', 'date': at(1990, 5, 10)});
      await old().add({
        'uid': 'user-2',
        'name': 'Other',
        'date': at(1990, 1, 1),
      });

      final birthdays = await repository
          .watchBirthdays('user-1', legacy: true)
          .first;

      expect(birthdays.map((b) => b.name), ['Mine']);
      expect(
        birthdays.single.date,
        const BirthDate(year: 1990, month: 5, day: 10),
      );
    });

    test('an absent yearKnown means a known year, false no year', () async {
      await seedOld({'name': 'Known', 'date': at(1990, 5, 10)});
      await seedOld({
        'name': 'Mamie',
        'date': at(2000, 10, 15),
        'yearKnown': false,
      });
      await seedOld({'name': 'Broken'});

      final birthdays = await repository
          .watchBirthdays('user-1', legacy: true)
          .first;

      expect(birthdays.map((b) => b.name), ['Known', 'Mamie']);
      expect(birthdays.first.date.year, 1990);
      expect(birthdays.last.date, const BirthDate(month: 10, day: 15));
    });

    test('create writes date, yearKnown and uid', () async {
      await repository.createBirthday(
        'user-1',
        'a',
        draft(name: ' Alice '),
        legacy: true,
      );
      await repository.createBirthday(
        'user-1',
        'b',
        draft(date: const BirthDate(month: 2, day: 29)),
        legacy: true,
      );

      expect(await storedOld('a'), {
        'uid': 'user-1',
        'name': 'Alice',
        'surname': 'Wonderland',
        'date': at(1990, 5, 10),
        'yearKnown': true,
        'categories': ['family'],
      });
      final b = await storedOld('b');
      expect(b['date'], at(2000, 2, 29));
      expect(b['yearKnown'], false);
      expect((await firestore.collection('user').get()).docs, isEmpty);
    });

    test('createBirthdays writes the uid on each', () async {
      await repository.createBirthdays('user-1', [
        draft(name: 'A'),
        draft(name: 'B'),
      ], legacy: true);

      final docs = (await old().get()).docs;
      expect(docs.map((d) => d.data()['name']), ['A', 'B']);
      expect(docs.map((d) => d.data()['uid']).toSet(), {'user-1'});
    });

    test('updateBirthday keeps the uid and rewrites yearKnown', () async {
      final ref = await seedOld({
        'name': 'Mamie',
        'date': at(2000, 10, 15),
        'yearKnown': false,
      });

      await repository.updateBirthday('user-1', ref.id, draft(), legacy: true);

      final data = await storedOld(ref.id);
      expect(data['uid'], 'user-1');
      expect(data['date'], at(1990, 5, 10));
      expect(data['yearKnown'], true);
      expect(data.containsKey('day'), isFalse);
    });

    test('the small writes touch birthday/{id}, nothing under user', () async {
      final ref = await seedOld({
        'name': 'Alice',
        'date': at(1990, 5, 10),
        'wishedYears': [2025],
      });
      final gone = await seedOld({'name': 'Gone', 'date': at(1990, 5, 10)});

      await repository.updateReminders('user-1', ref.id, {
        ReminderLead.sameDay,
      }, legacy: true);
      await repository.updateWishMessage(
        'user-1',
        ref.id,
        'Coucou',
        legacy: true,
      );
      await repository.markWished('user-1', ref.id, 2026, legacy: true);
      await repository.unmarkWished('user-1', ref.id, 2025, legacy: true);
      await repository.deleteBirthday('user-1', gone.id, legacy: true);

      final data = await storedOld(ref.id);
      expect(data['reminders'], ['sameDay']);
      expect(data['wishMessage'], 'Coucou');
      expect(data['wishedYears'], [2026]);
      expect((await old().doc(gone.id).get()).exists, isFalse);
      expect((await firestore.collection('user').get()).docs, isEmpty);
    });

    test('fetchBirthdays filters by uid', () async {
      await seedOld({'name': 'Mine', 'date': at(1990, 5, 10)});
      await old().add({
        'uid': 'user-2',
        'name': 'Other',
        'date': at(1990, 1, 1),
      });

      final fetched = await repository.fetchBirthdays('user-1', legacy: true);

      expect(fetched.map((b) => b.name), ['Mine']);
    });

    test('markForTransfer marks only the docs of that uid', () async {
      final mine = await seedOld({'name': 'Mine', 'date': at(1990, 5, 10)});
      final other = await old().add({
        'uid': 'user-2',
        'name': 'Other',
        'date': at(1990, 1, 1),
      });

      final marked = await repository.markForTransfer(
        'user-1',
        'lea@gmail.com',
        legacy: true,
      );

      expect(marked.map((b) => b.id), [mine.id]);
      expect((await storedOld(mine.id))['transferTo'], 'lea@gmail.com');
      expect((await storedOld(other.id)).containsKey('transferTo'), isFalse);
    });
  });

  group('copyLegacyBirthdays', () {
    /// La copie de [uid] jusqu'à l'accusé du serveur ; le nombre copié.
    Future<int> copy(String uid) async {
      final (:copied, :acknowledged) = await repository.copyLegacyBirthdays(
        uid,
      );
      await acknowledged;
      return copied;
    }

    test('copies to the new shape, dropping the old-only fields', () async {
      await old().doc('b1').set({
        'uid': 'user-1',
        'name': 'Léa',
        'surname': 'M',
        'date': at(1990, 5, 10),
        'yearKnown': true,
        'transferTo': 'x@gmail.com',
        'categories': ['g1'],
        'picture': 'AQID',
        'wishedYears': [2025],
        'reminders': ['sameDay'],
        'wishMessage': 'Coucou',
        'extra': 'kept',
      });

      final count = await copy('user-1');

      expect(count, 1);
      expect(await stored('b1'), {
        'name': 'Léa',
        'surname': 'M',
        'day': 10,
        'month': 5,
        'year': 1990,
        'categories': ['g1'],
        'picture': 'AQID',
        'wishedYears': [2025],
        'reminders': ['sameDay'],
        'wishMessage': 'Coucou',
        'extra': 'kept',
      });
    });

    test('leaves the year out when yearKnown is false', () async {
      await old().doc('b1').set({
        'uid': 'user-1',
        'name': 'Mamie',
        'date': at(2000, 10, 15),
        'yearKnown': false,
      });

      await copy('user-1');

      expect(await stored('b1'), {'name': 'Mamie', 'day': 15, 'month': 10});
    });

    test('keeps the year of a document without yearKnown', () async {
      await old().doc('b1').set({
        'uid': 'user-1',
        'name': 'Vieux',
        'date': at(1985, 3, 4),
      });

      await copy('user-1');

      expect((await stored('b1'))['year'], 1985);
    });

    test('skips other users and documents without a date', () async {
      await old().doc('b1').set({
        'uid': 'user-1',
        'name': 'Mine',
        'date': at(1990, 5, 10),
      });
      await old().doc('b2').set({
        'uid': 'user-2',
        'name': 'Other',
        'date': at(1990, 5, 10),
      });
      await old().doc('b3').set({'uid': 'user-1', 'name': 'Broken'});

      final count = await copy('user-1');

      expect(count, 1);
      expect((await own('user-1').get()).docs.map((d) => d.id), ['b1']);
      expect((await own('user-2').get()).docs, isEmpty);
    });

    test('leaves the old documents in place', () async {
      await old().doc('b1').set({
        'uid': 'user-1',
        'name': 'Mine',
        'date': at(1990, 5, 10),
      });

      await copy('user-1');

      final left = await old().doc('b1').get();
      expect(left.exists, isTrue);
      expect(left.data()!['uid'], 'user-1');
    });

    test('never overwrites a document already under the new path', () async {
      await old().doc('b1').set({
        'uid': 'user-1',
        'name': 'Old name',
        'date': at(1990, 5, 10),
      });
      await old().doc('b2').set({
        'uid': 'user-1',
        'name': 'Second',
        'date': at(1990, 5, 10),
      });
      await own('user-1')
          .doc('b1')
          .set({'name': 'New name', 'day': 1, 'month': 1});

      final count = await copy('user-1');

      expect(count, 1);
      expect((await stored('b1'))['name'], 'New name');
      expect((await stored('b2'))['name'], 'Second');
    });

    test('a second run copies nothing', () async {
      await old().doc('b1').set({
        'uid': 'user-1',
        'name': 'Mine',
        'date': at(1990, 5, 10),
      });
      await copy('user-1');
      final first = await stored('b1');

      final count = await copy('user-1');

      expect(count, 0);
      expect(await stored('b1'), first);
      expect((await own('user-1').get()).docs, hasLength(1));
    });

    test('copies more than 500 documents', () async {
      await repository.createBirthdays('user-1', [
        for (var i = 0; i < 501; i++) draft(name: 'P$i'),
      ], legacy: true);

      final count = await copy('user-1');

      expect(count, 501);
      expect((await own('user-1').get()).docs, hasLength(501));
    });
  });

  group('guest move (B5.5)', () {
    /// Une fiche d'invité, à son ancien chemin ou au nouveau.
    Future<void> seedGuest(
      String id, {
      String name = 'Léa',
      bool legacy = false,
    }) => legacy
        ? old().doc(id).set({
            'uid': 'guest',
            'name': name,
            'surname': 'M',
            'date': at(2000, 10, 9),
            'yearKnown': false,
            'categories': ['g1'],
          })
        : own('guest').doc(id).set({
            'name': name,
            'surname': 'M',
            'day': 9,
            'month': 10,
            'categories': ['g1'],
          });

    Birthday guestBirthday(
      String id, {
      String name = 'Léa',
      List<int> wishedYears = const [],
      Uint8List? picture,
      Set<ReminderLead>? reminders,
      String? wishMessage,
      BirthDate date = const BirthDate(month: 10, day: 9),
    }) => Birthday(
      id: id,
      name: name,
      surname: 'M',
      date: date,
      categories: const ['g1'],
      picture: picture,
      wishedYears: wishedYears,
      reminders: reminders,
      wishMessage: wishMessage,
    );

    test('marks only the guest docs of the new path', () async {
      await seedGuest('b1');
      await own('other').doc('b2').set({'name': 'X', 'day': 1, 'month': 1});

      final marked = await repository.markForTransfer('guest', 'lea@gmail.com');

      expect(marked.map((b) => b.id), ['b1']);
      expect(
        (await own('guest').doc('b1').get()).data()?['transferTo'],
        'lea@gmail.com',
      );
      expect(
        (await own('other').doc('b2').get()).data()?.containsKey('transferTo'),
        isFalse,
      );
    });

    test('takes a legacy guest over, whole, then deletes its docs', () async {
      await seedGuest('b1', legacy: true);
      await seedGuest('b2', name: 'Tom', legacy: true);
      await seedGuest('b3', name: 'Gus', legacy: true);

      await repository.takeOver(
        'target',
        guestUid: 'guest',
        guestBirthdays: [
          guestBirthday(
            'b1',
            wishedYears: [2024, 2022],
            picture: Uint8List.fromList([1, 2, 3]),
            reminders: {ReminderLead.sameDay},
            wishMessage: 'Coucou',
          ),
          guestBirthday('b2', name: 'Tom'),
          guestBirthday('b3', name: 'Gus'),
        ],
        moves: {
          'b1': ['t1', 'family'],
        },
        duplicates: ['b2'],
        guestLegacy: true,
      );

      expect(await stored('b1', uid: 'target'), {
        'name': 'Léa',
        'surname': 'M',
        'day': 9,
        'month': 10,
        'categories': ['t1', 'family'],
        'picture': 'AQID',
        'wishedYears': [2022, 2024],
        'reminders': ['sameDay'],
        'wishMessage': 'Coucou',
      });
      expect((await own('target').get()).docs.map((d) => d.id), ['b1']);
      expect((await old().doc('b1').get()).exists, isFalse);
      expect((await old().doc('b2').get()).exists, isFalse);
      // Ni déplacée ni en double : intacte.
      expect((await old().doc('b3').get()).exists, isTrue);
    });

    test('takes a guest already on the new path over', () async {
      await seedGuest('b1');
      await seedGuest('b2', name: 'Tom');

      await repository.takeOver(
        'target',
        guestUid: 'guest',
        guestBirthdays: [
          guestBirthday(
            'b1',
            date: const BirthDate(year: 1999, month: 10, day: 9),
          ),
          guestBirthday('b2', name: 'Tom'),
        ],
        moves: {
          'b1': ['t1'],
        },
        duplicates: ['b2'],
      );

      final data = await stored('b1', uid: 'target');
      expect(data['year'], 1999);
      expect(data['categories'], ['t1']);
      expect(data.containsKey('uid'), isFalse);
      expect(data.containsKey('transferTo'), isFalse);
      expect((await own('guest').get()).docs, isEmpty);
    });

    test('fills the records kept, moved or already the account own', () async {
      await seedGuest('b1');
      await seedGuest('b2', name: 'Tom');
      await own('target').doc('t1').set({
        'name': 'Zoé',
        'surname': '',
        'day': 1,
        'month': 1,
        'wishedYears': [2023],
      });

      await repository.takeOver(
        'target',
        guestUid: 'guest',
        guestBirthdays: [
          guestBirthday('b1', wishedYears: [2020, 2024]),
          guestBirthday('b2', name: 'Tom'),
        ],
        moves: {'b1': <String>[]},
        duplicates: ['b2'],
        fills: {
          'b1': BirthdayFill(
            picture: Uint8List.fromList([1, 2, 3]),
            wishedYears: const [2022, 2024],
            reminders: const {ReminderLead.sameDay, ReminderLead.monthBefore},
            wishMessage: 'Joyeux anniversaire !',
          ),
          't1': const BirthdayFill(
            wishedYears: [2024],
            reminders: {ReminderLead.sameDay, ReminderLead.monthBefore},
            wishMessage: 'Joyeux anniversaire !',
          ),
        },
      );

      final b1 = await stored('b1', uid: 'target');
      expect(b1['picture'], 'AQID');
      expect(b1['wishedYears'], [2020, 2022, 2024]);
      expect(b1['reminders'], ['monthBefore', 'sameDay']);
      expect(b1['wishMessage'], 'Joyeux anniversaire !');
      final t1 = await stored('t1', uid: 'target');
      expect(t1['name'], 'Zoé');
      expect(t1['wishedYears'], [2023, 2024]);
      // Dans l'ordre des rappels, comme `updateReminders`.
      expect(t1['reminders'], ['monthBefore', 'sameDay']);
      expect(t1['wishMessage'], 'Joyeux anniversaire !');
      expect(t1.containsKey('picture'), isFalse);
    });

    test('ignores a move whose id is not among the guest birthdays', () async {
      await seedGuest('b1');
      await seedGuest('b9', name: 'Ghost');

      await repository.takeOver(
        'target',
        guestUid: 'guest',
        guestBirthdays: [guestBirthday('b1')],
        moves: {
          'b1': ['t1'],
          'b9': ['t1'],
        },
        duplicates: const [],
      );

      expect((await own('target').get()).docs.map((d) => d.id), ['b1']);
      expect((await own('guest').doc('b9').get()).exists, isTrue);
      expect((await own('guest').doc('b1').get()).exists, isFalse);
    });

    test('deletes nothing when the copies fail', () async {
      await seedGuest('b1');
      await seedGuest('b2', name: 'Tom');
      whenCalling(Invocation.method(#set, null))
          .on(own('target').doc('b1'))
          .thenThrow(
            FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
          );

      await expectLater(
        repository.takeOver(
          'target',
          guestUid: 'guest',
          guestBirthdays: [
            guestBirthday('b1'),
            guestBirthday('b2', name: 'Tom'),
          ],
          moves: {
            'b1': ['t1'],
          },
          duplicates: ['b2'],
        ),
        throwsA(isA<FirebaseException>()),
      );

      expect((await own('guest').get()).docs, hasLength(2));
    });
  });
}
