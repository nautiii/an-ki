import 'dart:math';

import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_key.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pointycastle/api.dart';
import 'package:pointycastle/macs/poly1305.dart';
import 'package:pointycastle/stream/chacha20poly1305.dart';
import 'package:pointycastle/stream/chacha7539.dart';

/// Données scellées : le nonce tiré pour elles, et le texte chiffré suivi de
/// son étiquette d'authentification.
class const SealedData({
  required final Uint8List nonce,
  required final Uint8List ciphertext,
}) {
  @override
  bool operator ==(Object other) =>
      other is SealedData &&
      listEquals(other.nonce, nonce) &&
      listEquals(other.ciphertext, ciphertext);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(nonce), Object.hashAll(ciphertext));
}

/// Chiffrement des documents de Finances : ChaCha20-Poly1305 (RFC 8439),
/// chiffrement authentifié. Un document modifié, ouvert avec une autre clé ou
/// sous d'autres données associées (un autre chemin) ne s'ouvre pas.
///
/// Choisi plutôt qu'AES-GCM, que pointycastle calcule vingt fois plus
/// lentement en Dart pur (décision D17).
class FinanceCipher {
  FinanceCipher([Random? random]) : _random = random ?? Random.secure();

  final Random _random;

  /// Longueur du nonce (RFC 8439), tiré au hasard à chaque scellement : sur
  /// 96 bits, une collision est négligeable pour quelques milliers
  /// d'écritures par clé.
  static const nonceLength = 12;

  /// Longueur de l'étiquette d'authentification, à la fin du texte chiffré.
  static const tagLength = 16;

  /// Nouvelle clé : 32 octets du générateur sûr, et un identifiant tiré de
  /// même (il ne dit rien de la clé).
  FinanceKey newKey() => FinanceKey(
    id: _randomBytes(8)
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join(),
    bytes: _randomBytes(FinanceKey.length),
  );

  /// Scelle [plaintext] avec [key], lié à [associatedData].
  SealedData seal(
    FinanceKey key,
    Uint8List plaintext,
    Uint8List associatedData,
  ) {
    final nonce = _randomBytes(nonceLength);
    return SealedData(
      nonce: nonce,
      ciphertext: chaCha20Poly1305(
        encrypt: true,
        key: key.bytes,
        nonce: nonce,
        associatedData: associatedData,
        input: plaintext,
      ),
    );
  }

  /// Ouvre [sealed] avec [key] et [associatedData]. Lève
  /// [FinanceFailure.undecryptable] si quoi que ce soit diffère.
  Uint8List open(FinanceKey key, SealedData sealed, Uint8List associatedData) {
    if (sealed.nonce.length != nonceLength ||
        sealed.ciphertext.length < tagLength) {
      throw FinanceFailure.undecryptable;
    }
    try {
      return chaCha20Poly1305(
        encrypt: false,
        key: key.bytes,
        nonce: sealed.nonce,
        associatedData: associatedData,
        input: sealed.ciphertext,
      );
    } on ArgumentError catch (_, stackTrace) {
      // Étiquette refusée (« mac check … failed ») ou données tronquées.
      Error.throwWithStackTrace(FinanceFailure.undecryptable, stackTrace);
    }
  }

  /// ChaCha20-Poly1305 en une passe. `process()` de pointycastle ne calcule
  /// ni ne vérifie l'étiquette de ce chiffrement : `processBytes` puis
  /// `doFinal`, toujours.
  @visibleForTesting
  static Uint8List chaCha20Poly1305({
    required bool encrypt,
    required Uint8List key,
    required Uint8List nonce,
    required Uint8List associatedData,
    required Uint8List input,
  }) {
    final cipher = ChaCha20Poly1305(ChaCha7539Engine(), Poly1305())
      ..init(
        encrypt,
        AEADParameters(KeyParameter(key), tagLength * 8, nonce, associatedData),
      );
    final output = Uint8List(cipher.getOutputSize(input.length));
    var length = cipher.processBytes(input, 0, input.length, output, 0);
    length += cipher.doFinal(output, length);
    return Uint8List.sublistView(output, 0, length);
  }

  Uint8List _randomBytes(int length) => Uint8List.fromList([
    for (var i = 0; i < length; i++) _random.nextInt(256),
  ]);
}

/// Chiffrement de Finances ; les tests le remplacent.
final financeCipherProvider = Provider<FinanceCipher>((ref) => FinanceCipher());
