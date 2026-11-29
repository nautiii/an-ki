import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:an_ki/features/finances/data/finance_cipher.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_key.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List hex(String text) => Uint8List.fromList([
  for (var i = 0; i < text.length; i += 2)
    int.parse(text.substring(i, i + 2), radix: 16),
]);

String hexOf(Iterable<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

void main() {
  final cipher = FinanceCipher(Random(7));
  final key = cipher.newKey();
  final path = utf8.encode('anki-finance/v1/user/u1/financeMonths/2026-11');
  final plaintext = utf8.encode('{"ops":[]}');

  test('follows RFC 8439 (§2.8.2 test vector)', () {
    final output = FinanceCipher.chaCha20Poly1305(
      encrypt: true,
      key: hex(
        '808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f',
      ),
      nonce: hex('070000004041424344454647'),
      associatedData: hex('50515253c0c1c2c3c4c5c6c7'),
      input: utf8.encode(
        "Ladies and Gentlemen of the class of '99: If I could offer you only "
        'one tip for the future, sunscreen would be it.',
      ),
    );

    expect(hexOf(output.take(16)), 'd31a8d34648e60db7b86afbc53ef7ec2');
    expect(
      hexOf(output.skip(output.length - 16)),
      '1ae10b594f09e26a7e902ecbd0600691',
    );
  });

  test('a sealed document opens with its key and path', () {
    final sealed = cipher.seal(key, plaintext, path);

    expect(sealed.nonce, hasLength(FinanceCipher.nonceLength));
    expect(
      sealed.ciphertext,
      hasLength(plaintext.length + FinanceCipher.tagLength),
    );
    expect(cipher.open(key, sealed, path), plaintext);
  });

  test('each seal draws its own nonce', () {
    expect(
      cipher.seal(key, plaintext, path).nonce,
      isNot(cipher.seal(key, plaintext, path).nonce),
    );
  });

  test('a changed byte, another path or another key do not open', () {
    final sealed = cipher.seal(key, plaintext, path);
    final tampered = SealedData(
      nonce: sealed.nonce,
      ciphertext: Uint8List.fromList(sealed.ciphertext)..[0] ^= 1,
    );

    expect(
      () => cipher.open(key, tampered, path),
      throwsA(FinanceFailure.undecryptable),
    );
    expect(
      () => cipher.open(
        key,
        sealed,
        utf8.encode('anki-finance/v1/user/u2/financeMonths/2026-11'),
      ),
      throwsA(FinanceFailure.undecryptable),
    );
    expect(
      () => cipher.open(cipher.newKey(), sealed, path),
      throwsA(FinanceFailure.undecryptable),
    );
  });

  test('a truncated document or a short nonce do not open', () {
    final sealed = cipher.seal(key, plaintext, path);

    expect(
      () => cipher.open(
        key,
        SealedData(nonce: sealed.nonce, ciphertext: Uint8List(8)),
        path,
      ),
      throwsA(FinanceFailure.undecryptable),
    );
    expect(
      () => cipher.open(
        key,
        SealedData(nonce: Uint8List(4), ciphertext: sealed.ciphertext),
        path,
      ),
      throwsA(FinanceFailure.undecryptable),
    );
  });

  test('a new key has 32 bytes and an id that says nothing of them', () {
    final other = FinanceCipher().newKey();

    expect(key.bytes, hasLength(FinanceKey.length));
    expect(key.id, matches(RegExp(r'^[0-9a-f]{16}$')));
    expect(other, isNot(key));
    expect(key.toString(), 'FinanceKey(${key.id})');
  });
}
