import 'package:an_ki/core/routing/app_routes.dart';
import 'package:an_ki/features/auth/providers/sign_up_names_provider.dart';
import 'package:an_ki/features/auth/screens/signup_screen.dart';
import 'package:an_ki/features/auth/widgets/auth_form.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/auth_overrides.dart';
import '../../../support/fake_providers.dart';
import '../../../support/test_harness.dart';

/// Bouton « S'inscrire » : null tant qu'il est désactivé.
VoidCallback? _signUp(WidgetTester tester) => tester
    .widget<FilledButton>(
      find.ancestor(
        of: find.text("S'inscrire"),
        matching: find.byType(FilledButton),
      ),
    )
    .onPressed;

Future<void> _fill(WidgetTester tester, List<String> values) async {
  for (final (index, value) in values.indexed) {
    await tester.enterText(find.byType(TextField).at(index), value);
  }
  await tester.pump();
}

void main() {
  group('SignUpScreen', () {
    testWidgets('asks the password once, eye included', (tester) async {
      await tester.pumpHarness(const SignUpScreen());
      await tester.pumpAndSettle();

      expect(find.byType(PasswordField), findsOneWidget);
      expect(find.text('Confirmation'), findsNothing);
      await _fill(tester, ['John', 'Doe', 'a@b.com']);
      expect(_signUp(tester), isNull);

      await tester.enterText(find.byType(TextField).at(3), 'secret');
      await tester.pump();
      expect(_signUp(tester), isNotNull);
    });

    testWidgets('keeps the typed names for the profile on success', (
      tester,
    ) async {
      await tester.pumpHarness(
        const SignUpScreen(),
        overrides: authOverrides(FakeAuthRepository()),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SignUpScreen)),
      );

      await tester.enterText(find.byType(TextField).at(0), 'John');
      await tester.enterText(find.byType(TextField).at(1), 'Doe');
      await tester.enterText(find.byType(TextField).at(2), 'a@b.com');
      await tester.enterText(find.byType(TextField).at(3), 'secret');
      await tester.pump();

      await tester.tap(find.text("S'inscrire").last);
      await tester.pumpAndSettle();

      // app/bootstrap créera le profil avec ces noms tels que saisis.
      expect(container.read(signUpNamesProvider), (
        name: 'John',
        surname: 'Doe',
      ));
    });

    testWidgets('shows an error SnackBar on failure', (tester) async {
      await tester.pumpHarness(
        const SignUpScreen(),
        overrides: failingAuthOverrides(),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SignUpScreen)),
      );

      await tester.enterText(find.byType(TextField).at(0), 'John');
      await tester.enterText(find.byType(TextField).at(1), 'Doe');
      await tester.enterText(find.byType(TextField).at(2), 'a@b.com');
      await tester.enterText(find.byType(TextField).at(3), 'secret');
      await tester.pump();

      await tester.tap(find.text("S'inscrire").last);
      await tester.pumpAndSettle();

      final message = find.text(
        "Quelque chose s'est mal passé. Réessayez dans un instant.",
      );
      expect(message, findsOneWidget);
      // Lisible sur le fond d'erreur.
      expect(
        tester.widget<Text>(message).style?.color,
        Theme.of(tester.element(message)).colorScheme.onError,
      );
      // Inscription ratée : rien ne doit rester pour une connexion suivante.
      expect(container.read(signUpNamesProvider), isNull);
    });

    testWidgets('waits for a complete form before « S\'inscrire »', (
      tester,
    ) async {
      final repository = FakeAuthRepository();
      await tester.pumpHarness(
        const SignUpScreen(),
        overrides: authOverrides(repository),
      );
      await tester.pumpAndSettle();

      expect(_signUp(tester), isNull);
      await tester.tap(find.text("S'inscrire"));
      // Sans nom, rien ne part, « OK » du clavier compris.
      await _fill(tester, ['John', ' ', 'a@b.com', 'secret']);
      expect(_signUp(tester), isNull);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      await tester.enterText(find.byType(TextField).at(1), 'Doe');
      await tester.pump();
      expect(_signUp(tester), isNotNull);
      expect(repository.calls, isEmpty);
    });

    testWidgets('« Suivant » walks the fields, « OK » signs up', (
      tester,
    ) async {
      final repository = FakeAuthRepository();
      await tester.pumpHarness(
        const SignUpScreen(),
        overrides: authOverrides(repository),
      );
      await tester.pumpAndSettle();
      bool hasFocus(int field) => tester
          .widget<EditableText>(
            find.descendant(
              of: find.byType(TextField).at(field),
              matching: find.byType(EditableText),
            ),
          )
          .focusNode
          .hasFocus;

      const values = ['John', 'Doe', 'a@b.com'];
      for (final (index, value) in values.indexed) {
        await tester.enterText(find.byType(TextField).at(index), value);
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pump();
        // Le champ suivant, jusqu'au mot de passe.
        expect(hasFocus(index + 1), isTrue);
      }
      await tester.enterText(find.byType(TextField).at(3), 'secret');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(repository.calls, ['signUp']);
    });

    testWidgets('lets the password manager fill and create the account', (
      tester,
    ) async {
      await tester.pumpHarness(const SignUpScreen());
      await tester.pumpAndSettle();
      final fields = tester.widgetList<TextField>(find.byType(TextField));

      expect(find.byType(AutofillGroup), findsOneWidget);
      expect(fields.map((field) => field.autofillHints), [
        [AutofillHints.givenName],
        [AutofillHints.familyName],
        [AutofillHints.email],
        [AutofillHints.newPassword],
      ]);
      expect(fields.first.textCapitalization, TextCapitalization.words);
    });

    testWidgets('meets tap target and label guidelines', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpHarness(const SignUpScreen());
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('says what the account brings, in a header', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpHarness(const SignUpScreen());
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.text('Créer un compte')),
        isSemantics(isHeader: true),
      );
      expect(
        find.text('Vos anniversaires vous suivront sur tous vos téléphones.'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('sets its question in French typography', (tester) async {
      await tester.pumpHarness(const SignUpScreen());
      await tester.pumpAndSettle();

      // Espace insécable (U+00A0) avant « ? », rien après.
      expect(find.text('Vous avez déjà un compte ?'), findsOneWidget);
    });

    testWidgets('navigates to the login route', (tester) async {
      await tester.pumpHarness(
        const SignUpScreen(),
        routes: {
          AppRoutes.login: (_) => const Scaffold(body: Text('Login Route')),
        },
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Se connecter'));
      await tester.pumpAndSettle();

      expect(find.text('Login Route'), findsOneWidget);
    });

    testWidgets('shows the whole form at once, with no intro to wait for', (
      tester,
    ) async {
      await tester.pumpHarness(const SignUpScreen());

      // Une seule image : une intro décalée laisserait ses minuteurs en
      // attente, et le test échouerait.
      expect(find.byType(TextField), findsNWidgets(4));
      expect(find.text("S'inscrire"), findsOneWidget);
    });

    testWidgets('keeps its label and disables the form while signing up', (
      tester,
    ) async {
      await tester.pumpHarness(
        const SignUpScreen(),
        overrides: loadingAuthOverrides(),
      );
      // Pas de pumpAndSettle : l'indicateur tourne tant que dure l'attente.
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final signUp = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text("S'inscrire"),
          matching: find.byType(FilledButton),
        ),
      );
      expect(signUp.onPressed, isNull);
      final signIn = tester.widget<TextButton>(
        find.ancestor(
          of: find.text('Se connecter'),
          matching: find.byType(TextButton),
        ),
      );
      expect(signIn.onPressed, isNull);
    });

    testWidgets('scrolls instead of overflowing on a small phone at 200 %', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpHarness(const SignUpScreen());
      tester.view.physicalSize = const Size(360, 640);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Se connecter'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Se connecter'), findsOneWidget);
    });

    testWidgets('stacks the first and last names at large text', (
      tester,
    ) async {
      Future<bool> namesSideBySide(double textScale) async {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        await tester.pumpHarness(const SignUpScreen());
        await tester.pumpAndSettle();
        return tester.getTopLeft(find.text('Nom')).dy ==
            tester.getTopLeft(find.text('Prénom')).dy;
      }

      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      expect(await namesSideBySide(1), isTrue);
      // Côte à côte, leurs libellés seraient coupés.
      expect(await namesSideBySide(2), isFalse);
    });
  });
}
