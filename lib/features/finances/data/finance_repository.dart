import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:an_ki/core/extensions/firestore_extensions.dart';
import 'package:an_ki/core/providers/firebase_providers.dart';
import 'package:an_ki/features/finances/data/finance_cipher.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_key.dart';
import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/finance_vault.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Finances d'un utilisateur dans Firestore : un document par mois
/// (`user/{uid}/financeMonths/{yyyy-MM}`) et ses réglages
/// (`user/{uid}/financeSettings/main`), chacun scellé sur le téléphone
/// ([FinanceCipher]) : Firestore et son cache hors ligne ne voient que
/// l'enveloppe `v`, `keyId`, `nonce`, `ct`, `updatedAt`. Les données
/// associées au scellement sont le chemin du document : déplacé ailleurs, il
/// ne s'ouvre plus.
///
/// Traduit les erreurs de Firestore en [FinanceFailure], sauf celles de
/// [deleteAllUserData] : la suppression du compte lit la
/// `FirebaseException` (`unavailable` : hors ligne), comme pour les autres
/// modules. Les écritures se résolvent à l'accusé du serveur : l'UI ne les
/// attend pas.
class FinanceRepository {
  FinanceRepository({required this._firestore, required this._cipher});

  final FirebaseFirestore _firestore;
  final FinanceCipher _cipher;

  /// Version de l'enveloppe et du contenu chiffré.
  static const version = 1;

  static const _server = GetOptions(source: Source.server);

  CollectionReference<Map<String, dynamic>> _months(String uid) =>
      _firestore.collection('user').doc(uid).collection('financeMonths');

  DocumentReference<Map<String, dynamic>> _settings(String uid) => _firestore
      .collection('user')
      .doc(uid)
      .collection('financeSettings')
      .doc('main');

  /// Mois du compte [uid], ouverts avec [key] (null : ce téléphone n'en a
  /// pas, tous restent illisibles). Un document déjà ouvert ne se
  /// redéchiffre pas tant qu'il n'est pas réécrit.
  Stream<FinanceVault> watchMonths(String uid, FinanceKey? key) {
    final opened = <String, (String, FinanceMonth?)>{};
    return _months(uid)
        .snapshots()
        .transform(_translateErrors())
        .map((snapshot) {
          final months = <MonthId, FinanceMonth>{};
          final unreadable = <MonthId>{};
          final present = <String>{};
          for (final doc in snapshot.docs) {
            final id = MonthId.tryParse(doc.id);
            if (id == null) continue;
            present.add(doc.id);
            final seal = _nonceOf(doc.data());
            final cached = opened[doc.id];
            final month = cached != null && cached.$1 == seal
                ? cached.$2
                : _openMonth(doc, id, key);
            opened[doc.id] = (seal, month);
            if (month == null) {
              unreadable.add(id);
            } else {
              months[id] = month;
            }
          }
          opened.removeWhere((docId, _) => !present.contains(docId));
          return FinanceVault(months: months, unreadable: unreadable);
        });
  }

  /// Réglages du compte [uid], ouverts avec [key] ; les réglages par défaut
  /// sans document, ou quand il ne s'ouvre pas ici.
  Stream<FinanceSettings> watchSettings(String uid, FinanceKey? key) =>
      _settings(uid).snapshots().transform(_translateErrors()).map((doc) {
        final payload = _open(doc, key);
        return payload == null ? FinanceSettings.empty : _settingsOf(payload);
      });

  /// Écrit [months], scellés avec [key], et efface [deleted], à [now]. Lève
  /// [FinanceFailure.storage].
  Future<void> saveMonths(
    String uid,
    FinanceKey key, {
    required Iterable<FinanceMonth> months,
    Iterable<MonthId> deleted = const [],
    required DateTime now,
  }) {
    final writes = <(DocumentReference<Map<String, dynamic>>, Uint8List?)>[
      for (final month in months)
        (_months(uid).doc(month.id.key), _monthPayload(month)),
      for (final month in deleted) (_months(uid).doc(month.key), null),
    ];
    return _guard(
      () => _firestore.writeInBatches(writes, (batch, write) {
        final (ref, payload) = write;
        if (payload == null) {
          batch.delete(ref);
        } else {
          batch.set(ref, _envelope(ref, key, payload, now));
        }
      }),
    );
  }

  /// Écrit [settings], scellés avec [key], à [now]. Lève
  /// [FinanceFailure.storage].
  Future<void> saveSettings(
    String uid,
    FinanceKey key,
    FinanceSettings settings, {
    required DateTime now,
  }) {
    final ref = _settings(uid);
    return _guard(
      () => ref.set(_envelope(ref, key, _settingsPayload(settings), now)),
    );
  }

  /// Le compte [uid] a déjà des données de Finances, lues sur le serveur :
  /// avant de créer une clé, un téléphone vérifie qu'il n'écrase pas celles
  /// d'un autre, que son cache (vide, hors ligne) ne montre pas. Lève
  /// [FinanceFailure.firstImportOffline] sans réponse du serveur (hors
  /// ligne, réseau trop lent), [FinanceFailure.storage] s'il refuse la
  /// lecture (droits).
  Future<bool> hasData(String uid) async {
    try {
      final months = await _months(uid).limit(1).get(_server);
      if (months.docs.isNotEmpty) return true;
      return (await _settings(uid).get(_server)).exists;
    } on FirebaseException catch (error, stack) {
      Error.throwWithStackTrace(
        const {'unavailable', 'deadline-exceeded'}.contains(error.code)
            ? FinanceFailure.firstImportOffline
            : FinanceFailure.storage,
        stack,
      );
    }
  }

  /// Efface les mois [months] du compte [uid] (illisibles sur ce téléphone).
  /// Le serveur est lu d'abord : hors ligne, rien ne s'efface et l'appel
  /// échoue tout de suite, au lieu d'attendre le réseau. Lève
  /// [FinanceFailure.storage].
  Future<void> deleteMonths(String uid, Iterable<MonthId> months) =>
      _guard(() async {
        await _settings(uid).get(_server);
        await _firestore.writeInBatches(
          months,
          (batch, month) => batch.delete(_months(uid).doc(month.key)),
        );
      });

  /// [deleteAllUserData] pour repartir de zéro depuis l'écran : erreurs
  /// traduites en [FinanceFailure.storage].
  Future<void> erase(String uid) => _guard(() => deleteAllUserData(uid));

  /// Efface toutes les données de Finances du compte [uid] : ses mois, puis
  /// ses réglages. Lu sur le serveur : hors ligne, rien ne commence (une
  /// `FirebaseException` `unavailable`).
  Future<void> deleteAllUserData(String uid) async {
    final months = await _months(uid).get(_server);
    await _firestore.writeInBatches([
      ...months.docs.map((doc) => doc.reference),
      _settings(uid),
    ], (batch, ref) => batch.delete(ref));
  }

  Map<String, Object> _envelope(
    DocumentReference<Map<String, dynamic>> ref,
    FinanceKey key,
    Uint8List payload,
    DateTime now,
  ) {
    final sealed = _cipher.seal(key, payload, _associatedData(ref));
    return {
      'v': version,
      'keyId': key.id,
      'nonce': Blob(sealed.nonce),
      'ct': Blob(sealed.ciphertext),
      'updatedAt': Timestamp.fromDate(now),
    };
  }

  FinanceMonth? _openMonth(
    DocumentSnapshot<Map<String, dynamic>> doc,
    MonthId id,
    FinanceKey? key,
  ) {
    final payload = _open(doc, key);
    return payload == null ? null : _monthOf(id, payload);
  }

  /// Contenu déchiffré de [doc] ; null sans document, sans clé, pour une
  /// autre clé, une autre version ou un document abîmé.
  Uint8List? _open(
    DocumentSnapshot<Map<String, dynamic>> doc,
    FinanceKey? key,
  ) {
    final data = doc.data();
    if (data == null || key == null) return null;
    if (data['v'] != version || data['keyId'] != key.id) return null;
    final nonce = data['nonce'];
    final ciphertext = data['ct'];
    if (nonce is! Blob || ciphertext is! Blob) return null;
    try {
      return _cipher.open(
        key,
        SealedData(nonce: nonce.bytes, ciphertext: ciphertext.bytes),
        _associatedData(doc.reference),
      );
    } on FinanceFailure {
      return null;
    }
  }

  /// Ce que le scellement lie au document : son chemin, préfixé.
  static Uint8List _associatedData(
    DocumentReference<Map<String, dynamic>> ref,
  ) => utf8.encode('anki-finance/v$version/${ref.path}');

  /// Marque d'une écriture : son nonce, différent à chaque scellement.
  static String _nonceOf(Map<String, dynamic>? data) =>
      switch (data?['nonce']) {
        final Blob nonce => base64Encode(nonce.bytes),
        _ => '',
      };
}

/// Finances de l'utilisateur ; les tests le remplacent.
final financeRepositoryProvider = Provider<FinanceRepository>(
  (ref) => FinanceRepository(
    firestore: ref.watch(firestoreProvider),
    cipher: ref.watch(financeCipherProvider),
  ),
);

/// Exécute [operation] en traduisant les erreurs de Firestore en
/// [FinanceFailure.storage], pile d'appels gardée.
Future<T> _guard<T>(Future<T> Function() operation) async {
  try {
    return await operation();
  } on FirebaseException catch (_, stack) {
    Error.throwWithStackTrace(FinanceFailure.storage, stack);
  }
}

StreamTransformer<T, T> _translateErrors<T>() => StreamTransformer.fromHandlers(
  handleError: (error, stack, sink) => sink.addError(
    error is FirebaseException ? FinanceFailure.storage : error,
    stack,
  ),
);

// --- Contenu chiffré : JSON, lu de façon tolérante (une clé inconnue est
// ignorée, une opération abîmée sautée). ---

Uint8List _monthPayload(FinanceMonth month) => utf8.encode(
  jsonEncode({
    'ops': [
      for (final operation in month.operations)
        {
          'id': operation.id,
          'd': operation.day.day,
          'a': operation.amountCents,
          'l': operation.label,
          'c': operation.category,
          's': ?operation.subcategory,
        },
    ],
  }),
);

FinanceMonth? _monthOf(MonthId id, Uint8List payload) {
  final decoded = _json(payload);
  if (decoded is! Map<String, Object?>) return null;
  final operations = decoded['ops'];
  return FinanceMonth(
    id: id,
    operations: [
      if (operations is List<Object?>)
        for (final entry in operations) ?_operationOf(id, entry),
    ],
  );
}

FinanceOperation? _operationOf(MonthId month, Object? entry) {
  if (entry
      case {'id': final String id, 'd': final int day, 'a': final int amount}
      when day >= 1 && day <= month.length) {
    final map = entry as Map<String, Object?>;
    final label = map['l'];
    final category = map['c'];
    final subcategory = map['s'];
    return FinanceOperation(
      id: id,
      day: DateTime(month.year, month.month, day),
      amountCents: amount,
      label: label is String ? label : '',
      category: category is String ? category : '',
      subcategory: subcategory is String ? subcategory : null,
    );
  }
  return null;
}

Uint8List _settingsPayload(FinanceSettings settings) => utf8.encode(
  jsonEncode({
    'rules': settings.labelRules,
    'excluded': settings.excludedCategories.toList()..sort(),
    'lastImport': ?settings.lastImportAt?.toIso8601String(),
  }),
);

FinanceSettings _settingsOf(Uint8List payload) {
  final decoded = _json(payload);
  if (decoded is! Map<String, Object?>) return FinanceSettings.empty;
  final rules = decoded['rules'];
  final excluded = decoded['excluded'];
  final lastImport = decoded['lastImport'];
  return FinanceSettings(
    labelRules: {
      if (rules is Map<String, Object?>)
        for (final MapEntry(:key, :value) in rules.entries)
          if (value is String) key: value,
    },
    excludedCategories: {
      if (excluded is List<Object?>)
        for (final category in excluded)
          if (category is String) category,
    },
    lastImportAt: lastImport is String ? DateTime.tryParse(lastImport) : null,
  );
}

Object? _json(Uint8List payload) {
  try {
    return jsonDecode(utf8.decode(payload));
  } on FormatException {
    return null;
  }
}
