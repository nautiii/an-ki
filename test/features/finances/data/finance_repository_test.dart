import 'dart:convert';

import 'package:an_ki/features/finances/data/finance_cipher.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_key.dart';
import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/finance_vault.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

const november = MonthId(year: 2026, month: 11);
const october = MonthId(year: 2026, month: 10);
final now = DateTime(2026, 11, 29, 10);

FinanceOperation op(String id, {int day = 2, String label = 'Primeur'}) =>
    FinanceOperation(
      id: id,
      day: DateTime(2026, 11, day),
      amountCents: -1250,
      label: label,
      category: 'Alimentation',
      subcategory: 'Fruits et légumes',
    );

void main() {
  late FakeFirebaseFirestore firestore;
  late FinanceRepository repository;
  final cipher = FinanceCipher();
  final key = cipher.newKey();
  final month = FinanceMonth(id: november, operations: [op('a'), op('b')]);

  CollectionReference<Map<String, dynamic>> months(String uid) =>
      firestore.collection('user').doc(uid).collection('financeMonths');

  Future<FinanceVault> vault(String uid, FinanceKey? key) =>
      repository.watchMonths(uid, key).first;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    repository = FinanceRepository(firestore: firestore, cipher: cipher);
  });

  test('saves a month sealed, and reads it back with its key', () async {
    await repository.saveMonths('u1', key, months: [month], now: now);

    expect(await vault('u1', key), FinanceVault(months: {november: month}));
  });

  test('Firestore only sees the envelope', () async {
    await repository.saveMonths('u1', key, months: [month], now: now);
    final data = (await months('u1').doc('2026-11').get()).data()!;

    expect(data.keys.toSet(), {'v', 'keyId', 'nonce', 'ct', 'updatedAt'});
    expect(data['v'], 1);
    expect(data['keyId'], key.id);
    expect(data['updatedAt'], Timestamp.fromDate(now));
    expect((data['nonce'] as Blob).bytes, hasLength(12));
    final ciphertext = (data['ct'] as Blob).bytes;
    expect(latin1.decode(ciphertext).contains('Primeur'), isFalse);
    expect(latin1.decode(ciphertext).contains('Alimentation'), isFalse);
  });

  test('without the key, or with another one, months are unreadable', () async {
    await repository.saveMonths('u1', key, months: [month], now: now);

    expect(
      await vault('u1', null),
      FinanceVault(months: const {}, unreadable: {november}),
    );
    expect((await vault('u1', cipher.newKey())).isForeign, isTrue);
  });

  test('a month moved to another path or account no longer opens', () async {
    await repository.saveMonths('u1', key, months: [month], now: now);
    final data = (await months('u1').doc('2026-11').get()).data()!;
    await months('u1').doc('2026-10').set(data);
    await months('u2').doc('2026-11').set(data);

    expect((await vault('u1', key)).unreadable, {october});
    expect((await vault('u2', key)).unreadable, {november});
  });

  test('each account reads its own months only', () async {
    await repository.saveMonths('u1', key, months: [month], now: now);

    expect(await vault('u2', key), FinanceVault.empty);
  });

  test(
    'rewrites, deletes, and ignores documents that are not months',
    () async {
      await repository.saveMonths(
        'u1',
        key,
        months: [
          month,
          const FinanceMonth(id: october, operations: []),
        ],
        now: now,
      );
      await months('u1').doc('notes').set({'v': 1});
      final updated = FinanceMonth(id: november, operations: [op('c')]);

      await repository.saveMonths(
        'u1',
        key,
        months: [updated],
        deleted: [october],
        now: now,
      );

      expect(await vault('u1', key), FinanceVault(months: {november: updated}));
    },
  );

  test('skips damaged operations and tolerates unknown keys', () async {
    final ref = months('u1').doc('2026-11');
    final sealed = cipher.seal(
      key,
      utf8.encode(
        jsonEncode({
          'future': true,
          'ops': [
            {'id': 'ok', 'd': 3, 'a': -500, 'l': 'Kiosque', 'c': 'Presse'},
            {'id': 'bare', 'd': 4, 'a': 700},
            {'id': 'day', 'd': 31, 'a': -1},
            {'d': 3, 'a': -1},
            'garbage',
          ],
        }),
      ),
      utf8.encode('anki-finance/v1/${ref.path}'),
    );
    await ref.set({
      'v': 1,
      'keyId': key.id,
      'nonce': Blob(sealed.nonce),
      'ct': Blob(sealed.ciphertext),
      'updatedAt': Timestamp.fromDate(now),
    });

    final operations = (await vault('u1', key)).months[november]!.operations;
    expect(operations, [
      FinanceOperation(
        id: 'ok',
        day: DateTime(2026, 11, 3),
        amountCents: -500,
        label: 'Kiosque',
        category: 'Presse',
      ),
      FinanceOperation(
        id: 'bare',
        day: DateTime(2026, 11, 4),
        amountCents: 700,
        label: '',
        category: '',
      ),
    ]);
  });

  test('a document of another version stays unreadable', () async {
    await repository.saveMonths('u1', key, months: [month], now: now);
    await months('u1').doc('2026-11').update({'v': 2});

    expect((await vault('u1', key)).unreadable, {november});
  });

  group('settings', () {
    final settings = FinanceSettings(
      labelRules: const {'primeur': 'Courses'},
      excludedCategories: const {'Virements internes'},
      lastImportAt: now,
    );

    test('are saved sealed and read back', () async {
      await repository.saveSettings('u1', key, settings, now: now);

      expect(await repository.watchSettings('u1', key).first, settings);
      final data = (await firestore.doc('user/u1/financeSettings/main').get())
          .data()!;
      expect(data.keys.toSet(), {'v', 'keyId', 'nonce', 'ct', 'updatedAt'});
    });

    test('are the defaults when absent or unreadable here', () async {
      expect(
        await repository.watchSettings('u1', key).first,
        FinanceSettings.empty,
      );

      await repository.saveSettings('u1', key, settings, now: now);
      expect(
        await repository.watchSettings('u1', cipher.newKey()).first,
        FinanceSettings.empty,
      );
    });

    test('a write refused by Firestore is a storage failure', () async {
      whenCalling(Invocation.method(#set, null))
          .on(firestore.doc('user/u1/financeSettings/main'))
          .thenThrow(FirebaseException(plugin: 'cloud_firestore'));

      await expectLater(
        repository.saveSettings('u1', key, settings, now: now),
        throwsA(FinanceFailure.storage),
      );
    });
  });

  group('deleteMonths', () {
    test('erases the months named, nothing else', () async {
      await repository.saveMonths(
        'u1',
        key,
        months: [
          month,
          const FinanceMonth(id: october, operations: []),
        ],
        now: now,
      );

      await repository.deleteMonths('u1', [october]);

      expect((await months('u1').get()).docs.map((doc) => doc.id), ['2026-11']);
    });

    test('offline, fails at once and erases nothing', () async {
      await repository.saveMonths('u1', key, months: [month], now: now);
      whenCalling(Invocation.method(#get, null))
          .on(firestore.doc('user/u1/financeSettings/main'))
          .thenThrow(
            FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
          );

      await expectLater(
        repository.deleteMonths('u1', [november]),
        throwsA(FinanceFailure.storage),
      );
      expect((await months('u1').get()).docs, hasLength(1));
    });
  });

  group('hasData', () {
    test('sees a month or the settings on the server', () async {
      expect(await repository.hasData('u1'), isFalse);

      await repository.saveSettings('u1', key, FinanceSettings.empty, now: now);
      expect(await repository.hasData('u1'), isTrue);
      expect(await repository.hasData('u2'), isFalse);

      await repository.saveMonths('u2', key, months: [month], now: now);
      expect(await repository.hasData('u2'), isTrue);
    });

    for (final code in ['unavailable', 'deadline-exceeded']) {
      test('without the server ($code), the first import must wait', () async {
        whenCalling(Invocation.method(#get, null))
            .on(firestore.doc('user/u1/financeSettings/main'))
            .thenThrow(
              FirebaseException(plugin: 'cloud_firestore', code: code),
            );

        await expectLater(
          repository.hasData('u1'),
          throwsA(FinanceFailure.firstImportOffline),
        );
      });
    }

    test('a server that refuses the read is not called offline', () async {
      whenCalling(Invocation.method(#get, null))
          .on(firestore.doc('user/u1/financeSettings/main'))
          .thenThrow(
            FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
            ),
          );

      await expectLater(
        repository.hasData('u1'),
        throwsA(FinanceFailure.storage),
      );
    });
  });

  test(
    'deleteAllUserData erases the months and settings of one account',
    () async {
      await repository.saveMonths('u1', key, months: [month], now: now);
      await repository.saveSettings('u1', key, FinanceSettings.empty, now: now);
      await repository.saveMonths('u2', key, months: [month], now: now);

      await repository.deleteAllUserData('u1');

      expect((await months('u1').get()).docs, isEmpty);
      expect(
        (await firestore.doc('user/u1/financeSettings/main').get()).exists,
        isFalse,
      );
      expect((await months('u2').get()).docs, hasLength(1));
    },
  );
}
