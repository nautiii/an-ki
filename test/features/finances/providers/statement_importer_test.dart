import 'dart:convert';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/data/statement_file_picker.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/domain/statement_import.dart';
import 'package:an_ki/features/finances/providers/finance_month_view.dart';
import 'package:an_ki/features/finances/providers/finance_providers.dart';
import 'package:an_ki/features/finances/providers/statement_importer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/finance_fakes.dart';

const november = MonthId(year: 2026, month: 11);
final now = DateTime(2026, 11, 29, 10);

void main() {
  late RecordingFinanceRepository repository;
  late FakeFinanceKeyStore keys;
  late FakeStatementFilePicker picker;

  ProviderContainer makeContainer({String? uid = 'u1'}) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        currentUidProvider.overrideWithValue(uid),
        financeRepositoryProvider.overrideWithValue(repository),
        financeKeyStoreProvider.overrideWithValue(keys),
        statementFilePickerProvider.overrideWithValue(picker),
        clockProvider.overrideWithValue(() => now),
        todayProvider.overrideWithValue(DateTime(2026, 11, 29)),
      ],
    );
    // L'écran ouvert : il garde les données et le contrôleur en vie.
    container
      ..listen(financeVaultProvider, (_, _) {})
      ..listen(financeSettingsProvider, (_, _) {})
      ..listen(statementImporterProvider, (_, _) {});
    return container;
  }

  Future<ImportReport?> import(ProviderContainer container) async {
    await container.read(financeVaultProvider.future);
    await container.read(financeSettingsProvider.future);
    return container.read(statementImporterProvider.notifier).pickAndImport();
  }

  setUp(() {
    repository = RecordingFinanceRepository();
    keys = FakeFinanceKeyStore();
    picker = FakeStatementFilePicker(
      bytes: utf8.encode(fictitiousEnglishStatement),
    );
  });

  test('a first import creates the key of this phone and seals the months '
      'with it', () async {
    final container = makeContainer();

    final report = await import(container);

    expect(report?.added, 2);
    expect(report?.latestMonth, november);
    final key = keys.keys['u1'];
    expect(key, isNotNull);
    expect(repository.keyId, key?.id);
    expect(repository.months.keys, [november]);
    expect(repository.savedSettings.single.lastImportAt, now);
    expect(
      container.read(statementImporterProvider),
      AsyncData<ImportReport?>(report),
    );
    expect(container.read(selectedFinanceMonthProvider), november);

    // La clé neuve ouvre les mois écrits.
    await pumpEventQueue();
    final vault = await container.read(financeVaultProvider.future);
    expect(vault.months[november]?.operations, hasLength(2));
  });

  test('importing the same statement again adds nothing', () async {
    final container = makeContainer();
    await import(container);
    await pumpEventQueue();

    final again = await import(container);

    expect(again?.added, 0);
    expect(again?.alreadyKnown, 2);
    expect(repository.savedMonths, hasLength(1));
  });

  test('a first import checks the server: data sealed elsewhere, only '
      'there, is never written over', () async {
    repository.serverOnlyData = true;
    final container = makeContainer();

    await import(container);

    expect(
      container.read(statementImporterProvider).error,
      FinanceFailure.foreignData,
    );
    expect(keys.keys, isEmpty);
    expect(repository.savedMonths, isEmpty);
  });

  test('a first import offline is refused', () async {
    repository.offline = true;
    final container = makeContainer();

    await import(container);

    expect(
      container.read(statementImporterProvider).error,
      FinanceFailure.firstImportOffline,
    );
    expect(keys.keys, isEmpty);
    expect(repository.savedMonths, isEmpty);
  });

  test('an existing key is kept', () async {
    keys.keys['u1'] = financeKey('k1');
    repository.keyId = 'k1';
    final container = makeContainer();

    await import(container);

    expect(keys.keys['u1'], financeKey('k1'));
    expect(repository.keyId, 'k1');
  });

  test('the user renouncing changes nothing', () async {
    picker.bytes = null;
    final container = makeContainer();

    expect(await import(container), isNull);

    expect(
      container.read(statementImporterProvider),
      const AsyncData<ImportReport?>(null),
    );
    expect(keys.keys, isEmpty);
    expect(repository.savedMonths, isEmpty);
  });

  test('an unknown file is a failure, and writes nothing', () async {
    picker.bytes = utf8.encode('Nom;Prénom\nLune;Léa\n');
    final container = makeContainer();

    expect(await import(container), isNull);

    expect(
      container.read(statementImporterProvider).error,
      FinanceFailure.unknownFormat,
    );
    expect(keys.keys, isEmpty);
    expect(repository.savedMonths, isEmpty);
  });

  test('a picker failure is published as is', () async {
    picker.failure = FinanceFailure.fileTooLarge;
    final container = makeContainer();

    await import(container);

    expect(
      container.read(statementImporterProvider).error,
      FinanceFailure.fileTooLarge,
    );
  });

  test('data sealed on another phone is never written over', () async {
    repository = RecordingFinanceRepository(
      months: {november: const FinanceMonth(id: november, operations: [])},
      keyId: 'other-phone',
    );
    final container = makeContainer();

    await import(container);

    expect(
      container.read(statementImporterProvider).error,
      FinanceFailure.foreignData,
    );
    expect(keys.keys, isEmpty);
    expect(repository.savedMonths, isEmpty);
  });

  test('a key that cannot be stored stops the import', () async {
    final container = makeContainer();
    await container.read(financeVaultProvider.future);
    await container.read(financeSettingsProvider.future);
    // Le stockage sécurisé lâche pendant que l'utilisateur choisit.
    keys.failure = FinanceFailure.keyStorage;

    await container.read(statementImporterProvider.notifier).pickAndImport();

    expect(
      container.read(statementImporterProvider).error,
      FinanceFailure.keyStorage,
    );
    expect(repository.savedMonths, isEmpty);
  });

  test('a write the server refuses later is published', () async {
    repository.writeFailure = FinanceFailure.storage;
    final container = makeContainer();

    final report = await import(container);
    expect(report?.added, 2);
    await pumpEventQueue();

    expect(
      container.read(statementImporterProvider).error,
      FinanceFailure.storage,
    );
  });

  test('signed out, nothing is picked', () async {
    final container = makeContainer(uid: null);

    await import(container);

    expect(
      container.read(statementImporterProvider).error,
      FinanceFailure.signedOut,
    );
    expect(picker.picks, 0);
  });
}
