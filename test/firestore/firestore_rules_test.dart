// Règles de sécurité Firestore (`firestore.rules`), éprouvées dans
// l'émulateur avec les accès que fait l'app (repositories de `lib/`).
//
// Lancer : `scripts/test_firestore_rules.ps1` (skill firebase), qui démarre
// l'émulateur sur le projet `demo-anki` puis exécute ce dossier. Hors
// émulateur, `flutter test` les ignore.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../support/firestore_emulator.dart';

const alice = 'alice';
const bob = 'bob';
const String? signedOut = null;

Map<String, Object?> profile() => {
  'name': 'Alice',
  'surname': '',
  'themeMode': 'system',
  'locale': 'fr',
};

Map<String, Object?> birthdayOf(String owner) => {
  'uid': owner,
  'name': 'Léa',
  'surname': 'Martin',
  'date': DateTime.utc(1990, 10, 9),
  'yearKnown': true,
  'categories': <Object?>[],
  'wishedYears': <Object?>[],
};

Map<String, Object?> bookOf(String owner) => {
  'uid': owner,
  'title': 'Dune',
  'authors': ['Frank Herbert'],
  'isbn': '9780441172719',
  'scannedAt': DateTime.utc(2026, 10, 12),
};

Map<String, Object?> seriesDoc() => {
  'name': 'One Piece',
  'keys': ['one piece'],
  'createdAt': DateTime.utc(2026, 11, 8),
};

Map<String, Object?> volumeDoc() => {
  'seriesId': 's1',
  'number': 108,
  'isbn': '9782344059568',
  'title': 'One Piece',
  'authors': ['Eiichirō Oda'],
  'lookup': 'found',
  'addedAt': DateTime.utc(2026, 11, 8),
};

/// Enveloppe de Finances (D17), telle que l'app l'écrit : rien en clair.
Map<String, Object?> sealed({Object? nonce, Object? ct, Object? v = 1}) => {
  'v': v,
  'keyId': '0123456789abcdef',
  'nonce': nonce ?? Uint8List(12),
  'ct': ct ?? Uint8List(64),
  'updatedAt': DateTime.utc(2026, 11, 29),
};

Map<String, Object?> userGroup() => {
  'name': 'Escalade',
  'icon': 0xe148,
  'tone': 2,
};

void main() {
  final emulator = FirestoreEmulator.fromEnvironment();

  group(
    'firestore.rules',
    skip: emulator == null
        ? 'needs the Firestore emulator: scripts/test_firestore_rules.ps1'
        : false,
    () {
      late final FirestoreEmulator db;

      setUpAll(() => db = emulator!);
      setUp(() => db.clear());
      tearDownAll(() => db.close());

      group('user/{uid} profile', () {
        test('its owner creates, reads, updates and deletes it', () async {
          expect(await db.canCreate(alice, 'user/alice', profile()), isTrue);
          expect(await db.canGet(alice, 'user/alice'), isTrue);
          expect(
            await db.canUpdate(alice, 'user/alice', {'themeMode': 'dark'}),
            isTrue,
          );
          expect(
            await db.canMerge(alice, 'user/alice', {'biometricToken': 't'}),
            isTrue,
          );
          expect(await db.canDelete(alice, 'user/alice'), isTrue);
        });

        test('nobody else reads or writes it', () async {
          await db.seed('user/alice', profile());

          expect(await db.canGet(bob, 'user/alice'), isFalse);
          expect(
            await db.canUpdate(bob, 'user/alice', {'pseudo': 'x'}),
            isFalse,
          );
          expect(await db.canDelete(bob, 'user/alice'), isFalse);
          expect(await db.canCreate(bob, 'user/carol', profile()), isFalse);
          expect(await db.canGet(signedOut, 'user/alice'), isFalse);
        });

        test('nothing is written without a session', () async {
          expect(
            await db.canCreate(signedOut, 'user/alice', profile()),
            isFalse,
          );
          await db.seed('user/alice', profile());

          expect(
            await db.canUpdate(signedOut, 'user/alice', {'pseudo': 'x'}),
            isFalse,
          );
          expect(await db.canDelete(signedOut, 'user/alice'), isFalse);
        });
      });

      group('user/{uid}/categories private groups', () {
        test('their owner creates, lists, edits and deletes them', () async {
          const path = 'user/alice/categories/g1';

          expect(await db.canCreate(alice, path, userGroup()), isTrue);
          expect(await db.canQuery(alice, 'user/alice/categories'), isTrue);
          // Page « Groupes » : renommer, changer de ton.
          expect(
            await db.canUpdate(alice, path, {'name': 'Grimpe', 'tone': 3}),
            isTrue,
          );
          expect(await db.canDelete(alice, path), isTrue);
        });

        test('nobody else lists or writes them', () async {
          const path = 'user/alice/categories/g1';
          await db.seed(path, userGroup());

          expect(await db.canQuery(bob, 'user/alice/categories'), isFalse);
          expect(
            await db.canCreate(bob, 'user/alice/categories/g2', userGroup()),
            isFalse,
          );
          expect(await db.canUpdate(bob, path, {'name': 'x'}), isFalse);
          expect(await db.canDelete(bob, path), isFalse);
          expect(
            await db.canQuery(signedOut, 'user/alice/categories'),
            isFalse,
          );
          expect(
            await db.canCreate(
              signedOut,
              'user/alice/categories/g2',
              userGroup(),
            ),
            isFalse,
          );
          expect(await db.canUpdate(signedOut, path, {'name': 'x'}), isFalse);
          expect(await db.canDelete(signedOut, path), isFalse);
        });
      });

      group('user/{uid}/bookSeries and bookVolumes shelf', () {
        const series = 'user/alice/bookSeries/s1';
        const volume = 'user/alice/bookVolumes/9782344059568';

        test('their owner writes, lists and deletes them', () async {
          // Série créée avec son id client, tome scanné écrit par fusion.
          expect(await db.canCreate(alice, series, seriesDoc()), isTrue);
          expect(await db.canMerge(alice, volume, volumeDoc()), isTrue);
          // Les deux flux de l'étagère : sous-collections entières.
          expect(await db.canQuery(alice, 'user/alice/bookSeries'), isTrue);
          expect(await db.canQuery(alice, 'user/alice/bookVolumes'), isTrue);
          expect(await db.canGet(alice, volume), isTrue);
          // Fusion de séries : les tomes de la source.
          expect(
            await db.canQuery(
              alice,
              'user/alice/bookVolumes',
              whereField: 'seriesId',
              isEqualTo: 's1',
            ),
            isTrue,
          );
          // Renommer, clore, la date du prochain tome ; reclasser un tome.
          expect(
            await db.canUpdate(alice, series, {
              'name': 'One Piece (Glénat)',
              'keys': ['one piece', 'one piece glenat'],
              'complete': true,
              'next': {
                'number': 109,
                'status': 'announced',
                'date': '2026-12',
                'source': 'user',
                'checkedAt': DateTime.utc(2026, 11, 8),
              },
            }),
            isTrue,
          );
          expect(
            await db.canUpdate(
              alice,
              volume,
              {'lookup': 'found'},
              removing: ['seriesId', 'number'],
            ),
            isTrue,
          );
          expect(await db.canDelete(alice, volume), isTrue);
          expect(await db.canDelete(alice, series), isTrue);
        });

        test('nobody else reads, lists or writes them', () async {
          await db.seed(series, seriesDoc());
          await db.seed(volume, volumeDoc());

          for (final caller in [bob, signedOut]) {
            for (final collection in ['bookSeries', 'bookVolumes']) {
              expect(
                await db.canQuery(caller, 'user/alice/$collection'),
                isFalse,
                reason: '$caller lists $collection',
              );
            }
            expect(await db.canGet(caller, series), isFalse);
            expect(await db.canGet(caller, volume), isFalse);
            expect(
              await db.canCreate(
                caller,
                'user/alice/bookSeries/s2',
                seriesDoc(),
              ),
              isFalse,
            );
            expect(
              await db.canMerge(
                caller,
                'user/alice/bookVolumes/9782505000002',
                volumeDoc(),
              ),
              isFalse,
            );
            expect(await db.canUpdate(caller, series, {'name': 'x'}), isFalse);
            expect(await db.canUpdate(caller, volume, {'number': 1}), isFalse);
            expect(await db.canDelete(caller, series), isFalse);
            expect(await db.canDelete(caller, volume), isFalse);
          }
        });
      });

      group('birthday/{id}', () {
        test('is created only with its creator as owner', () async {
          final withoutOwner = birthdayOf(alice)..remove('uid');

          expect(
            await db.canCreate(alice, 'birthday/b1', birthdayOf(alice)),
            isTrue,
          );
          expect(
            await db.canCreate(alice, 'birthday/b2', birthdayOf(bob)),
            isFalse,
          );
          expect(
            await db.canCreate(alice, 'birthday/b3', withoutOwner),
            isFalse,
          );
          expect(
            await db.canCreate(signedOut, 'birthday/b4', birthdayOf(alice)),
            isFalse,
          );
        });

        test('is listed only through the owner filter', () async {
          await db.seed('birthday/b1', birthdayOf(alice));
          await db.seed('birthday/b2', birthdayOf(bob));

          expect(
            await db.canQuery(
              alice,
              'birthday',
              whereField: 'uid',
              isEqualTo: alice,
            ),
            isTrue,
          );
          // Les règles ne filtrent pas : sans le filtre, tout est refusé.
          expect(await db.canQuery(alice, 'birthday'), isFalse);
          expect(
            await db.canQuery(
              alice,
              'birthday',
              whereField: 'uid',
              isEqualTo: bob,
            ),
            isFalse,
          );
        });

        test('is read, updated and deleted by its owner only', () async {
          await db.seed('birthday/b1', birthdayOf(alice));

          expect(await db.canGet(alice, 'birthday/b1'), isTrue);
          expect(await db.canGet(bob, 'birthday/b1'), isFalse);
          expect(
            await db.canUpdate(alice, 'birthday/b1', {'name': 'Léo'}),
            isTrue,
          );
          // « Souhaité » : seul `wishedYears` change.
          expect(
            await db.canUpdate(alice, 'birthday/b1', {
              'wishedYears': [2026],
            }),
            isTrue,
          );
          expect(
            await db.canUpdate(bob, 'birthday/b1', {'name': 'x'}),
            isFalse,
          );
          expect(await db.canDelete(bob, 'birthday/b1'), isFalse);
          expect(await db.canGet(signedOut, 'birthday/b1'), isFalse);
          expect(
            await db.canUpdate(signedOut, 'birthday/b1', {'name': 'x'}),
            isFalse,
          );
          expect(await db.canDelete(signedOut, 'birthday/b1'), isFalse);
          expect(await db.canDelete(alice, 'birthday/b1'), isTrue);
        });

        test('never changes owner', () async {
          await db.seed('birthday/b1', birthdayOf(alice));

          expect(
            await db.canUpdate(alice, 'birthday/b1', {'uid': bob}),
            isFalse,
          );
        });
      });

      group('books/{id}', () {
        test('follows the ownership of birthdays', () async {
          await db.seed('books/k2', bookOf(bob));

          expect(await db.canCreate(alice, 'books/k1', bookOf(alice)), isTrue);
          expect(await db.canCreate(alice, 'books/k3', bookOf(bob)), isFalse);
          expect(
            await db.canQuery(
              alice,
              'books',
              whereField: 'uid',
              isEqualTo: alice,
              orderByDescending: 'scannedAt',
            ),
            isTrue,
          );
          expect(await db.canQuery(alice, 'books'), isFalse);
          expect(await db.canGet(alice, 'books/k2'), isFalse);
          expect(await db.canUpdate(alice, 'books/k1', {'uid': bob}), isFalse);
          expect(await db.canDelete(bob, 'books/k1'), isFalse);
          expect(await db.canDelete(alice, 'books/k1'), isTrue);
        });
      });

      group('category/{id} predefined groups', () {
        setUp(() async {
          await db.seed('category/family', {
            'name': 'family',
            'predefined': true,
          });
          await db.seed('category/old', userGroup());
          await db.seed('category/unflagged', {
            ...userGroup(),
            'predefined': false,
          });
        });

        test('are read by signed-in users only', () async {
          expect(
            await db.canQuery(
              alice,
              'category',
              whereField: 'predefined',
              isEqualTo: true,
            ),
            isTrue,
          );
          expect(await db.canGet(bob, 'category/family'), isTrue);
          expect(await db.canGet(signedOut, 'category/family'), isFalse);
          expect(
            await db.canQuery(
              signedOut,
              'category',
              whereField: 'predefined',
              isEqualTo: true,
            ),
            isFalse,
          );
        });

        test('an older shared group is no longer readable', () async {
          expect(await db.canGet(alice, 'category/old'), isFalse);
          expect(await db.canGet(alice, 'category/unflagged'), isFalse);
          // Les règles ne filtrent pas : sans le filtre, tout est refusé.
          expect(await db.canQuery(alice, 'category'), isFalse);
        });

        test('are never created, edited nor deleted', () async {
          expect(
            await db.canCreate(alice, 'category/new', userGroup()),
            isFalse,
          );
          expect(
            await db.canUpdate(alice, 'category/family', {'name': 'x'}),
            isFalse,
          );
          expect(await db.canDelete(alice, 'category/family'), isFalse);
        });
      });

      // B5.5 : un invité marque ses documents de l'adresse du compte Google
      // qu'il ouvre ; ce compte, adresse vérifiée, les reprend ou les efface.
      group('transfer from a guest', () {
        const guest = 'guest';
        const carol = 'carol';
        const bobUnverified = 'bob-unverified';
        const bobEmail = 'bob@gmail.com';

        Map<String, Object?> marked(Map<String, Object?> data) => {
          ...data,
          'transferTo': bobEmail,
        };

        setUp(() {
          db.identities
            ..[bob] = (email: bobEmail, verified: true)
            ..[carol] = (email: 'carol@gmail.com', verified: true)
            ..[bobUnverified] = (email: bobEmail, verified: false);
        });
        tearDown(() => db.identities.clear());

        test('its owner marks a birthday for an address', () async {
          await db.seed('birthday/b1', birthdayOf(guest));

          expect(
            await db.canUpdate(guest, 'birthday/b1', {'transferTo': bobEmail}),
            isTrue,
          );
        });

        test('the marked address takes a birthday, unmarked', () async {
          await db.seed('birthday/b1', marked(birthdayOf(guest)));

          expect(
            await db.canUpdate(
              bob,
              'birthday/b1',
              {'uid': bob, 'categories': <Object?>[]},
              removing: ['transferTo'],
            ),
            isTrue,
          );
        });

        test('the address matches whatever its case', () async {
          await db.seed('birthday/b1', {
            ...birthdayOf(guest),
            'transferTo': 'Bob@Gmail.com',
          });

          expect(
            await db.canUpdate(
              bob,
              'birthday/b1',
              {'uid': bob},
              removing: ['transferTo'],
            ),
            isTrue,
          );
        });

        test('the marked address deletes a duplicate birthday', () async {
          await db.seed('birthday/b1', marked(birthdayOf(guest)));

          expect(await db.canDelete(bob, 'birthday/b1'), isTrue);
        });

        test('a taken birthday loses its mark and goes to the taker', () async {
          await db.seed('birthday/b1', marked(birthdayOf(guest)));

          // Marque gardée : le document resterait réclamable.
          expect(await db.canUpdate(bob, 'birthday/b1', {'uid': bob}), isFalse);
          expect(
            await db.canUpdate(
              bob,
              'birthday/b1',
              {'uid': carol},
              removing: ['transferTo'],
            ),
            isFalse,
          );
        });

        test('nobody else takes, deletes or reads it', () async {
          await db.seed('birthday/b1', marked(birthdayOf(guest)));
          await db.seed('birthday/b2', birthdayOf(guest));

          for (final caller in [carol, bobUnverified, alice, signedOut]) {
            expect(
              await db.canUpdate(
                caller,
                'birthday/b1',
                {'uid': ?caller},
                removing: ['transferTo'],
              ),
              isFalse,
              reason: '$caller takes it',
            );
            expect(
              await db.canDelete(caller, 'birthday/b1'),
              isFalse,
              reason: '$caller deletes it',
            );
          }
          // Sans marque, rien ne passe ; marqué, il ne se lit pas pour autant.
          expect(await db.canDelete(bob, 'birthday/b2'), isFalse);
          expect(
            await db.canUpdate(
              bob,
              'birthday/b2',
              {'uid': bob},
              removing: ['transferTo'],
            ),
            isFalse,
          );
          expect(await db.canGet(bob, 'birthday/b1'), isFalse);
        });

        test('books follow birthdays', () async {
          await db.seed('books/k1', marked(bookOf(guest)));
          await db.seed('books/k2', marked(bookOf(guest)));
          await db.seed('books/k3', bookOf(guest));

          expect(
            await db.canUpdate(
              carol,
              'books/k1',
              {'uid': carol},
              removing: ['transferTo'],
            ),
            isFalse,
          );
          expect(
            await db.canUpdate(
              bob,
              'books/k1',
              {'uid': bob},
              removing: ['transferTo'],
            ),
            isTrue,
          );
          expect(await db.canDelete(carol, 'books/k2'), isFalse);
          expect(await db.canDelete(bob, 'books/k2'), isTrue);
          expect(await db.canDelete(bob, 'books/k3'), isFalse);
        });

        test(
          'the marked address deletes the guest groups and profile',
          () async {
            await db.seed('user/guest', marked(profile()));
            await db.seed('user/guest/categories/g1', marked(userGroup()));
            await db.seed('user/guest/categories/g2', userGroup());

            expect(
              await db.canUpdate(guest, 'user/guest/categories/g2', {
                'transferTo': bobEmail,
              }),
              isTrue,
            );
            for (final caller in [carol, bobUnverified]) {
              expect(await db.canDelete(caller, 'user/guest'), isFalse);
              expect(
                await db.canDelete(caller, 'user/guest/categories/g1'),
                isFalse,
              );
            }
            expect(await db.canGet(bob, 'user/guest'), isFalse);
            expect(
              await db.canUpdate(bob, 'user/guest', {'name': 'x'}),
              isFalse,
            );
            expect(await db.canDelete(bob, 'user/guest/categories/g1'), isTrue);
            expect(await db.canDelete(bob, 'user/guest'), isTrue);
          },
        );

        test(
          'the marked address deletes the guest shelf, once copied',
          () async {
            const series = 'user/guest/bookSeries/s1';
            const volume = 'user/guest/bookVolumes/9782344059568';
            await db.seed(series, seriesDoc());
            await db.seed(volume, volumeDoc());

            // L'invité marque son étagère.
            expect(
              await db.canUpdate(guest, series, {'transferTo': bobEmail}),
              isTrue,
            );
            expect(
              await db.canUpdate(guest, volume, {'transferTo': bobEmail}),
              isTrue,
            );
            // Le compte cible copie sous son propre chemin.
            expect(
              await db.canCreate(bob, 'user/bob/bookSeries/s1', seriesDoc()),
              isTrue,
            );
            expect(
              await db.canMerge(
                bob,
                'user/bob/bookVolumes/9782344059568',
                volumeDoc(),
              ),
              isTrue,
            );
            for (final caller in [carol, bobUnverified, alice, signedOut]) {
              expect(
                await db.canDelete(caller, series),
                isFalse,
                reason: '$caller deletes the series',
              );
              expect(
                await db.canDelete(caller, volume),
                isFalse,
                reason: '$caller deletes the volume',
              );
            }
            // Marqués, ils ne se lisent ni ne s'écrivent pour autant.
            expect(await db.canGet(bob, series), isFalse);
            expect(await db.canQuery(bob, 'user/guest/bookVolumes'), isFalse);
            expect(await db.canUpdate(bob, volume, {'number': 1}), isFalse);
            expect(await db.canDelete(bob, volume), isTrue);
            expect(await db.canDelete(bob, series), isTrue);
          },
        );

        test('an unmarked shelf stays out of reach', () async {
          await db.seed('user/guest/bookSeries/s1', seriesDoc());
          await db.seed('user/guest/bookVolumes/v1', volumeDoc());

          expect(await db.canDelete(bob, 'user/guest/bookSeries/s1'), isFalse);
          expect(await db.canDelete(bob, 'user/guest/bookVolumes/v1'), isFalse);
        });

        test('an unmarked profile or group stays out of reach', () async {
          await db.seed('user/guest', profile());
          await db.seed('user/guest/categories/g1', userGroup());

          expect(await db.canDelete(bob, 'user/guest'), isFalse);
          expect(await db.canDelete(bob, 'user/guest/categories/g1'), isFalse);
        });
      });

      group('user/{uid}/financeMonths and financeSettings', () {
        const month = 'user/alice/financeMonths/2026-11';
        const settings = 'user/alice/financeSettings/main';

        test(
          'their owner writes, reads, lists and deletes envelopes',
          () async {
            expect(await db.canCreate(alice, month, sealed()), isTrue);
            expect(await db.canCreate(alice, settings, sealed()), isTrue);
            await db.seed(month, sealed());
            expect(await db.canUpdate(alice, month, sealed()), isTrue);
            expect(await db.canGet(alice, month), isTrue);
            expect(await db.canGet(alice, settings), isTrue);
            expect(
              await db.canQuery(alice, 'user/alice/financeMonths'),
              isTrue,
            );
            expect(await db.canDelete(alice, month), isTrue);
            expect(await db.canDelete(alice, settings), isTrue);
          },
        );

        test('nothing but the envelope is written', () async {
          final withLabel = {...sealed(), 'label': 'Primeur du coin'};
          final missing = {...sealed()}..remove('updatedAt');

          expect(await db.canCreate(alice, month, withLabel), isFalse);
          expect(await db.canCreate(alice, month, missing), isFalse);
          expect(await db.canCreate(alice, month, sealed(v: 2)), isFalse);
          expect(
            await db.canCreate(alice, month, sealed(nonce: Uint8List(8))),
            isFalse,
          );
          expect(
            await db.canCreate(alice, month, sealed(nonce: 'abc')),
            isFalse,
          );
          expect(
            await db.canCreate(alice, month, sealed(ct: Uint8List(8))),
            isFalse,
          );
          expect(await db.canCreate(alice, month, sealed(ct: '{}')), isFalse);
          await db.seed(month, sealed());
          expect(await db.canUpdate(alice, month, withLabel), isFalse);
        });

        test('only months and the settings document exist', () async {
          for (final id in ['2026-13', '2026-1', 'notes']) {
            expect(
              await db.canCreate(
                alice,
                'user/alice/financeMonths/$id',
                sealed(),
              ),
              isFalse,
              reason: id,
            );
          }
          expect(
            await db.canCreate(
              alice,
              'user/alice/financeSettings/other',
              sealed(),
            ),
            isFalse,
          );
        });

        test('nobody else reads, lists or writes them', () async {
          await db.seed(month, sealed());
          await db.seed(settings, sealed());

          for (final uid in [bob, signedOut]) {
            expect(await db.canGet(uid, month), isFalse);
            expect(await db.canGet(uid, settings), isFalse);
            expect(await db.canQuery(uid, 'user/alice/financeMonths'), isFalse);
            expect(await db.canUpdate(uid, month, sealed()), isFalse);
            expect(await db.canDelete(uid, month), isFalse);
            expect(await db.canDelete(uid, settings), isFalse);
            expect(
              await db.canCreate(
                uid,
                'user/alice/financeMonths/2026-10',
                sealed(),
              ),
              isFalse,
            );
          }
        });
      });

      test('everything else is closed', () async {
        expect(await db.canGet(alice, 'other/x'), isFalse);
        expect(await db.canCreate(alice, 'other/x', {'a': 1}), isFalse);
        expect(
          await db.canCreate(alice, 'user/alice/notes/n1', {'a': 1}),
          isFalse,
        );
      });
    },
  );
}
