import 'dart:async';

import 'package:an_ki/features/birthday/data/birthday_repository.dart';
import 'package:an_ki/features/birthday/providers/birthday_migration.dart';
import 'package:an_ki/features/user/domain/user_profile.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

/// Anniversaires dont la copie échoue : le serveur ne répond pas.
class _FailingCopy extends BirthdayRepository {
  _FailingCopy(FakeFirebaseFirestore firestore) : super(firestore: firestore);

  @override
  Future<({int copied, Future<void> acknowledged})> copyLegacyBirthdays(
    String uid,
  ) async =>
      throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
}

/// Anniversaires dont la copie attend [release] : un passage en cours.
class _HeldCopy extends BirthdayRepository {
  _HeldCopy(FakeFirebaseFirestore firestore) : super(firestore: firestore);

  final release = Completer<void>();
  var started = false;

  @override
  Future<({int copied, Future<void> acknowledged})> copyLegacyBirthdays(
    String uid,
  ) async {
    started = true;
    await release.future;
    return super.copyLegacyBirthdays(uid);
  }
}

/// Copie écrite dans le cache, jamais accusée : le réseau coupé juste après
/// les lectures.
class _UnacknowledgedCopy extends BirthdayRepository {
  _UnacknowledgedCopy(FakeFirebaseFirestore firestore)
    : super(firestore: firestore);

  @override
  Future<({int copied, Future<void> acknowledged})> copyLegacyBirthdays(
    String uid,
  ) async => (copied: 2, acknowledged: Completer<void>().future);
}

const _unmarked = UserProfile(id: 'u1', name: '', surname: '');
const _marked = UserProfile(
  id: 'u1',
  name: '',
  surname: '',
  migrations: {'m10'},
);

void main() {
  late FakeFirebaseFirestore db;

  Future<void> seedLegacy(String id, String uid, String name) =>
      db.collection('birthday').doc(id).set({
        'uid': uid,
        'name': name,
        'surname': '',
        'date': Timestamp.fromDate(DateTime(1990, 3, 12)),
        'yearKnown': true,
        'categories': <String>[],
      });

  Future<List<String>> ownIds(String uid) async => [
    for (final doc
        in (await db.collection('user').doc(uid).collection('birthdays').get())
            .docs)
      doc.id,
  ];

  late BirthdayMigrationPasses passes;

  BirthdayMigration makeMigration(
    RecordingUserRepository users, {
    BirthdayRepository? birthdays,
  }) => BirthdayMigration(
    birthdays: birthdays ?? BirthdayRepository(firestore: db),
    users: users,
    passes: passes,
  );

  setUp(() async {
    db = FakeFirebaseFirestore();
    passes = BirthdayMigrationPasses();
    await seedLegacy('b1', 'u1', 'Léa');
    await seedLegacy('b2', 'u1', 'Tom');
    await seedLegacy('x1', 'other', 'Autre');
  });

  test('copies the old documents then records the marker', () async {
    final users = RecordingUserRepository(stored: _unmarked);

    await makeMigration(users).run('u1');

    expect(await ownIds('u1'), unorderedEquals(['b1', 'b2']));
    final lea =
        (await db
                .collection('user')
                .doc('u1')
                .collection('birthdays')
                .doc('b1')
                .get())
            .data();
    expect(lea?['year'], 1990);
    expect(lea?.containsKey('uid'), isFalse);
    expect(await ownIds('other'), isEmpty);
    expect(users.recordedMigrations, [perUserBirthdaysMigration]);
    expect(users.stored?.migrations, {'m10'});
  });

  test('does nothing for an account already marked', () async {
    final users = RecordingUserRepository(stored: _marked);

    await makeMigration(users).run('u1');

    expect(await ownIds('u1'), isEmpty);
    expect(users.recordedMigrations, isEmpty);
    expect(users.updated, isEmpty);
  });

  test('copies without a marker when there is no profile, and creates '
      'none', () async {
    final users = RecordingUserRepository();

    await makeMigration(users).run('u1');

    expect(await ownIds('u1'), unorderedEquals(['b1', 'b2']));
    expect(users.recordedMigrations, isEmpty);
    expect(users.created, isEmpty);
    expect(users.stored, isNull);
  });

  test('two concurrent runs share one pass', () async {
    final users = RecordingUserRepository(stored: _unmarked);
    final migration = makeMigration(users);

    await Future.wait([migration.run('u1'), migration.run('u1')]);

    expect(users.fetchedUids, ['u1']);
    expect(users.recordedMigrations, [perUserBirthdaysMigration]);
  });

  test('a failed copy surfaces its error and records no marker', () async {
    final users = RecordingUserRepository(stored: _unmarked);
    final migration = makeMigration(users, birthdays: _FailingCopy(db));

    await expectLater(migration.run('u1'), throwsA(isA<FirebaseException>()));

    expect(users.recordedMigrations, isEmpty);
    expect(await ownIds('u1'), isEmpty);
  });

  test('a run after completion checks the profile again', () async {
    final users = RecordingUserRepository(stored: _unmarked);
    final migration = makeMigration(users);

    await migration.run('u1');
    await migration.run('u1');

    expect(users.fetchedUids, ['u1', 'u1']);
    // Le second passage voit le marqueur : rien n'est noté deux fois.
    expect(users.recordedMigrations, [perUserBirthdaysMigration]);
  });

  test('a failed pass leaves the next run free to try again', () async {
    final users = RecordingUserRepository(stored: _unmarked);
    final failing = makeMigration(users, birthdays: _FailingCopy(db));
    await expectLater(failing.run('u1'), throwsA(isA<FirebaseException>()));

    await failing.run('u1').then((_) {}, onError: (Object _) {});

    expect(users.fetchedUids, ['u1', 'u1']);
  });

  test('a profile created during the copy gets the marker', () async {
    final users = RecordingUserRepository();
    final birthdays = _HeldCopy(db);
    final migration = makeMigration(users, birthdays: birthdays);

    final pass = migration.run('u1');
    await pumpEventQueue();
    expect(birthdays.started, isTrue);
    // Le compte qu'ouvre une reprise d'invité : l'app crée son profil
    // pendant la copie.
    await users.createUser(_unmarked);
    birthdays.release.complete();
    await pass;

    expect(users.recordedMigrations, [perUserBirthdaysMigration]);
    expect(await ownIds('u1'), unorderedEquals(['b1', 'b2']));
  });

  test('switches once the copy is in the cache, before the server '
      'acknowledges it', () async {
    final users = RecordingUserRepository(stored: _unmarked);
    final migration = makeMigration(users, birthdays: _UnacknowledgedCopy(db));
    unawaited(migration.run('u1'));

    // Hors ligne, une écriture ne repart pas à l'ancien chemin, où elle
    // serait perdue au retour du réseau.
    expect(await passes.legacyFor('u1', Future.value(true)), isFalse);
    expect(users.recordedMigrations, [perUserBirthdaysMigration]);
  });

  test('without a profile, switches only once the marker found one', () async {
    final users = RecordingUserRepository();
    final migration = makeMigration(users);

    expect(await migration.run('u1'), isFalse);
    expect(await passes.legacyFor('u1', Future.value(true)), isTrue);

    await users.createUser(_unmarked);
    expect(await migration.run('u1'), isTrue);
    expect(await passes.legacyFor('u1', Future.value(true)), isFalse);
  });

  group('legacyFor, the path of a write', () {
    test('is the one the app reads when no pass runs', () async {
      expect(await passes.legacyFor('u1', Future.value(true)), isTrue);
      expect(await passes.legacyFor('u1', Future.value(false)), isFalse);
    });

    test('waits for a running pass, then is the new path', () async {
      final users = RecordingUserRepository(stored: _unmarked);
      final birthdays = _HeldCopy(db);
      final migration = makeMigration(users, birthdays: birthdays);
      final pass = migration.run('u1');

      var decided = false;
      final legacy = passes
          .legacyFor('u1', Future.value(true))
          .whenComplete(() => decided = true);
      await pumpEventQueue();
      // Pas avant la fin de la copie : elle aurait été lue sans elle.
      expect(decided, isFalse);
      birthdays.release.complete();
      await pass;

      expect(await legacy, isFalse);
    });

    test(
      'is the new path when another device already moved the account',
      () async {
        final migration = makeMigration(
          RecordingUserRepository(stored: _marked),
        );
        final pass = migration.run('u1');

        // Le cache de ce téléphone ne le sait pas encore.
        expect(await passes.legacyFor('u1', Future.value(true)), isFalse);
        await pass;
      },
    );

    test('stays the old path when the pass fails', () async {
      final migration = makeMigration(
        RecordingUserRepository(stored: _unmarked),
        birthdays: _FailingCopy(db),
      );
      final pass = migration.run('u1').then((_) {}, onError: (Object _) {});

      expect(await passes.legacyFor('u1', Future.value(true)), isTrue);
      await pass;
    });

    test('stays the old path when the copy reads outlast the wait', () async {
      passes = BirthdayMigrationPasses(
        writeWait: const Duration(milliseconds: 10),
      );
      final held = _HeldCopy(db);
      final migration = makeMigration(
        RecordingUserRepository(stored: _unmarked),
        birthdays: held,
      );
      final pass = migration.run('u1');

      expect(await passes.legacyFor('u1', Future.value(true)), isTrue);
      held.release.complete();
      await pass;
    });

    test('stays the old path for an account without a profile', () async {
      final migration = makeMigration(RecordingUserRepository());
      final pass = migration.run('u1');

      expect(await passes.legacyFor('u1', Future.value(true)), isTrue);
      await pass;
    });
  });

  test('settle waits for a running pass, and never fails', () async {
    final held = _HeldCopy(db);
    final migration = makeMigration(
      RecordingUserRepository(stored: _unmarked),
      birthdays: held,
    );
    final pass = migration.run('u1');
    var settled = false;
    final settle = passes.settle('u1').whenComplete(() => settled = true);
    await pumpEventQueue();
    expect(settled, isFalse);
    held.release.complete();
    await pass;
    await settle;
    expect(settled, isTrue);

    final failing = makeMigration(
      RecordingUserRepository(stored: _unmarked),
      birthdays: _FailingCopy(db),
    );
    final failed = failing.run('u1').then((_) {}, onError: (Object _) {});
    await passes.settle('u1');
    await failed;
    // Rien en cours : rend la main tout de suite.
    await passes.settle('u2');
  });
}
