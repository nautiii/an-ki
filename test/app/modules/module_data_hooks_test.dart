import 'package:an_ki/app/modules/birthdays_module.dart';
import 'package:an_ki/app/modules/module_data_hooks.dart';
import 'package:an_ki/app/modules/module_registry.dart';
import 'package:an_ki/core/providers/firebase_providers.dart';
import 'package:an_ki/core/providers/user_data_hooks.dart';
import 'package:an_ki/features/birthday/data/contact_link_repository.dart';
import 'package:an_ki/features/birthday/domain/contact_link.dart';
import 'package:an_ki/features/birthday/domain/contact_link_failure.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_providers.dart';
import '../../support/finance_fakes.dart';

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
    await db
        .collection('user')
        .doc('u1')
        .collection('categories')
        .doc('g1')
        .set({'name': 'Escalade', 'icon': 1});
    await db.collection('books').doc('k1').set({
      'uid': 'u1',
      'title': 'Dune',
      'authors': <String>[],
      'isbn': '1',
    });
    await db.collection('books').doc('k2').set({
      'uid': 'someone-else',
      'title': 'Lanfeust',
      'authors': <String>[],
      'isbn': '2',
    });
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
    // Finances : des enveloppes scellées, et la clé de ce téléphone.
    financeKeys = FakeFinanceKeyStore(
      keys: {'u1': financeKey('k1'), 'someone-else': financeKey('k2')},
    );
    for (final uid in ['u1', 'someone-else']) {
      await shelfOf(uid, 'financeMonths').doc('2026-11').set({'v': 1});
      await shelfOf(uid, 'financeSettings').doc('main').set({'v': 1});
    }
  });

  test('erases the data of every registered module, active or not', () async {
    final erasers = makeContainer().read(userDataErasersProvider);

    expect(erasers, hasLength(appModules.length));
    for (final erase in erasers) {
      await erase('u1');
    }

    expect(await exists('birthday', 'b1'), isFalse);
    expect(
      (await db.collection('user').doc('u1').collection('categories').get())
          .docs,
      isEmpty,
    );
    expect(await exists('books', 'k1'), isFalse);
    expect((await shelfOf('u1', 'bookSeries').get()).docs, isEmpty);
    expect((await shelfOf('u1', 'bookVolumes').get()).docs, isEmpty);
    // Les liaisons aux contacts de ce téléphone aussi.
    expect(links.links['u1'], isNull);
    // Finances : ses mois, ses réglages et la clé de ce téléphone.
    expect((await shelfOf('u1', 'financeMonths').get()).docs, isEmpty);
    expect((await shelfOf('u1', 'financeSettings').get()).docs, isEmpty);
    expect(financeKeys.keys.containsKey('u1'), isFalse);
    // Rien d'un autre compte.
    expect(await exists('books', 'k2'), isTrue);
    expect(links.links['someone-else'], isNotNull);
    expect(
      (await shelfOf('someone-else', 'financeMonths').get()).docs,
      hasLength(1),
    );
    expect(financeKeys.keys.containsKey('someone-else'), isTrue);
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

  test('moves the books of a guest, even with Books off', () async {
    // Anniversaires se reprend dans GuestMerge : seul Livres passe ici.
    final transfers = makeContainer().read(guestDataTransfersProvider);
    expect(transfers, hasLength(1));

    final takeOver = await transfers.single('u1', 'lea@example.com');
    final marked = (await db.collection('books').doc('k1').get()).data();
    expect(marked?['transferTo'], 'lea@example.com');

    await takeOver('target');
    final moved = (await db.collection('books').doc('k1').get()).data();
    expect(moved?['uid'], 'target');
    expect(moved?.containsKey('transferTo'), isFalse);
    expect(
      (await db.collection('books').doc('k2').get()).data()?['uid'],
      'someone-else',
    );
  });

  test(
    'moves a guest shelf, joining the target series of the same key',
    () async {
      await shelfOf('target', 'bookSeries').doc('t1').set({
        'name': 'One Piece',
        'keys': ['one piece'],
      });
      final transfers = makeContainer().read(guestDataTransfersProvider);

      final takeOver = await transfers.single('u1', 'lea@example.com');
      expect(
        (await shelfOf(
          'u1',
          'bookVolumes',
        ).doc('9782344059562').get()).data()?['transferTo'],
        'lea@example.com',
      );
      await takeOver('target');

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

  test('without app/, deleting or moving an account fails loudly', () {
    final container = ProviderContainer.test(retry: (_, _) => null);

    expect(() => container.read(userDataErasersProvider), throwsA(_unwired));
    expect(() => container.read(guestDataTransfersProvider), throwsA(_unwired));
  });
}

/// Échec d'un crochet que `app/` n'a pas fourni.
final _unwired = isA<ProviderException>().having(
  (error) => error.exception,
  'exception',
  isA<UnimplementedError>(),
);
