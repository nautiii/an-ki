import 'package:flutter/foundation.dart';

/// Clé qui scelle les documents de Finances d'un compte, gardée sur ce
/// téléphone seulement. Son [id] voyage avec chaque document : une autre clé
/// se reconnaît sans essayer de déchiffrer.
class const FinanceKey({
  required final String id,
  required final Uint8List bytes,
}) {
  /// Longueur d'une clé ChaCha20-Poly1305 (RFC 8439), en octets.
  static const length = 32;

  @override
  bool operator ==(Object other) =>
      other is FinanceKey && other.id == id && listEquals(other.bytes, bytes);

  @override
  int get hashCode => Object.hash(id, Object.hashAll(bytes));

  /// Jamais les octets de la clé dans un log.
  @override
  String toString() => 'FinanceKey($id)';
}
