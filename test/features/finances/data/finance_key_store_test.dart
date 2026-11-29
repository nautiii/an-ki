import 'dart:convert';
import 'dart:typed_data';

import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_key.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/platform_mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBiometricChannels channels;
  const store = FinanceKeyStore(FlutterSecureStorage());
  final key = FinanceKey(
    id: 'k1',
    bytes: Uint8List.fromList(List.generate(32, (index) => index)),
  );

  setUp(() {
    channels = FakeBiometricChannels()..install();
    addTearDown(channels.uninstall);
  });

  test('a read error never erases the key, and the storage is apart', () {
    final options = financeKeyStorage.aOptions.toMap();

    expect(options['resetOnError'], 'false');
    expect(options['storageNamespace'], 'anki_finance');
  });

  test('an account without a key reads none', () async {
    expect(await store.read('u1'), isNull);
  });

  test('writes, reads and forgets the key of one account', () async {
    await store.write('u1', key);
    expect(channels.storage.keys, ['finance_key_u1']);
    expect(await store.read('u1'), key);
    expect(await store.read('u2'), isNull);

    await store.delete('u1');
    expect(await store.read('u1'), isNull);
  });

  test('a damaged entry is a failure, never a missing key', () async {
    for (final raw in [
      'not json',
      jsonEncode({'id': 'k1'}),
      jsonEncode({
        'id': 'k1',
        'key': base64Encode([1, 2, 3]),
      }),
      jsonEncode({'id': '', 'key': base64Encode(List.filled(32, 0))}),
    ]) {
      channels.storage['finance_key_u1'] = raw;
      await expectLater(
        store.read('u1'),
        throwsA(FinanceFailure.keyStorage),
        reason: raw,
      );
    }
  });

  test('a storage failure is a failure, never a missing key', () async {
    channels.storageFails = true;

    await expectLater(store.read('u1'), throwsA(FinanceFailure.keyStorage));
    await expectLater(
      store.write('u1', key),
      throwsA(FinanceFailure.keyStorage),
    );
    await expectLater(store.delete('u1'), throwsA(FinanceFailure.keyStorage));
  });
}
