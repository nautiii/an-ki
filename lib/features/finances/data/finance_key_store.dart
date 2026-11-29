import 'dart:convert';

import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_key.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Clés de Finances, rangées sur ce téléphone seulement : dans son stockage
/// sécurisé (Keystore Android, trousseau iOS), une entrée par compte
/// (`finance_key_<uid>`, un JSON `{id, key}`). Elles ne partent jamais vers
/// Firestore ; un autre compte du téléphone ne lit pas celle-ci.
class FinanceKeyStore {
  const FinanceKeyStore(this._storage);

  final FlutterSecureStorage _storage;

  static String _entry(String uid) => 'finance_key_$uid';

  /// Clé du compte [uid] sur ce téléphone ; null s'il n'en a pas. Lève
  /// [FinanceFailure.keyStorage] quand le stockage ne répond pas ou que
  /// l'entrée est abîmée : mieux vaut s'arrêter que créer une autre clé, qui
  /// rendrait les documents illisibles.
  Future<FinanceKey?> read(String uid) async {
    final String? raw;
    try {
      raw = await _storage.read(key: _entry(uid));
    } on Exception catch (_, stackTrace) {
      Error.throwWithStackTrace(FinanceFailure.keyStorage, stackTrace);
    }
    if (raw == null) return null;
    final key = _keyOf(raw);
    if (key == null) throw FinanceFailure.keyStorage;
    return key;
  }

  /// Range [key] pour le compte [uid]. Lève [FinanceFailure.keyStorage].
  Future<void> write(String uid, FinanceKey key) => _guard(
    () => _storage.write(
      key: _entry(uid),
      value: jsonEncode({'id': key.id, 'key': base64Encode(key.bytes)}),
    ),
  );

  /// Oublie la clé du compte [uid] sur ce téléphone. Lève
  /// [FinanceFailure.keyStorage].
  Future<void> delete(String uid) =>
      _guard(() => _storage.delete(key: _entry(uid)));

  static Future<void> _guard(Future<void> Function() operation) async {
    try {
      await operation();
    } on Exception catch (_, stackTrace) {
      Error.throwWithStackTrace(FinanceFailure.keyStorage, stackTrace);
    }
  }

  static FinanceKey? _keyOf(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded case {'id': final String id, 'key': final String key}) {
        final bytes = base64Decode(key);
        if (id.isEmpty || bytes.length != FinanceKey.length) return null;
        return FinanceKey(id: id, bytes: Uint8List.fromList(bytes));
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// Stockage sécurisé des clés de Finances, à part du reste de l'app
/// (`storageNamespace` : ses propres préférences et alias du Keystore). Sur
/// Android, une erreur de lecture n'efface rien (`resetOnError: false`, le
/// défaut efface tout le stockage) : elle remonte en
/// [FinanceFailure.keyStorage] au lieu de faire perdre la seule copie de la
/// clé en silence.
const financeKeyStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(
    resetOnError: false,
    storageNamespace: 'anki_finance',
  ),
);

/// Clés de Finances de ce téléphone ; les tests le remplacent.
final financeKeyStoreProvider = Provider<FinanceKeyStore>(
  (ref) => const FinanceKeyStore(financeKeyStorage),
);
