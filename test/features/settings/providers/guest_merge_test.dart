import 'dart:async';

import 'package:an_ki/app/modules/module_data_hooks.dart';
import 'package:an_ki/core/providers/firebase_providers.dart';
import 'package:an_ki/core/services/biometric_service.dart';
import 'package:an_ki/features/auth/data/auth_repository.dart';
import 'package:an_ki/features/auth/domain/auth_failure.dart';
import 'package:an_ki/features/birthday/data/birthday_repository.dart';
import 'package:an_ki/features/birthday/data/contact_link_repository.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/domain/birthday_category.dart';
import 'package:an_ki/features/birthday/domain/contact_link.dart';
import 'package:an_ki/features/birthday/domain/contact_link_failure.dart';
import 'package:an_ki/features/birthday/domain/guest_merge_plan.dart';
import 'package:an_ki/features/birthday/providers/birthday_migration.dart';
import 'package:an_ki/features/birthday/providers/contact_links.dart';
import 'package:an_ki/features/user/data/user_repository.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/domain/shelf_takeover.dart';
import 'package:an_ki/features/settings/domain/guest_merge_failure.dart';
import 'package:an_ki/features/settings/providers/guest_merge.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../support/fake_providers.dart';

const _guest = 'guest';
const _target = FakeAuthRepository.googleUid;

/// Anniversaires dont la lecture serveur échoue avec [error] : hors ligne.
class _UnreachableBirthdays extends BirthdayRepository {
  _UnreachableBirthdays(FakeFirebaseFirestore firestore, this.error)
    : super(firestore: firestore);

  final Exception error;

  @override
  Future<List<Birthday>> markForTransfer(
    String uid,
    String email, {
    bool legacy = false,
  }) async => throw error;
}

/// Anniversaires dont la reprise échoue, après la connexion.
class _FailingTakeOver extends BirthdayRepository {
  _FailingTakeOver(FakeFirebaseFirestore firestore)
    : super(firestore: firestore);

  @override
  Future<void> takeOver(
    String uid, {
    required String guestUid,
    required List<Birthday> guestBirthdays,
    required Map<String, List<String>> moves,
    required Iterable<String> duplicates,
    Map<String, BirthdayFill> fills = const {},
    bool guestLegacy = false,
  }) async => throw FirebaseException(
    plugin: 'cloud_firestore',
    code: 'permission-denied',
  );
}

/// Livres dont les marques échouent avec [error], ou n'arrivent jamais sans
/// erreur : avant la connexion. [takeOverError] : leur reprise échoue, après.
class _FragileBooks extends BookshelfRepository {
  _FragileBooks(
    FakeFirebaseFirestore firestore, {
    this.error,
    this.neverMarks = false,
    this.takeOverError,
  }) : super(firestore: firestore);

  final Exception? error;
  final bool neverMarks;
  final Exception? takeOverError;

  @override
  Future<MarkedShelf> markForTransfer(String uid, String email) {
    if (error case final error?) throw error;
    if (neverMarks) return Completer<MarkedShelf>().future;
    return super.markForTransfer(uid, email);
  }

  @override
  Future<void> takeOver(String targetUid, ShelfTakeOverPlan plan) {
    if (takeOverError case final error?) throw error;
    return super.takeOver(targetUid, plan);
  }
}

/// Dépôt réel dont la reprise des anniversaires échoue.
class _FailingTakeOverBirthdays extends BirthdayRepository {
  _FailingTakeOverBirthdays(FakeFirebaseFirestore db) : super(firestore: db);

  @override
  Future<void> takeOver(
    String targetUid, {
    required String guestUid,
    required List<Birthday> guestBirthdays,
    required Map<String, List<String>> moves,
    required Iterable<String> duplicates,
    Map<String, BirthdayFill> fills = const {},
    bool guestLegacy = false,
  }) async => throw Exception('takeOver failed');
}

/// Profils dont le marqueur M10 de l'invité attend [release] : son passage,
/// lancé à l'ouverture de session, a copié ses fiches, le serveur ne sait
/// pas encore qu'il a basculé.
class _HeldGuestMarker extends UserRepository {
  _HeldGuestMarker(FakeFirebaseFirestore firestore, this.guest)
    : super(firestore: firestore);

  final String guest;
  final release = Completer<void>();

  @override
  Future<bool> recordMigration(String uid, String migration) async {
    if (uid == guest) await release.future;
    return super.recordMigration(uid, migration);
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late FakeAuthRepository auth;
  late FakeContactLinkRepository links;

  CollectionReference<Map<String, dynamic>> groupsOf(String uid) =>
      db.collection('user').doc(uid).collection('categories');

  Future<void> seedBirthday(
    String id,
    String uid,
    String name, {
    int month = 10,
    int day = 9,
    List<String> categories = const [],
  }) => db.collection('birthday').doc(id).set({
    'uid': uid,
    'name': name,
    'surname': '',
    'date': Timestamp.fromDate(DateTime(2000, month, day)),
    'yearKnown': false,
    'categories': categories,
  });

  Future<Map<String, dynamic>?> birthday(String id) async =>
      (await db.collection('birthday').doc(id).get()).data();

  /// Une fiche au nouveau chemin de [uid] (M10), sans `uid` ni `date`.
  Future<Map<String, dynamic>?> own(String uid, String id) async =>
      (await db
              .collection('user')
              .doc(uid)
              .collection('birthdays')
              .doc(id)
              .get())
          .data();

  /// Une fiche au format M10 sous `user/{uid}/birthdays`.
  Future<void> seedOwn(
    String uid,
    String id,
    String name, {
    int month = 10,
    int day = 9,
    List<String> categories = const [],
  }) => db.collection('user').doc(uid).collection('birthdays').doc(id).set({
    'name': name,
    'surname': '',
    'day': day,
    'month': month,
    'categories': categories,
  });

  /// Une série de l'étagère de [uid] (module Livres).
  Future<Map<String, dynamic>?> series(String uid, String id) async =>
      (await db
              .collection('user')
              .doc(uid)
              .collection('bookSeries')
              .doc(id)
              .get())
          .data();

  /// [wired] : `app/` fournit les reprises des modules, comme dans `main()`.
  ProviderContainer makeContainer({
    BirthdayRepository? birthdays,
    BookshelfRepository? books,
    UserRepository? users,
    bool wired = true,
  }) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        if (wired) ...moduleDataHooks,
        firestoreProvider.overrideWithValue(db),
        authRepositoryProvider.overrideWithValue(auth),
        biometricServiceProvider.overrideWithValue(FakeBiometricService()),
        contactLinkRepositoryProvider.overrideWithValue(links),
        if (birthdays != null)
          birthdayRepositoryProvider.overrideWithValue(birthdays),
        if (books != null) bookshelfRepositoryProvider.overrideWithValue(books),
        if (users != null) userRepositoryProvider.overrideWithValue(users),
      ],
    );
    container.listen(guestMergeProvider, (_, _) {});
    return container;
  }

  setUp(() async {
    db = FakeFirebaseFirestore();
    auth = FakeAuthRepository(user: MockUser(uid: _guest, isAnonymous: true));
    links = FakeContactLinkRepository();
    // Invité : Léa (déjà dans le compte), Tom, ses groupes, une série, son
    // profil. Compte Google : Léa et son groupe « escalade ».
    await seedBirthday('b1', _guest, 'Léa', categories: ['g1']);
    await seedBirthday(
      'b2',
      _guest,
      'Tom',
      month: 2,
      day: 1,
      categories: ['g1', 'g2', 'family'],
    );
    await groupsOf(_guest).doc('g1').set({'name': 'Escalade', 'icon': 1});
    await groupsOf(_guest).doc('g2').set({'name': 'Voisins', 'icon': 2});
    await db
        .collection('user')
        .doc(_guest)
        .collection('bookSeries')
        .doc('s1')
        .set({
          'name': 'Dune',
          'keys': ['dune'],
        });
    // Idées cadeaux : une pour Léa (doublon de t1), une pour Tom.
    for (final (id, person) in [('i1', 'b1'), ('i2', 'b2')]) {
      await db.collection('user').doc(_guest).collection('ideas').doc(id).set({
        'personId': person,
        'title': id,
      });
    }
    await db.collection('user').doc(_guest).set({'name': ''});
    await seedBirthday('t1', _target, 'lea');
    await groupsOf(_target).doc('tg').set({'name': 'escalade', 'icon': 3});
  });

  test('opens the Google account with the guest data, without duplicates '
      'nor orphans', () async {
    final container = makeContainer();

    final plan = await container.read(guestMergeProvider.notifier).merge();

    expect(plan?.moves, {
      'b2': ['tg', 'g2', 'family'],
    });
    expect(plan?.duplicates, ['b1']);
    expect(plan?.newGroups, [
      const BirthdayCategory(id: 'g2', name: 'Voisins', icon: 2),
    ]);
    expect(auth.currentUser?.uid, _target);
    expect(container.read(guestMergeProvider), isA<AsyncData<void>>());

    // Tom est au compte, sans marque ; Léa n'est pas doublée.
    final tom = await own(_target, 'b2');
    expect(tom?['name'], 'Tom');
    expect(tom?['day'], 1);
    expect(tom?['month'], 2);
    expect(tom?.containsKey('uid'), isFalse);
    expect(tom?['categories'], ['tg', 'g2', 'family']);
    expect(tom?.containsKey('transferTo'), isFalse);
    expect(await own(_target, 'b1'), isNull);
    // Les anciens documents de l'invité (déplacés et doublons) sont partis.
    expect(await birthday('b2'), isNull);
    expect(await birthday('b1'), isNull);
    // La fiche du compte, copiée au nouveau chemin ; faute de profil, la
    // migration n'est pas notée et n'en crée pas.
    final lea = await own(_target, 't1');
    expect(lea?['name'], 'lea');
    expect(lea?.containsKey('uid'), isFalse);
    expect((await db.collection('user').doc(_target).get()).exists, isFalse);
    // Groupes : « Voisins » recréé chez le compte, rien chez l'invité.
    expect(
      (await groupsOf(_target).get()).docs.map((doc) => doc.id),
      unorderedEquals(['g2', 'tg']),
    );
    expect((await groupsOf(_guest).get()).docs, isEmpty);
    // Livres : la série passe au compte et quitte l'invité.
    expect(await series(_target, 's1'), isNotNull);
    expect(await series(_guest, 's1'), isNull);
    // Idées : chacune suit sa personne, celle de Léa la fiche gardée.
    final ideas = await db
        .collection('user')
        .doc(_target)
        .collection('ideas')
        .get();
    expect(
      {for (final doc in ideas.docs) doc.id: doc.data()['personId']},
      {'i1': 't1', 'i2': 'b2'},
    );
    expect(
      (await db.collection('user').doc(_guest).collection('ideas').get()).docs,
      isEmpty,
    );
    // Profil d'invité effacé.
    expect((await db.collection('user').doc(_guest).get()).exists, isFalse);
  });

  test('gives the record kept what its guest duplicate had and it lacked '
      '(ux D29)', () async {
    // Léa invitée : photo, années souhaitées, rappels et message ; celle
    // du compte a déjà 2025 souhaité et rien d'autre.
    await db.collection('birthday').doc('b1').update({
      'picture': 'AQID',
      'wishedYears': [2024, 2025],
      'reminders': ['weekBefore', 'sameDay'],
      'wishMessage': 'Bon anniversaire Léa !',
    });
    await db.collection('birthday').doc('t1').update({
      'wishedYears': [2025],
    });

    final plan = await makeContainer()
        .read(guestMergeProvider.notifier)
        .merge();

    expect(plan?.fills.keys, ['t1']);
    final lea = await own(_target, 't1');
    expect(lea?.containsKey('uid'), isFalse);
    expect(lea?['picture'], 'AQID');
    expect(lea?['wishedYears'], unorderedEquals([2024, 2025]));
    expect(lea?['reminders'], ['weekBefore', 'sameDay']);
    expect(lea?['wishMessage'], 'Bon anniversaire Léa !');
    expect(await birthday('b1'), isNull);
  });

  group('M10 birthdays path', () {
    test('waits for a guest pass under way, then takes its records from the '
        'new path', () async {
      final users = _HeldGuestMarker(db, _guest);
      final container = makeContainer(users: users);
      final pass = container.read(birthdayMigrationProvider).run(_guest);
      final guestOwn = db
          .collection('user')
          .doc(_guest)
          .collection('birthdays');
      // Le passage a copié les fiches de l'invité ; son marqueur est en route.
      for (var i = 0; (await guestOwn.get()).docs.isEmpty; i++) {
        expect(i, lessThan(100), reason: 'the copy never ran');
        await pumpEventQueue();
      }

      final merge = container.read(guestMergeProvider.notifier).merge();
      // De quoi marquer et reprendre les fiches, si la reprise n'attendait
      // pas le passage.
      await pumpEventQueue(times: 1000);
      users.release.complete();
      await pass;
      final plan = await merge;

      expect(plan?.moves.keys, ['b2']);
      expect((await own(_target, 'b2'))?['name'], 'Tom');
      // Marquées à l'ancien chemin pendant le passage, les fiches copiées au
      // nouveau seraient restées orphelines sous l'invité.
      expect((await guestOwn.get()).docs, isEmpty);
    });

    test('a guest already migrated gives its new-path records', () async {
      await db.collection('birthday').doc('b1').delete();
      await db.collection('birthday').doc('b2').delete();
      await db.collection('user').doc(_guest).set({
        'name': '',
        'migrations': ['m10'],
      });
      await seedOwn(_guest, 'b1', 'Léa', categories: ['g1']);
      await seedOwn(
        _guest,
        'b2',
        'Tom',
        month: 2,
        day: 1,
        categories: ['g1', 'g2', 'family'],
      );

      final plan = await makeContainer()
          .read(guestMergeProvider.notifier)
          .merge();

      expect(plan?.moves.keys, ['b2']);
      expect(plan?.duplicates, ['b1']);
      final tom = await own(_target, 'b2');
      expect(tom?['name'], 'Tom');
      expect(tom?['categories'], ['tg', 'g2', 'family']);
      expect(tom?.containsKey('transferTo'), isFalse);
      expect(await own(_target, 'b1'), isNull);
      // Rien ne reste au nouveau chemin de l'invité.
      expect(
        (await db.collection('user').doc(_guest).collection('birthdays').get())
            .docs,
        isEmpty,
      );
    });

    test('a target without the marker is migrated, then noted', () async {
      await db.collection('user').doc(_target).set({'name': 'Léa'});

      await makeContainer().read(guestMergeProvider.notifier).merge();

      final profile = await db.collection('user').doc(_target).get();
      expect(profile.data()?['migrations'], ['m10']);
      expect((await own(_target, 't1'))?['name'], 'lea');
      expect((await own(_target, 'b2'))?['name'], 'Tom');
    });

    test('a target already migrated copies nothing from the old '
        'collection and detects its duplicates', () async {
      await db.collection('user').doc(_target).set({
        'name': 'Léa',
        'migrations': ['m10'],
      });
      await seedOwn(_target, 't1', 'lea');
      // Resté à l'ancien chemin, il ne doit pas être recopié.
      await seedBirthday('t2', _target, 'Ancien');

      final plan = await makeContainer()
          .read(guestMergeProvider.notifier)
          .merge();

      expect(plan?.duplicates, ['b1']);
      expect(plan?.moves.keys, ['b2']);
      expect(await own(_target, 'b1'), isNull);
      expect(await birthday('b1'), isNull);
      expect(await own(_target, 't2'), isNull);
      expect((await own(_target, 'b2'))?['name'], 'Tom');
      expect(
        (await db.collection('user').doc(_target).get()).data()?['migrations'],
        ['m10'],
      );
    });
  });

  group('contact links on this phone', () {
    const leaGuest = ContactLink(number: '0611111111', contactName: 'Léa');
    const leaTarget = ContactLink(number: '0699999999', contactName: 'Léa M');
    const tom = ContactLink(number: '0622222222', contactName: 'Tom');

    test('follow their record, the duplicate to the record kept', () async {
      links.links[_guest] = {'b1': leaGuest, 'b2': tom};
      final container = makeContainer();
      container.listen(contactLinksProvider, (_, _) {});

      await container.read(guestMergeProvider.notifier).merge();

      // Léa (b1) est un doublon de t1 : sa liaison y passe ; Tom garde b2.
      expect(links.links[_target], {'t1': leaGuest, 'b2': tom});
      expect(links.links[_guest], isNull);
      // Relues pour le compte ouvert, une fois la session passée à lui.
      await pumpEventQueue();
      expect(await container.read(contactLinksProvider.future), {
        't1': leaGuest,
        'b2': tom,
      });
    });

    test('are moved even when the birthdays move stops halfway', () async {
      links.links[_guest] = {'b2': tom};
      final container = makeContainer(birthdays: _FailingTakeOverBirthdays(db));

      await container.read(guestMergeProvider.notifier).merge();

      expect(
        container.read(guestMergeProvider).error,
        GuestMergeFailure.incomplete,
      );
      expect(links.links[_target], {'b2': tom});
    });

    test('never replace a link the account already has', () async {
      links.links[_guest] = {'b1': leaGuest};
      links.links[_target] = {'t1': leaTarget};

      await makeContainer().read(guestMergeProvider.notifier).merge();

      expect(links.links[_target], {'t1': leaTarget});
    });

    // Lue vide, la liste du compte aurait été écrasée par celle de l'invité.
    test('an unreadable account list is never written over', () async {
      links.links[_guest] = {'b2': tom};
      links.links[_target] = {'t1': leaTarget};
      links.unreadable.add(_target);

      await makeContainer().read(guestMergeProvider.notifier).merge();

      expect(links.writes, 0);
      expect(links.links[_target], {'t1': leaTarget});
      expect(links.links[_guest], {'b2': tom});
    });

    test('a storage failure leaves them, the move goes on', () async {
      links.links[_guest] = {'b2': tom};
      links.failure = ContactLinkFailure.storageFailed;
      final container = makeContainer();

      final plan = await container.read(guestMergeProvider.notifier).merge();

      expect(plan, isNotNull);
      expect(container.read(guestMergeProvider), isA<AsyncData<void>>());
      expect(links.links[_guest], {'b2': tom});
    });
  });

  test('marks the guest data before signing in', () async {
    final marks = <String?>[];
    auth = _MarkWatchingAuth(
      onPrepared: () async =>
          marks.add((await birthday('b2'))?['transferTo'] as String?),
    );

    await makeContainer().read(guestMergeProvider.notifier).merge();

    expect(marks, [FakeAuthRepository.googleEmail]);
  });

  test('a guest without a profile moves all the same', () async {
    await db.collection('user').doc(_guest).delete();
    final container = makeContainer();

    expect(
      await container.read(guestMergeProvider.notifier).merge(),
      isNotNull,
    );

    expect(container.read(guestMergeProvider), isA<AsyncData<void>>());
    expect((await own(_target, 'b2'))?['name'], 'Tom');
  });

  test('ignores a second tap while it runs', () async {
    final container = makeContainer();
    final guestMerge = container.read(guestMergeProvider.notifier);

    final first = guestMerge.merge();
    expect(await guestMerge.merge(), isNull);

    expect(await first, isNotNull);
    expect(
      auth.calls.where((call) => call == 'signInWithGoogleAccount'),
      hasLength(1),
    );
  });

  test('does nothing without a session', () async {
    auth = FakeAuthRepository();
    final container = makeContainer();

    expect(await container.read(guestMergeProvider.notifier).merge(), isNull);

    expect(auth.calls, isEmpty);
    expect((await birthday('b2'))?.containsKey('transferTo'), isFalse);
  });

  test('a closed Google picker changes nothing', () async {
    auth.googleAccountFailure = const GoogleSignInException(
      code: GoogleSignInExceptionCode.canceled,
    );
    final container = makeContainer();

    expect(await container.read(guestMergeProvider.notifier).merge(), isNull);

    expect(container.read(guestMergeProvider), isA<AsyncData<void>>());
    expect(auth.currentUser?.uid, _guest);
    expect((await birthday('b2'))?.containsKey('transferTo'), isFalse);
  });

  test('reports a refused sign-in as such', () async {
    auth.googleAccountFailure = AuthFailure.network;
    final container = makeContainer();

    expect(await container.read(guestMergeProvider.notifier).merge(), isNull);

    expect(container.read(guestMergeProvider).error, AuthFailure.network);
  });

  for (final (name, error) in [
    (
      'an unreachable server',
      FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
    ),
    ('marks that never arrive', TimeoutException('marks')),
  ]) {
    test('offline ($name): the guest stays a guest', () async {
      final container = makeContainer(
        birthdays: _UnreachableBirthdays(db, error),
      );

      expect(await container.read(guestMergeProvider.notifier).merge(), isNull);

      expect(
        container.read(guestMergeProvider).error,
        GuestMergeFailure.offline,
      );
      expect(auth.currentUser?.uid, _guest);
      expect(auth.calls, isNot(contains('signOutFirebase')));
    });
  }

  test('another failure before signing in keeps the guest too', () async {
    final container = makeContainer(
      birthdays: _UnreachableBirthdays(
        db,
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      ),
    );

    await container.read(guestMergeProvider.notifier).merge();

    expect(container.read(guestMergeProvider).error, GuestMergeFailure.failed);
    expect(auth.currentUser?.uid, _guest);
  });

  test(
    'says when the account opened but the birthdays did not follow',
    () async {
      final container = makeContainer(birthdays: _FailingTakeOver(db));

      expect(await container.read(guestMergeProvider.notifier).merge(), isNull);

      expect(
        container.read(guestMergeProvider).error,
        GuestMergeFailure.incomplete,
      );
      expect(auth.currentUser?.uid, _target);
    },
  );

  test(
    'without the module transfers, marks nothing and keeps the guest',
    () async {
      final container = makeContainer(wired: false);

      expect(await container.read(guestMergeProvider.notifier).merge(), isNull);

      expect(
        container.read(guestMergeProvider).error,
        GuestMergeFailure.failed,
      );
      expect(auth.calls, isEmpty);
      expect((await birthday('b2'))?.containsKey('transferTo'), isFalse);
    },
  );

  group('books', () {
    test('are marked before signing in', () async {
      final marks = <String?>[];
      auth = _MarkWatchingAuth(
        onPrepared: () async =>
            marks.add((await series(_guest, 's1'))?['transferTo'] as String?),
      );

      await makeContainer().read(guestMergeProvider.notifier).merge();

      expect(marks, [FakeAuthRepository.googleEmail]);
    });

    test('offline, the guest stays a guest', () async {
      final container = makeContainer(
        books: _FragileBooks(
          db,
          error: FirebaseException(
            plugin: 'cloud_firestore',
            code: 'unavailable',
          ),
        ),
      );

      expect(await container.read(guestMergeProvider.notifier).merge(), isNull);

      expect(
        container.read(guestMergeProvider).error,
        GuestMergeFailure.offline,
      );
      expect(auth.currentUser?.uid, _guest);
      expect(await series(_guest, 's1'), isNotNull);
      expect(await series(_target, 's1'), isNull);
    });

    testWidgets('marks that never arrive: the guest stays a guest', (
      tester,
    ) async {
      final container = makeContainer(
        books: _FragileBooks(db, neverMarks: true),
      );

      final merged = container.read(guestMergeProvider.notifier).merge();
      // Les marques des livres comptent dans le délai de toutes les marques.
      await tester.pump(GuestMerge.markTimeout + const Duration(seconds: 1));

      expect(await merged, isNull);
      expect(
        container.read(guestMergeProvider).error,
        GuestMergeFailure.offline,
      );
      expect(auth.currentUser?.uid, _guest);
    });

    test('that do not follow make the move incomplete', () async {
      final container = makeContainer(
        books: _FragileBooks(
          db,
          takeOverError: FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        ),
      );

      expect(await container.read(guestMergeProvider.notifier).merge(), isNull);

      expect(
        container.read(guestMergeProvider).error,
        GuestMergeFailure.incomplete,
      );
      expect(auth.currentUser?.uid, _target);
      // Les anniversaires sont passés avant, le profil d'invité reste.
      expect((await own(_target, 'b2'))?['name'], 'Tom');
      expect((await db.collection('user').doc(_guest).get()).exists, isTrue);
    });
  });

  group('modules', () {
    Future<Map<String, dynamic>?> targetModules() async =>
        (await db.collection('user').doc(_target).get()).data()?['modules']
            as Map<String, dynamic>?;

    test('the guest turned on are turned on for the account, never one '
        'turned off', () async {
      await db.collection('user').doc(_guest).set({
        'name': '',
        'modules': {'books': true, 'gifts': false},
      });
      await db.collection('user').doc(_target).set({
        'name': 'Léa',
        'modules': {'gifts': true, 'films': false},
      });
      final container = makeContainer();

      expect(
        await container.read(guestMergeProvider.notifier).merge(),
        isNotNull,
      );
      await pumpEventQueue();

      expect(await targetModules(), {
        'books': true,
        'gifts': true,
        'films': false,
      });
    });

    test('follow even when the move stops halfway', () async {
      await db.collection('user').doc(_guest).set({
        'name': '',
        'modules': {'books': true},
      });
      await db.collection('user').doc(_target).set({'name': 'Léa'});
      final container = makeContainer(
        books: _FragileBooks(
          db,
          takeOverError: FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        ),
      );

      await container.read(guestMergeProvider.notifier).merge();
      await pumpEventQueue();

      expect(
        container.read(guestMergeProvider).error,
        GuestMergeFailure.incomplete,
      );
      expect(await targetModules(), {'books': true});
    });

    test('a guest without a choice changes none', () async {
      await db.collection('user').doc(_target).set({
        'name': 'Léa',
        'modules': {'books': false},
      });

      await makeContainer().read(guestMergeProvider.notifier).merge();
      await pumpEventQueue();

      expect(await targetModules(), {'books': false});
    });

    test('an account without a profile still opens, data moved', () async {
      await db.collection('user').doc(_guest).set({
        'name': '',
        'modules': {'books': true},
      });
      final container = makeContainer();

      expect(
        await container.read(guestMergeProvider.notifier).merge(),
        isNotNull,
      );
      await pumpEventQueue();

      expect(container.read(guestMergeProvider), isA<AsyncData<void>>());
      expect(await series(_target, 's1'), isNotNull);
      expect(await series(_guest, 's1'), isNull);
      expect((await db.collection('user').doc(_target).get()).exists, isFalse);
    });
  });
}

/// Compte Google ouvert après un regard sur les données, une fois l'invité
/// prêt : [onPrepared] voit ce que l'invité a écrit avant la connexion.
class _MarkWatchingAuth extends FakeAuthRepository {
  _MarkWatchingAuth({required this.onPrepared})
    : super(user: MockUser(uid: _guest, isAnonymous: true));

  final Future<void> Function() onPrepared;

  @override
  Future<User?> signInWithGoogleAccount(
    Future<bool> Function(String email) prepare,
  ) => super.signInWithGoogleAccount((email) async {
    final ready = await prepare(email);
    await onPrepared();
    return ready;
  });
}
