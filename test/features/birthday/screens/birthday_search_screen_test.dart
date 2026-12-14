import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/data/birthday_repository.dart';
import 'package:an_ki/features/birthday/data/category_repository.dart';
import 'package:an_ki/features/birthday/domain/birth_date.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/domain/birthday_category.dart';
import 'package:an_ki/features/birthday/domain/birthday_search.dart';
import 'package:an_ki/features/birthday/providers/birthday_provider.dart';
import 'package:an_ki/features/birthday/screens/birthday_search_screen.dart';
import 'package:an_ki/features/birthday/widgets/agenda_tile.dart';
import 'package:an_ki/features/birthday/widgets/birthday_form_sheet.dart';
import 'package:an_ki/features/user/domain/user_profile.dart';
import 'package:an_ki/features/user/providers/user_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';
import '../../../support/test_harness.dart';

void main() {
  final today = DateTime(2026, 10, 12);
  const family = BirthdayCategory(id: 'fam', name: 'family', icon: 0xe1be);
  const friend = BirthdayCategory(id: 'fri', name: 'friend', icon: 0xe1bf);

  Birthday person(String id, String name, int month, [List<String>? cats]) =>
      Birthday(
        id: id,
        name: name,
        surname: 'Martin',
        date: BirthDate.fromDate(DateTime(1990, month, 20)),
        categories: cats ?? const [],
      );

  final lea = person('1', 'Léa', 10, ['fam']);
  final hugo = person('2', 'Hugo', 12, ['fri']);

  Future<void> pumpSearch(
    WidgetTester tester, {
    List<Birthday>? birthdays,
    String? initialCategoryId,
  }) async {
    await tester.pumpHarness(
      BirthdaySearchScreen(initialCategoryId: initialCategoryId),
      overrides: [
        clockProvider.overrideWithValue(() => today),
        currentUidProvider.overrideWithValue('fake-uid'),
        userProfileProvider.overrideWithValue(
          const AsyncData(
            UserProfile(id: 'fake-uid', name: 'A', surname: 'B', locale: 'fr'),
          ),
        ),
        birthdaysProvider.overrideWithValue(
          AsyncData(birthdays ?? [hugo, lea]),
        ),
        birthdayRepositoryProvider.overrideWithValue(FakeBirthdayRepository()),
        categoryRepositoryProvider.overrideWithValue(
          RecordingCategoryRepository([family, friend]),
        ),
      ],
    );
    await tester.pumpAndSettle();
  }

  List<String> listedNames(WidgetTester tester) => [
    for (final tile in tester.widgetList<AgendaTile>(find.byType(AgendaTile)))
      tile.birthday.name,
  ];

  testWidgets('lists everyone, the closest first', (tester) async {
    await pumpSearch(tester);

    expect(listedNames(tester), ['Léa', 'Hugo']);
  });

  testWidgets('narrows by name and clears in one tap', (tester) async {
    await pumpSearch(tester);

    await tester.enterText(find.byType(TextField), 'hug');
    await tester.pumpAndSettle();
    expect(listedNames(tester), ['Hugo']);

    await tester.tap(find.byMaterialTooltip('Effacer la recherche'));
    await tester.pumpAndSettle();
    expect(listedNames(tester), ['Léa', 'Hugo']);
    expect(find.byMaterialTooltip('Effacer la recherche'), findsNothing);
  });

  testWidgets('highlights the letters found, accents aside', (tester) async {
    await pumpSearch(tester);

    MatchRange? highlightOf(String name) => tester
        .widgetList<AgendaTile>(find.byType(AgendaTile))
        .firstWhere((tile) => tile.birthday.name == name)
        .highlight;
    expect(highlightOf('Léa'), isNull);

    await tester.enterText(find.byType(TextField), 'lea');
    await tester.pumpAndSettle();
    expect(listedNames(tester), ['Léa']);
    expect(highlightOf('Léa'), (start: 0, end: 3));
  });

  testWidgets('shows who was wished today, like the hero', (tester) async {
    final rose = Birthday(
      id: '3',
      name: 'Rose',
      surname: 'Martin',
      date: BirthDate.fromDate(DateTime(1990, 10, 12)),
      wishedYears: const [2026],
    );
    await pumpSearch(tester, birthdays: [hugo, lea, rose]);

    expect(listedNames(tester), ['Rose', 'Léa', 'Hugo']);
    // La coche menthe ferme l'orbite de Rose, et d'elle seule.
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(AgendaTile, 'Rose Martin'),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('filters by group, then clears the filters', (tester) async {
    await pumpSearch(tester);
    expect(find.byType(FilterChip), findsNWidgets(2));

    await tester.tap(find.widgetWithText(FilterChip, 'Famille'));
    await tester.pumpAndSettle();
    expect(listedNames(tester), ['Léa']);

    await tester.enterText(find.byType(TextField), 'hugo');
    await tester.pumpAndSettle();
    expect(find.text('Aucun résultat pour « hugo »'), findsOneWidget);

    await tester.tap(find.text('Effacer les filtres'));
    await tester.pumpAndSettle();
    expect(listedNames(tester), ['Hugo']);
  });

  testWidgets('offers to add the person nobody found', (tester) async {
    await pumpSearch(tester);

    await tester.enterText(find.byType(TextField), 'Rose Dupont');
    await tester.pumpAndSettle();
    expect(find.text('Effacer les filtres'), findsNothing);

    await tester.tap(find.text('Ajouter « Rose Dupont »'));
    await tester.pumpAndSettle();

    // Le nom cherché pré-remplit le champ unique de la feuille.
    expect(
      find.descendant(
        of: find.byType(BirthdayFormSheet),
        matching: find.widgetWithText(TextField, 'Rose Dupont'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('opened on a group, starts filtered on it', (tester) async {
    await pumpSearch(tester, initialCategoryId: 'fri');

    expect(listedNames(tester), ['Hugo']);
    expect(
      tester
          .widget<FilterChip>(find.widgetWithText(FilterChip, 'Amis'))
          .selected,
      isTrue,
    );
    expect(tester.widget<TextField>(find.byType(TextField)).autofocus, isFalse);
  });

  testWidgets('two stacked searches keep their own text and filters', (
    tester,
  ) async {
    await pumpSearch(tester);
    await tester.enterText(find.byType(TextField), 'hug');
    await tester.pumpAndSettle();

    // Une seconde recherche, ouverte sur « Famille », par-dessus.
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const BirthdaySearchScreen(initialCategoryId: 'fam'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(listedNames(tester), ['Léa']);

    navigator.pop();
    await tester.pumpAndSettle();
    expect(listedNames(tester), ['Hugo']);
    expect(
      tester
          .widget<FilterChip>(find.widgetWithText(FilterChip, 'Famille'))
          .selected,
      isFalse,
    );
  });

  testWidgets('shows no filter while a single group is used', (tester) async {
    await pumpSearch(tester, birthdays: [lea, person('2', 'Hugo', 12)]);

    expect(find.byType(FilterChip), findsNothing);
    // Créer un groupe se fait dans la feuille d'anniversaire.
    expect(find.text('Nouveau groupe'), findsNothing);
    expect(listedNames(tester), ['Léa', 'Hugo']);
  });

  testWidgets('meets tap target and label guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpSearch(tester);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });
}
