import 'dart:async';
import 'dart:convert';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/core/routing/app_routes.dart';
import 'package:an_ki/core/services/biometric_service.dart';
import 'package:an_ki/core/services/screen_privacy_service.dart';
import 'package:an_ki/features/auth/data/auth_repository.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/data/finance_key_store.dart';
import 'package:an_ki/features/finances/data/finance_repository.dart';
import 'package:an_ki/features/finances/data/statement_file_picker.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/providers/finance_lock_controller.dart';
import 'package:an_ki/features/finances/providers/finance_providers.dart';
import 'package:an_ki/features/finances/screens/finances_screen.dart';
import 'package:an_ki/features/finances/widgets/import_result_sheet.dart';
import 'package:an_ki/features/finances/widgets/operation_sheet.dart';
import 'package:an_ki/features/user/data/user_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';
import '../../../support/finance_fakes.dart';
import '../../../support/test_harness.dart';

const november = MonthId(year: 2026, month: 11);
const october = MonthId(year: 2026, month: 10);

/// Euros tels qu'intl les écrit en français : espace insécable avant « € ».
String euros(String amount) => '$amount €';

FinanceOperation op(
  String id,
  String label,
  int day,
  int cents,
  String category, {
  int month = 11,
}) => FinanceOperation(
  id: id,
  day: DateTime(2026, month, day),
  amountCents: cents,
  label: label,
  category: category,
);

/// L'écran de Finances, montré ou caché comme un onglet.
class _Tab extends StatefulWidget {
  const _Tab();

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool visible = true;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextButton(
        onPressed: () => setState(() => visible = !visible),
        child: const Text('Basculer'),
      ),
      Expanded(
        child: TickerMode(enabled: visible, child: const FinancesScreen()),
      ),
    ],
  );
}

void main() {
  late FakeBiometricService biometrics;
  late RecordingFinanceRepository repository;
  late FakeFinanceKeyStore keys;
  late FakeStatementFilePicker picker;
  late FakeScreenPrivacyService privacy;

  Future<void> pumpScreen(
    WidgetTester tester, {
    Widget screen = const FinancesScreen(),
  }) async {
    await tester.pumpHarness(
      screen,
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        userRepositoryProvider.overrideWithValue(FakeUserRepository()),
        biometricServiceProvider.overrideWithValue(biometrics),
        financeRepositoryProvider.overrideWithValue(repository),
        financeKeyStoreProvider.overrideWithValue(keys),
        statementFilePickerProvider.overrideWithValue(picker),
        screenPrivacyServiceProvider.overrideWithValue(privacy),
        clockProvider.overrideWithValue(() => DateTime(2026, 11, 29, 10)),
        todayProvider.overrideWithValue(DateTime(2026, 11, 29)),
      ],
      routes: {AppRoutes.settings: (_) => const Text('Réglages')},
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    biometrics = FakeBiometricService();
    repository = RecordingFinanceRepository(
      months: {
        november: FinanceMonth(
          id: november,
          operations: [
            op('n1', 'Cinéma Étoile', 20, -3000, 'Loisirs'),
            op('n2', 'Primeur du coin', 12, -1250, 'Alimentation'),
            op('n3', 'Salaire Exemple', 1, 210000, 'Revenus'),
          ],
        ),
        october: FinanceMonth(
          id: october,
          operations: [
            op('o1', 'Primeur du coin', 5, -1000, 'Alimentation', month: 10),
          ],
        ),
      },
      keyId: 'k1',
    );
    keys = FakeFinanceKeyStore(keys: {'u1': financeKey('k1')});
    picker = FakeStatementFilePicker(
      bytes: utf8.encode(fictitiousEnglishStatement),
    );
    privacy = FakeScreenPrivacyService();
  });

  group('lock', () {
    testWidgets('asks once by itself, then shows the month', (tester) async {
      await pumpScreen(tester);

      expect(biometrics.deviceReasons, ['Déverrouillez Finances']);
      expect(find.text('Novembre 2026'), findsOneWidget);
    });

    testWidgets('stays locked when the prompt fails, then opens on demand', (
      tester,
    ) async {
      biometrics.deviceAuthenticates = false;
      await pumpScreen(tester);

      expect(find.text('Finances est verrouillé'), findsOneWidget);
      expect(find.text('Novembre 2026'), findsNothing);
      // Rien d'importable ni de déchiffré, verrouillé.
      expect(find.byTooltip('Importer un relevé'), findsNothing);

      biometrics.deviceAuthenticates = true;
      await tester.tap(find.text('Déverrouiller'));
      await tester.pumpAndSettle();

      expect(biometrics.deviceReasons, hasLength(2));
      expect(find.text('Novembre 2026'), findsOneWidget);
    });

    testWidgets('the lock button closes Finances', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.byTooltip('Verrouiller'));
      await tester.pumpAndSettle();

      expect(find.text('Finances est verrouillé'), findsOneWidget);
      expect(find.text('Novembre 2026'), findsNothing);
    });

    testWidgets('without a screen lock, explains and rechecks', (tester) async {
      biometrics.deviceSecure = false;
      await pumpScreen(tester);

      expect(find.text("Protégez d'abord votre téléphone"), findsOneWidget);
      expect(biometrics.deviceReasons, isEmpty);

      biometrics.deviceSecure = true;
      await tester.tap(find.text("C'est fait"));
      await tester.pumpAndSettle();

      expect(find.text('Finances est verrouillé'), findsOneWidget);
    });

    testWidgets('protects the screen while it shows', (tester) async {
      await pumpScreen(tester);

      expect(privacy.secured, isTrue);
    });

    testWidgets('another tab drops the month and its decrypted data', (
      tester,
    ) async {
      await pumpScreen(tester, screen: const _Tab());
      final container = ProviderScope.containerOf(
        tester.element(find.byType(FinancesScreen)),
      );
      expect(find.text('Novembre 2026'), findsOneWidget);

      await tester.tap(find.text('Basculer'));
      await tester.pumpAndSettle();

      expect(find.text('Novembre 2026'), findsNothing);
      expect(container.exists(financeVaultProvider), isFalse);

      await tester.tap(find.text('Basculer'));
      await tester.pumpAndSettle();

      expect(find.text('Novembre 2026'), findsOneWidget);
      // Revenu avant cinq minutes : resté ouvert, sans nouvelle invite.
      expect(biometrics.deviceReasons, hasLength(1));
    });

    testWidgets('an operation sheet closes as soon as Finances locks', (
      tester,
    ) async {
      await pumpScreen(tester);
      await tester.tap(find.text('Cinéma Étoile'));
      await tester.pumpAndSettle();
      expect(find.byType(OperationSheet), findsOneWidget);

      ProviderScope.containerOf(tester.element(find.byType(FinancesScreen)))
          .read(financeLockProvider.notifier)
          .lock();
      await tester.pumpAndSettle();

      expect(find.byType(OperationSheet), findsNothing);
      expect(find.text('Finances est verrouillé'), findsOneWidget);
    });
  });

  group('month', () {
    testWidgets('shows the spending, income, categories and operations', (
      tester,
    ) async {
      await pumpScreen(tester);

      expect(find.text('Dépensé'), findsOneWidget);
      expect(find.text(euros('42,50')), findsOneWidget);
      expect(find.text('Rentrées'), findsNWidgets(2));
      expect(find.text(euros('2 100,00')), findsOneWidget);
      expect(find.text('+${euros('2 057,50')}'), findsOneWidget);
      expect(
        find.text('${euros('10,00')} à la même date en octobre'),
        findsOneWidget,
      );
      expect(find.text('Dernier import le 29 novembre'), findsNothing);
      expect(find.text('Par catégorie'), findsOneWidget);
      expect(find.text('Loisirs'), findsWidgets);
      expect(find.text('Cinéma Étoile'), findsOneWidget);
      expect(find.text('Vendredi 20 novembre'), findsOneWidget);
    });

    testWidgets('steps to the month before and back', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.byTooltip('Mois précédent'));
      await tester.pumpAndSettle();
      expect(find.text('Octobre 2026'), findsOneWidget);
      expect(find.text('Cinéma Étoile'), findsNothing);

      await tester.tap(find.byTooltip('Mois suivant'));
      await tester.pumpAndSettle();
      expect(find.text('Novembre 2026'), findsOneWidget);
    });

    testWidgets('a category filters the operations, its chip brings all '
        'back', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.bySemanticsLabel(RegExp('^Loisirs, ')));
      await tester.pumpAndSettle();
      expect(find.byType(InputChip), findsOneWidget);
      expect(find.text('Primeur du coin'), findsNothing);
      expect(find.text('Cinéma Étoile'), findsOneWidget);

      await tester.tap(find.byTooltip('Toutes les catégories'));
      await tester.pumpAndSettle();
      expect(find.byType(InputChip), findsNothing);
      expect(find.text('Primeur du coin'), findsOneWidget);
    });

    testWidgets('an operation opens its category sheet', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.text('Cinéma Étoile'));
      await tester.pumpAndSettle();

      expect(find.byType(OperationSheet), findsOneWidget);
      expect(find.text('Catégorie'), findsOneWidget);
    });

    testWidgets('meets tap target and label guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpScreen(tester);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  group('import', () {
    testWidgets('nothing yet: invites to import, then reports and shows the '
        'month', (tester) async {
      repository = RecordingFinanceRepository();
      keys = FakeFinanceKeyStore();
      await pumpScreen(tester);

      expect(find.text('Vos dépenses, mois par mois'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Importer un relevé'));
      await tester.pumpAndSettle();

      expect(find.text('Relevé importé'), findsOneWidget);
      expect(find.text('2 nouvelles opérations'), findsOneWidget);
      await tester.tap(find.text('Voir le mois'));
      await tester.pumpAndSettle();

      expect(find.text('Novembre 2026'), findsOneWidget);
      expect(find.text('Primeur du coin'), findsOneWidget);
      expect(find.text('Dernier import le 29 novembre'), findsOneWidget);
    });

    testWidgets('a statement picked once Finances locked: a word, no report', (
      tester,
    ) async {
      await pumpScreen(tester);
      final gate = picker.gate = Completer<void>();

      await tester.tap(find.byTooltip('Importer un relevé'));
      await tester.pump();
      // Le sélecteur de fichiers ouvert plus de cinq minutes : Finances se
      // referme avant que le relevé arrive.
      ProviderScope.containerOf(tester.element(find.byType(FinancesScreen)))
          .read(financeLockProvider.notifier)
          .lock();
      gate.complete();
      await tester.pumpAndSettle();

      expect(picker.picks, 1);
      expect(find.byType(ImportResultSheet), findsNothing);
      expect(find.widgetWithText(SnackBar, 'Relevé importé'), findsOneWidget);
      expect(find.text('Finances est verrouillé'), findsOneWidget);
    });

    testWidgets('a statement that arrives on another tab: a word, no report '
        'on return', (tester) async {
      await pumpScreen(tester, screen: const _Tab());
      final gate = picker.gate = Completer<void>();

      await tester.tap(find.byTooltip('Importer un relevé'));
      await tester.pump();
      await tester.tap(find.text('Basculer'));
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();

      expect(picker.picks, 1);
      expect(find.byType(ImportResultSheet), findsNothing);
      expect(find.widgetWithText(SnackBar, 'Relevé importé'), findsOneWidget);

      await tester.tap(find.text('Basculer'));
      await tester.pumpAndSettle();

      expect(find.byType(ImportResultSheet), findsNothing);
      expect(find.text('Novembre 2026'), findsOneWidget);
    });

    testWidgets('a file that is not a statement says why', (tester) async {
      picker.failure = FinanceFailure.unknownFormat;
      await pumpScreen(tester);

      await tester.tap(find.byTooltip('Importer un relevé'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining("Ce fichier n'est pas un relevé BoursoBank"),
        findsOneWidget,
      );
    });
  });

  group('states', () {
    testWidgets('data from another phone: erases it after a confirmation', (
      tester,
    ) async {
      keys = FakeFinanceKeyStore();
      await pumpScreen(tester);

      expect(
        find.text('Opérations chiffrées sur un autre téléphone'),
        findsOne,
      );
      await tester.tap(find.text('Effacer et recommencer'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Effacer'));
      await tester.pumpAndSettle();

      expect(repository.erasedUids, ['u1']);
      expect(find.text('Vos dépenses, mois par mois'), findsOneWidget);
    });

    testWidgets('the erase confirmation closes when Finances locks', (
      tester,
    ) async {
      keys = FakeFinanceKeyStore();
      await pumpScreen(tester);
      await tester.tap(find.text('Effacer et recommencer'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      ProviderScope.containerOf(tester.element(find.byType(FinancesScreen)))
          .read(financeLockProvider.notifier)
          .lock();
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(repository.erasedUids, isEmpty);
    });

    testWidgets('a key that cannot be read says so and retries', (
      tester,
    ) async {
      keys.failure = FinanceFailure.keyStorage;
      await pumpScreen(tester);

      expect(find.text('Finances indisponible'), findsOneWidget);

      keys.failure = null;
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();

      expect(find.text('Novembre 2026'), findsOneWidget);
    });

    testWidgets('a key that cannot be read at all: starts over after a '
        'confirmation', (tester) async {
      keys.readFailure = FinanceFailure.keyStorage;
      await pumpScreen(tester);

      await tester.tap(find.text('Effacer et recommencer'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Effacer'));
      await tester.pumpAndSettle();

      expect(repository.erasedUids, ['u1']);
      expect(find.text('Vos dépenses, mois par mois'), findsOneWidget);
    });

    testWidgets('months sealed elsewhere next to readable ones are '
        'flagged', (tester) async {
      repository = RecordingFinanceRepository(
        months: {
          november: FinanceMonth(
            id: november,
            operations: [op('n1', 'Cinéma Étoile', 20, -3000, 'Loisirs')],
          ),
        },
        keyId: 'k1',
        foreign: {october},
      );
      await pumpScreen(tester);

      expect(
        find.text('1 mois chiffré sur un autre téléphone, illisible ici'),
        findsOneWidget,
      );
    });
  });
}
