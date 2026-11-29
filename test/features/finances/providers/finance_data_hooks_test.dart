import 'package:an_ki/core/providers/firebase_providers.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/providers/finance_data_hooks.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/finance_fakes.dart';

void main() {
  late FakeFinanceRepository repository;
  late FakeFinanceKeyStore keys;

  ProviderContainer makeContainer() => ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      financeRepositoryProvider.overrideWithValue(repository),
      financeKeyStoreProvider.overrideWithValue(keys),
      firestoreProvider.overrideWithValue(FakeFirebaseFirestore()),
    ],
  );

  setUp(() {
    repository = FakeFinanceRepository();
    keys = FakeFinanceKeyStore(keys: {'u1': financeKey('k1')});
  });

  test('erases the data of the account, then the key of this phone', () async {
    await makeContainer().read(financeDataEraserProvider)('u1');

    expect(repository.erasedUids, ['u1']);
    expect(keys.keys, isEmpty);
  });

  test('a key that cannot be forgotten does not stop the deletion', () async {
    keys.failure = FinanceFailure.keyStorage;

    await makeContainer().read(financeDataEraserProvider)('u1');

    expect(repository.erasedUids, ['u1']);
  });

  test('offline, fails before forgetting the key', () async {
    repository.deletionFailure = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
    );

    await expectLater(
      makeContainer().read(financeDataEraserProvider)('u1'),
      throwsA(isA<FirebaseException>()),
    );
    expect(keys.keys, isNotEmpty);
  });
}
