import 'package:an_ki/app/modules/birthdays_module.dart';
import 'package:an_ki/app/modules/module_data_hooks.dart';
import 'package:an_ki/app/modules/module_registry.dart';
import 'package:an_ki/core/providers/firebase_providers.dart';
import 'package:an_ki/core/providers/user_data_hooks.dart';
import 'package:an_ki/features/birthday/data/birthday_repository.dart';
import 'package:an_ki/features/birthday/data/contact_link_repository.dart';
import 'package:an_ki/features/birthday/domain/contact_link.dart';
import 'package:an_ki/features/birthday/domain/contact_link_failure.dart';
import 'package:an_ki/features/birthday/providers/birthday_migration.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/user/data/user_repository.dart';
import 'package:an_ki/features/user/domain/user_profile.dart';

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_providers.dart';
import '../../support/finance_fakes.dart';

/// La copie de M10 attend [release] : un passage en cours.
class _HeldCopy extends BirthdayRepository {
  _HeldCopy(FakeFirebaseFirestore firestore) : super(firestore: firestore);

  final release = Completer<void>();

  @override
  Future<({int copied, Future<void> acknowledged})> copyLegacyBirthdays(
    String uid,
  ) async {
    await release.future;
    return super.copyLegacyBirthdays(uid);
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late FakeContactLinkRepository links;
  late FakeFinanceKeyStore financeKeys;

  /// Les crochets du registre, Anniversaires seul actif : un module désactivé
  /// garde ses données, qui partent avec le compte et suivent l'invité.
  ProviderContainer makeContainer() => ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      firestoreProvider.overrideWithValue(db),
      activeModulesProvider.overrideWithValue([birthdaysModule]),
      contactLinkRepositoryProvider.overrideWithValue(links),
      financeKeyStoreProvider.overrideWithValue(financeKeys),
      ...moduleDataHooks,
    ],
  );

  Future<bool> exists(String collection, String id) async =>
      (await db.collection(collection).doc(id).get()).exists;

  CollectionReference<Map<String, dynamic>> shelfOf(
    String uid,
    String collection,
  ) => db.collection('user').doc(uid).collection(collection);

  setUp(() async {
    db = FakeFirebaseFirestore();
    links = FakeContactLinkRepository(
      links: {
        'u1': {'b1': const ContactLink(number: '0611111111', contactName: '')},
        'someone-else': {
          'x': const ContactLink(number: '0622222222', contactName: ''),
        },
      },
    );
    await db.collection('birthday').doc('b1').set({
      'uid': 'u1',
      'name': 'Léa',
      'surname': '',
      'date': Timestamp.fromDate(DateTime(2000, 3, 12)),
      'yearKnown': false,
      'categories': <String>[],
    });
    // Anniversaires du nouveau chemin (M10), d'un compte et d'un autre.
    for (final (uid, id) in [('u1', 'n1'), ('someone-else', 'n9')]) {
      await shelfOf(
        uid,
        'birthdays',
      ).doc(id).set({'name': 'Tom', 'surname': '', 'day': 1, 'month': 2});
    }
    await db
        .collection('user')
        .doc('u1')
        .collection('categories')
        .doc('g1')
        .set({'name': 'Escalade', 'icon': 1});
    await shelfOf('u1', 'bookSeries').doc('s1').set({
      'name': 'One-Piece',
      'keys': ['one piece', 'op'],
    });
    await shelfOf('u1', 'bookVolumes').doc('9782344059562').set({
      'seriesId': 's1',
      'number': 108,
      'isbn': '9782344059562',
      'title': 'One Piece',
      'lookup': 'found',
    });
    // Idées cadeaux : deux pour Léa, une pour Tom ; une d'un autre compte.
    for (final (id, person) in [('i1', 'b1'), ('i2', 'b1'), ('i3', 'b2')]) {
      await shelfOf('u1', 'ideas').doc(id).set({
        'personId': person,
        'title': id,
        'createdAt': Timestamp.fromDate(DateTime(2026, 12, 2)),
      });
    }
    await shelfOf(
      'someone-else',
      'ideas',
    ).doc('i9').set({'personId': 'b1', 'title': 'x'});
    await shelfOf('someone-else', 'bookSeries').doc('s9').set({
      'name': 'Dandadan',
      'keys': ['dandadan'],
    });
    // Finances : des enveloppes scellées, et la clé de ce téléphone.
    financeKeys = FakeFinanceKeyStore(
      keys: {'u1': financeKey('k1'), 'someone-else': financeKey('k2')},
    );
    for (final uid in ['u1', 'someone-else']) {
      await shelfOf(uid, 'financeMonths').doc('2026-11').set({'v': 1});
      await shelfOf(uid, 'financeSettings').doc('main').set({'v': 1});
    }
  });

  test('erases the birthdays after a running M10 copy, not under it', () async {
    final held = _HeldCopy(db);
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        firestoreProvider.overrideWithValue(db),
        activeModulesProvider.overrideWithValue([birthdaysModule]),
        contactLinkRepositoryProvider.overrideWithValue(links),
        financeKeyStoreProvider.overrideWithValue(financeKeys),
        birthdayRepositoryProvider.overrideWithValue(held),
        userRepositoryProvider.overrideWithValue(
          RecordingUserRepository(
            stored: const UserProfile(id: 'u1', name: '', surname: ''),
          ),
        ),
        ...moduleDataHooks,
      ],
    );
    final pass = container.read(birthdayMigrationProvider).run('u1');
    await pumpEventQueue();

    var erased = false;
    final erase = Future.wait([
      for (final eraser in container.read(userDataErasersProvider))
        eraser('u1'),
    ]).whenComplete(() => erased = true);
    await pumpEventQueue();
    expect(erased, isFalse);
    held.release.complete();
    await pass;
    await erase;

    // La copie finie avant l'effacement : rien ne reste, ni recopié.
    expect(await exists('birthday', 'b1'), isFalse);
    expect((await shelfOf('u1', 'birthdays').get()).docs, isEmpty);
  });

  test('erases the data of every registered module, active or not', () async {
    final erasers = makeContainer().read(userDataErasersProvider);

    expect(erasers, hasLength(appModules.length));
    for (final erase in erasers) {
      await erase('u1');
    }

    // Les deux chemins des anniversaires : l'ancien (filtre `uid`) et M10.
    expect(await exists('birthday', 'b1'), isFalse);
    expect((await shelfOf('u1', 'birthdays').get()).docs, isEmpty);
    expect(
      (await shelfOf('someone-else', 'birthdays').get()).docs,
      hasLength(1),
    );
    expect(
      (await db.collection('user').doc('u1').collection('categories').get())
          .docs,
      isEmpty,
    );
    expect((await shelfOf('u1', 'bookSeries').get()).docs, isEmpty);
    expect((await shelfOf('u1', 'bookVolumes').get()).docs, isEmpty);
    expect((await shelfOf('u1', 'ideas').get()).docs, isEmpty);
    // Les liaisons aux contacts de ce téléphone aussi.
    expect(links.links['u1'], isNull);
    // Finances : ses mois, ses réglages et la clé de ce téléphone.
    expect((await shelfOf('u1', 'financeMonths').get()).docs, isEmpty);
    expect((await shelfOf('u1', 'financeSettings').get()).docs, isEmpty);
    expect(financeKeys.keys.containsKey('u1'), isFalse);
    // Rien d'un autre compte.
    expect(links.links['someone-else'], isNotNull);
    expect(
      (await shelfOf('someone-else', 'bookSeries').get()).docs,
      hasLength(1),
    );
    expect(
      (await shelfOf('someone-else', 'financeMonths').get()).docs,
      hasLength(1),
    );
    expect((await shelfOf('someone-else', 'ideas').get()).docs, hasLength(1));
    expect(financeKeys.keys.containsKey('someone-else'), isTrue);
  });

  test('a deleted person takes her ideas with her, nothing else', () async {
    final erasers = makeContainer().read(personDataErasersProvider);
    expect(erasers, hasLength(1));

    await erasers.single('u1', 'b1');

    final left = await shelfOf('u1', 'ideas').get();
    expect(left.docs.map((doc) => doc.id), ['i3']);
    expect((await shelfOf('someone-else', 'ideas').get()).docs, hasLength(1));
  });

  test('a phone storage failure does not stop the account deletion', () async {
    links.failure = ContactLinkFailure.storageFailed;
    financeKeys.failure = FinanceFailure.keyStorage;
    final erasers = makeContainer().read(userDataErasersProvider);

    for (final erase in erasers) {
      await erase('u1');
    }

    expect(await exists('birthday', 'b1'), isFalse);
    expect((await shelfOf('u1', 'financeMonths').get()).docs, isEmpty);
  });

  /// Les reprises du registre, toutes marquées pour lea@example.com.
  Future<List<GuestDataTakeOver>> markAll() async => [
    for (final transfer in makeContainer().read(guestDataTransfersProvider))
      await transfer('u1', 'lea@example.com'),
  ];

  test('moves the books of a guest, even with Books off', () async {
    // Les anniversaires se reprennent dans GuestMerge : ici, les idées
    // d'Anniversaires et l'étagère de Livres.
    final takeOvers = await markAll();
    expect(takeOvers, hasLength(2));
    final marked = (await shelfOf('u1', 'bookSeries').doc('s1').get()).data();
    expect(marked?['transferTo'], 'lea@example.com');

    for (final takeOver in takeOvers) {
      await takeOver('target', const {});
    }
    final copied = (await shelfOf('target', 'bookSeries').doc('s1').get());
    expect(copied.exists, isTrue);
    expect((await shelfOf('u1', 'bookSeries').doc('s1').get()).exists, isFalse);
  });

  test(
    'moves a guest shelf, joining the target series of the same key',
    () async {
      await shelfOf('target', 'bookSeries').doc('t1').set({
        'name': 'One Piece',
        'keys': ['one piece'],
      });
      final takeOvers = await markAll();
      expect(
        (await shelfOf(
          'u1',
          'bookVolumes',
        ).doc('9782344059562').get()).data()?['transferTo'],
        'lea@example.com',
      );
      for (final takeOver in takeOvers) {
        await takeOver('target', const {});
      }

      final series = await shelfOf('target', 'bookSeries').get();
      expect(series.docs.map((d) => d.id), ['t1']);
      expect(series.docs.single.data()['keys'], ['one piece', 'op']);
      final volume = (await shelfOf(
        'target',
        'bookVolumes',
      ).doc('9782344059562').get()).data();
      expect(volume?['seriesId'], 't1');
      expect(volume?.containsKey('transferTo'), isFalse);
      expect((await shelfOf('u1', 'bookSeries').get()).docs, isEmpty);
      expect((await shelfOf('u1', 'bookVolumes').get()).docs, isEmpty);
    },
  );

  test('moves the ideas of a guest, each to the kept person', () async {
    final takeOvers = await markAll();
    expect(
      (await shelfOf('u1', 'ideas').doc('i1').get()).data()?['transferTo'],
      'lea@example.com',
    );

    // Léa (b1) était un doublon de la fiche t-lea du compte.
    for (final takeOver in takeOvers) {
      await takeOver('target', const {'b1': 't-lea'});
    }

    final ideas = {
      for (final doc in (await shelfOf('target', 'ideas').get()).docs)
        doc.id: doc.data()['personId'],
    };
    expect(ideas, {'i1': 't-lea', 'i2': 't-lea', 'i3': 'b2'});
    expect((await shelfOf('u1', 'ideas').get()).docs, isEmpty);
  });

  test('without app/, deleting or moving an account fails loudly', () {
    final container = ProviderContainer.test(retry: (_, _) => null);

    expect(() => container.read(userDataErasersProvider), throwsA(_unwired));
    expect(() => container.read(guestDataTransfersProvider), throwsA(_unwired));
    // Supprimer une personne n'en dépend pas : rien à effacer de plus.
    expect(container.read(personDataErasersProvider), isEmpty);
  });
}

/// Échec d'un crochet que `app/` n'a pas fourni.
final _unwired = isA<ProviderException>().having(
  (error) => error.exception,
  'exception',
  isA<UnimplementedError>(),
);
