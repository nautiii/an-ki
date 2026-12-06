import 'dart:async';
import 'dart:typed_data';

import 'package:an_ki/core/services/screen_privacy_service.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/data/statement_file_picker.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_key.dart';
import 'package:an_ki/features/finances/domain/finance_lock.dart';
import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/finance_vault.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/providers/finance_lock_controller.dart';
import 'package:flutter_test/flutter_test.dart';

// Relevés fictifs : les en-têtes des deux présentations connues de
// BoursoBank, des commerçants et des montants inventés.

/// Relevé aux en-têtes anglais : une course, un salaire (novembre 2026).
const fictitiousEnglishStatement =
    'dateOp;dateVal;label;category;categoryParent;supplierFound;amount;'
    'comment;accountNum;accountLabel;accountbalance\n'
    '2026-11-27;2026-11-27;"CARTE 26/11/26 PRIMEUR DU COIN CB*0000";'
    'Fruits et légumes;Alimentation;Primeur du coin;-12,50;;00000000000;'
    'Compte courant;1 000,00\n'
    '2026-11-25;2026-11-25;VIR SALAIRE EXEMPLE SA;Salaires;Revenus;;'
    '2 100,00;;00000000000;Compte courant;1 012,50\n';

/// Relevé aux en-têtes français de 2026 : une boulangerie (novembre 2026).
const fictitiousFrenchStatement =
    'Date Opération;Date Valeur;Libellé;Libellé Suggéré;Catégorie;'
    'Catégorie Parente;Solde;Solde\n'
    '28/11/2026;28/11/2026;CARTE 27/11/26 BOULANGERIE LUNE CB*0000;'
    'Boulangerie Lune;Boulangerie;Alimentation;-4,20;995,80\n';

/// Une clé de test : son id, et des octets qui ne scellent rien de vrai.
FinanceKey financeKey(String id) => FinanceKey(
  id: id,
  bytes: Uint8List.fromList(List.filled(FinanceKey.length, id.length)),
);

/// Finances vides : aucun mois, réglages par défaut ; relève les comptes
/// effacés, et peut faire échouer l'effacement ([deletionFailure]).
class FakeFinanceRepository extends Fake implements FinanceRepository {
  final erasedUids = <String>[];
  Exception? deletionFailure;

  @override
  Stream<FinanceVault> watchMonths(String uid, FinanceKey? key) =>
      Stream.value(FinanceVault.empty);

  @override
  Stream<FinanceSettings> watchSettings(String uid, FinanceKey? key) =>
      Stream.value(FinanceSettings.empty);

  @override
  Future<void> deleteAllUserData(String uid) async {
    if (deletionFailure case final failure?) throw failure;
    erasedUids.add(uid);
  }
}

/// Finances gardées en mémoire, scellées par la clé [keyId] : une autre clé
/// ne les ouvre pas, comme le vrai dépôt. Les écritures s'appliquent tout de
/// suite et ses flux les reflètent (le cache de Firestore) ; [writeFailure]
/// fait ensuite échouer l'écriture, comme un refus du serveur.
class RecordingFinanceRepository extends FakeFinanceRepository {
  RecordingFinanceRepository({
    Map<MonthId, FinanceMonth> months = const {},
    this.keyId,
    Set<MonthId> foreign = const {},
    this._settings = FinanceSettings.empty,
    this.writeFailure,
  }) : _months = {...months},
       _foreign = {...foreign};

  /// Clé qui a scellé les mois gardés.
  String? keyId;

  /// Des données que seul le serveur a (le cache de ce téléphone est vide),
  /// vues par [hasData] ; [offline] : le serveur ne répond pas (les lectures
  /// sur le serveur échouent, rien ne s'efface).
  bool serverOnlyData = false;
  bool offline = false;

  /// Accusé du serveur que les écritures attendent, une fois appliquées au
  /// cache : un `Completer` jamais complété les laisse en attente, comme
  /// hors ligne.
  Completer<void>? serverAck;

  /// Mois scellés par un autre téléphone : illisibles quelle que soit la clé.
  final Set<MonthId> _foreign;
  Exception? writeFailure;

  final Map<MonthId, FinanceMonth> _months;
  FinanceSettings _settings;
  final _changes = StreamController<void>.broadcast(sync: true);

  /// Écritures reçues, dans l'ordre.
  final savedMonths = <List<FinanceMonth>>[];
  final deletedMonths = <MonthId>[];
  final savedSettings = <FinanceSettings>[];

  Map<MonthId, FinanceMonth> get months => Map.unmodifiable(_months);
  FinanceSettings get settings => _settings;

  FinanceVault _vault(FinanceKey? key) => key != null && key.id == keyId
      ? FinanceVault(months: {..._months}, unreadable: {..._foreign})
      : FinanceVault(
          months: const {},
          unreadable: {..._months.keys, ..._foreign},
        );

  @override
  Stream<FinanceVault> watchMonths(String uid, FinanceKey? key) async* {
    yield _vault(key);
    yield* _changes.stream.map((_) => _vault(key));
  }

  @override
  Stream<FinanceSettings> watchSettings(String uid, FinanceKey? key) async* {
    FinanceSettings read() =>
        key != null && key.id == keyId ? _settings : FinanceSettings.empty;
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  @override
  Future<void> saveMonths(
    String uid,
    FinanceKey key, {
    required Iterable<FinanceMonth> months,
    Iterable<MonthId> deleted = const [],
    required DateTime now,
  }) async {
    keyId = key.id;
    savedMonths.add(months.toList());
    deletedMonths.addAll(deleted);
    for (final month in months) {
      _months[month.id] = month;
    }
    deleted.forEach(_months.remove);
    _changes.add(null);
    await serverAck?.future;
    if (writeFailure case final failure?) throw failure;
  }

  @override
  Future<void> saveSettings(
    String uid,
    FinanceKey key,
    FinanceSettings settings, {
    required DateTime now,
  }) async {
    keyId = key.id;
    savedSettings.add(settings);
    _settings = settings;
    _changes.add(null);
    await serverAck?.future;
    if (writeFailure case final failure?) throw failure;
  }

  @override
  Future<bool> hasData(String uid) async {
    if (offline) throw FinanceFailure.firstImportOffline;
    return serverOnlyData || _months.isNotEmpty || _foreign.isNotEmpty;
  }

  @override
  Future<void> deleteMonths(String uid, Iterable<MonthId> months) async {
    if (offline) throw FinanceFailure.storage;
    if (writeFailure case final failure?) throw failure;
    deletedMonths.addAll(months);
    for (final month in months) {
      _months.remove(month);
      _foreign.remove(month);
    }
    _changes.add(null);
  }

  @override
  Future<void> erase(String uid) async {
    if (offline) throw FinanceFailure.storage;
    if (writeFailure case final failure?) throw failure;
    erasedUids.add(uid);
    serverOnlyData = false;
    _months.clear();
    _foreign.clear();
    _settings = FinanceSettings.empty;
    keyId = null;
    _changes.add(null);
  }
}

/// Clés de Finances en mémoire, par compte ; [failure] fait échouer chaque
/// appel (stockage sécurisé indisponible), [readFailure] la lecture seule
/// (une entrée abîmée, qu'un effacement fait disparaître).
class FakeFinanceKeyStore extends Fake implements FinanceKeyStore {
  FakeFinanceKeyStore({
    Map<String, FinanceKey> keys = const {},
    this.failure,
    this.readFailure,
  }) : keys = {...keys};

  final Map<String, FinanceKey> keys;
  Exception? failure;
  Exception? readFailure;

  @override
  Future<FinanceKey?> read(String uid) async {
    if (failure ?? readFailure case final error?) throw error;
    return keys[uid];
  }

  @override
  Future<void> write(String uid, FinanceKey key) async {
    if (failure case final error?) throw error;
    keys[uid] = key;
  }

  @override
  Future<void> delete(String uid) async {
    if (failure case final error?) throw error;
    keys.remove(uid);
    readFailure = null;
  }
}

/// Sélecteur de relevé : rend [bytes] (null : l'utilisateur renonce) ou
/// lève [failure] ; compte les ouvertures.
class FakeStatementFilePicker extends Fake implements StatementFilePicker {
  FakeStatementFilePicker({this.bytes, this.failure});

  Uint8List? bytes;
  Exception? failure;
  int picks = 0;

  /// Tant qu'il n'est pas complété, le sélecteur reste ouvert.
  Completer<void>? gate;

  @override
  Future<Uint8List?> pickStatement() async {
    picks++;
    if (gate case final gate?) await gate.future;
    if (failure case final error?) throw error;
    return bytes;
  }
}

/// Finances déverrouillé, sans invite : pour une feuille ouverte hors de
/// l'écran de Finances, que `FinancePopupGuard` fermerait sinon.
Object get unlockedFinanceLock => financeLockProvider.overrideWithBuild(
  (ref, notifier) => const FinanceLock(deviceSecure: true, unlocked: true),
);

/// Protection de l'écran : relève chaque demande, dans l'ordre.
class FakeScreenPrivacyService extends Fake implements ScreenPrivacyService {
  final calls = <bool>[];

  /// La fenêtre est protégée.
  bool get secured => calls.isNotEmpty && calls.last;

  @override
  Future<void> setSecure(bool secure) async => calls.add(secure);
}
