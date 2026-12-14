import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/domain/birth_date.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/ideas/data/idea_repository.dart';
import 'package:an_ki/features/ideas/data/link_opener.dart';
import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/domain/idea_failure.dart';
import 'package:an_ki/features/ideas/providers/ideas_provider.dart';
import 'package:an_ki/features/ideas/widgets/idea_sheet.dart';
import 'package:an_ki/features/ideas/widgets/person_ideas_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';
import '../../../support/haptics.dart';
import '../../../support/test_harness.dart';

const _lea = Birthday(
  id: 'lea',
  name: 'Léa',
  surname: 'Martin',
  date: BirthDate(month: 10, day: 24),
);

final _now = DateTime(2026, 12, 10, 18);

Idea _idea(
  String id,
  String title, {
  String? url,
  int day = 1,
  DateTime? givenAt,
  String personId = 'lea',
}) => Idea(
  id: id,
  personId: personId,
  title: title,
  url: url,
  createdAt: DateTime(2026, 11, day),
  givenAt: givenAt,
);

void main() {
  late RecordingIdeaRepository repository;
  late FakeLinkOpener links;

  Future<void> pump(
    WidgetTester tester, {
    List<Object> extra = const [],
  }) async {
    await tester.pumpHarness(
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: const [PersonIdeasSection(person: _lea)],
        ),
      ),
      overrides: [
        currentUidProvider.overrideWithValue('fake-uid'),
        clockProvider.overrideWithValue(() => _now),
        ideaRepositoryProvider.overrideWithValue(repository),
        linkOpenerProvider.overrideWithValue(links),
        ...extra,
      ],
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    repository = RecordingIdeaRepository();
    links = FakeLinkOpener();
  });

  final addRow = find.text('Ajouter une idée');
  final field = find.byType(TextField);

  /// Les textes des idées ouvertes, de haut en bas.
  List<String> shownTitles(WidgetTester tester, List<String> titles) {
    final found = [
      for (final title in titles)
        if (find.text(title).evaluate().isNotEmpty)
          (title, tester.getTopLeft(find.text(title)).dy),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final (title, _) in found) title];
  }

  group('at rest', () {
    testWidgets('empty: the title, the invitation and the add row', (
      tester,
    ) async {
      await pump(tester);

      expect(find.text('Idées cadeaux'), findsOneWidget);
      expect(
        find.text('Notez ce qui ferait plaisir à Léa, toute l\'année.'),
        findsOneWidget,
      );
      expect(addRow, findsOneWidget);
      expect(find.textContaining('Déjà offert'), findsNothing);
    });

    testWidgets('shows the ideas in the order noted, a link by its domain', (
      tester,
    ) async {
      repository = RecordingIdeaRepository(
        ideas: [
          _idea('i3', 'Lampe', url: 'https://www.etsy.com/l', day: 3),
          _idea('i1', 'Théière'),
          _idea('i2', '', url: 'https://www.fnac.com/a/1', day: 2),
          _idea('x', 'Pour Tom', personId: 'tom'),
        ],
      );
      await pump(tester);

      expect(shownTitles(tester, ['Théière', 'fnac.com', 'Lampe']), [
        'Théière',
        'fnac.com',
        'Lampe',
      ]);
      expect(find.text('etsy.com'), findsOneWidget);
      expect(find.text('Pour Tom'), findsNothing);
      expect(find.byMaterialTooltip('Ouvrir le lien'), findsNWidgets(2));
      expect(find.textContaining('Notez ce qui'), findsNothing);
    });

    testWidgets('folds the given ideas, most recently given first', (
      tester,
    ) async {
      repository = RecordingIdeaRepository(
        ideas: [
          _idea('i1', 'Théière', givenAt: DateTime(2025, 12, 24)),
          _idea('i2', 'Écharpe', givenAt: DateTime(2026, 10, 24)),
          _idea('i3', 'Lampe'),
        ],
      );
      await pump(tester);

      expect(find.text('Déjà offert (2)'), findsOneWidget);
      expect(find.text('Théière'), findsNothing);

      await tester.tap(find.text('Déjà offert (2)'));
      await tester.pumpAndSettle();

      expect(shownTitles(tester, ['Écharpe', 'Théière']), [
        'Écharpe',
        'Théière',
      ]);
      expect(find.text('Décembre 2025'), findsOneWidget);
      expect(find.text('Octobre 2026'), findsOneWidget);
    });

    testWidgets('meets the tap target and label guidelines', (tester) async {
      repository = RecordingIdeaRepository(
        ideas: [
          _idea('i1', 'Lampe', url: 'https://etsy.com/l'),
          _idea('i2', 'Théière', givenAt: DateTime(2025, 12, 24)),
        ],
      );
      await pump(tester);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(find.bySemanticsLabel('Idées cadeaux'), findsOneWidget);
    });
  });

  group('adding in line', () {
    testWidgets('Enter adds the idea just above the field, which stays open', (
      tester,
    ) async {
      final haptics = recordHaptics(tester);
      repository = RecordingIdeaRepository(ideas: [_idea('i1', 'Théière')]);
      await pump(tester);

      await tester.tap(addRow);
      await tester.pumpAndSettle();
      expect(addRow, findsNothing);
      expect(find.text('Une idée ou un lien'), findsOneWidget);

      await tester.enterText(
        field,
        'Lampe de chevet https://www.etsy.com/fr/listing/1234567',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(repository.ideas.last.title, 'Lampe de chevet');
      expect(
        repository.ideas.last.url,
        'https://www.etsy.com/fr/listing/1234567',
      );
      expect(repository.ideas.last.createdAt, _now);
      expect(haptics, ['HapticFeedbackType.lightImpact']);
      // Au-dessus du champ, vidé et toujours ouvert, prêt pour la suivante.
      expect(
        tester.getTopLeft(find.text('Lampe de chevet')).dy,
        lessThan(tester.getTopLeft(field).dy),
      );
      expect(shownTitles(tester, ['Théière', 'Lampe de chevet']), [
        'Théière',
        'Lampe de chevet',
      ]);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);

      // La suivante, par ✓.
      await tester.enterText(field, 'Gants');
      await tester.pump();
      await tester.tap(find.byMaterialTooltip('Ajouter'));
      await tester.pumpAndSettle();

      expect(shownTitles(tester, ['Théière', 'Lampe de chevet', 'Gants']), [
        'Théière',
        'Lampe de chevet',
        'Gants',
      ]);
    });

    testWidgets('✓ waits for a text; an empty field folds back on blur', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(addRow);
      await tester.pumpAndSettle();

      final check = find.widgetWithIcon(IconButton, Icons.check_rounded);
      expect(tester.widget<IconButton>(check).onPressed, isNull);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(repository.calls, isEmpty);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(addRow, findsOneWidget);
    });

    testWidgets('refuses a text over 300 characters, counter from 250', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(addRow);
      await tester.pumpAndSettle();

      await tester.enterText(field, 'a' * 260);
      await tester.pump();
      expect(find.text('260/300'), findsOneWidget);

      await tester.enterText(field, 'a' * 301);
      await tester.pump();
      expect(
        find.text('300 caractères au plus, lien non compris'),
        findsOneWidget,
      );
      final check = find.widgetWithIcon(IconButton, Icons.check_rounded);
      expect(tester.widget<IconButton>(check).onPressed, isNull);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(repository.calls, isEmpty);
    });
  });

  group('sheet', () {
    setUp(() {
      repository = RecordingIdeaRepository(
        ideas: [_idea('i1', 'Lampe', url: 'https://www.etsy.com/l')],
      );
    });

    Future<void> openSheet(WidgetTester tester) async {
      await tester.tap(find.text('Lampe'));
      await tester.pumpAndSettle();
      expect(find.text('Idée pour Léa'), findsOneWidget);
    }

    testWidgets('offers Save only once the text changed', (tester) async {
      await pump(tester);
      await openSheet(tester);

      expect(find.text('Enregistrer'), findsNothing);
      final sheetField = find.widgetWithText(TextField, 'Idée');
      expect(
        tester.widget<TextField>(sheetField).controller!.text,
        'Lampe https://www.etsy.com/l',
      );

      await tester.enterText(
        sheetField,
        'Lampe en céramique https://www.etsy.com/l',
      );
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(find.text('Idée pour Léa'), findsNothing);
      expect(repository.ideas.single.title, 'Lampe en céramique');
      expect(find.text('Lampe en céramique'), findsOneWidget);
    });

    testWidgets('marks it given, with Undo', (tester) async {
      await pump(tester);
      await openSheet(tester);

      await tester.tap(find.text('Marquer comme offerte'));
      await tester.pumpAndSettle();

      expect(repository.ideas.single.givenAt, _now);
      expect(find.text('Marquée comme offerte'), findsOneWidget);
      expect(find.text('Déjà offert (1)'), findsOneWidget);

      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(repository.ideas.single.givenAt, isNull);
      expect(find.textContaining('Déjà offert'), findsNothing);
    });

    testWidgets('a given idea goes back to the ideas', (tester) async {
      repository = RecordingIdeaRepository(
        ideas: [_idea('i1', 'Théière', givenAt: DateTime(2025, 12, 24))],
      );
      await pump(tester);
      await tester.tap(find.text('Déjà offert (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Théière'));
      await tester.pumpAndSettle();

      expect(find.text('Marquer comme offerte'), findsNothing);
      await tester.tap(find.text('Remettre dans les idées'));
      await tester.pumpAndSettle();

      expect(repository.calls, ['ungiven i1']);
      expect(find.textContaining('Déjà offert'), findsNothing);
      expect(find.text('Théière'), findsOneWidget);
    });

    testWidgets('deletes it at once; Undo brings it back, unwritten', (
      tester,
    ) async {
      await pump(tester);
      await openSheet(tester);

      await tester.tap(find.text('Supprimer'));
      await tester.pumpAndSettle();

      expect(find.text('Idée supprimée'), findsOneWidget);
      expect(find.text('Lampe'), findsNothing);

      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(find.text('Lampe'), findsOneWidget);
      expect(repository.calls, isEmpty);
    });

    testWidgets('without Undo, the deletion is written', (tester) async {
      await pump(tester);
      await openSheet(tester);

      await tester.tap(find.text('Supprimer'));
      await tester.pumpAndSettle();
      // La snackbar se ferme d'elle-même.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      expect(repository.calls, ['delete i1']);
      expect(find.text('Lampe'), findsNothing);
    });

    testWidgets('opens the link, or says it could not', (tester) async {
      await pump(tester);

      await tester.tap(find.byMaterialTooltip('Ouvrir le lien'));
      await tester.pumpAndSettle();
      expect(links.opened, ['https://www.etsy.com/l']);

      links.fails = true;
      await openSheet(tester);
      expect(find.text('etsy.com'), findsNWidgets(2));
      await tester.tap(find.text('Ouvrir le lien'));
      await tester.pumpAndSettle();
      expect(find.byType(IdeaSheet), findsNothing);
      expect(find.text('Impossible d\'ouvrir ce lien'), findsOneWidget);
    });
  });

  group('opened from the hero', () {
    Future<void> pumpLongPage(WidgetTester tester, {required bool reveal}) =>
        tester.pumpHarness(
          Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(height: 2000),
                  PersonIdeasSection(person: _lea, reveal: reveal),
                  const SizedBox(height: 2000),
                ],
              ),
            ),
          ),
          overrides: [
            currentUidProvider.overrideWithValue('fake-uid'),
            clockProvider.overrideWithValue(() => _now),
            ideaRepositoryProvider.overrideWithValue(repository),
            linkOpenerProvider.overrideWithValue(links),
          ],
        );

    testWidgets('the page opens scrolled to the section', (tester) async {
      await pumpLongPage(tester, reveal: true);
      await tester.pumpAndSettle();

      final title = find.text('Idées cadeaux');
      expect(title.hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(title).dy, lessThan(100));
    });

    testWidgets('otherwise the page opens at its top', (tester) async {
      await pumpLongPage(tester, reveal: false);
      await tester.pumpAndSettle();

      expect(find.text('Idées cadeaux').hitTestable(), findsNothing);
    });
  });

  group('states', () {
    testWidgets('loading: skeleton rows, no add row yet', (tester) async {
      final never = StreamController<List<Idea>>();
      addTearDown(never.close);
      await tester.pumpHarness(
        const Scaffold(body: PersonIdeasSection(person: _lea)),
        overrides: [
          currentUidProvider.overrideWithValue('fake-uid'),
          ideasProvider.overrideWith((ref) => never.stream),
        ],
      );
      await tester.pump();

      expect(find.text('Idées cadeaux'), findsOneWidget);
      expect(addRow, findsNothing);
    });

    testWidgets('error: what happened and Retry', (tester) async {
      repository.readFailure = IdeaFailure.failed;
      await pump(tester);

      expect(find.text('Idées indisponibles pour le moment'), findsOneWidget);

      repository.readFailure = null;
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();
      expect(addRow, findsOneWidget);
    });

    testWidgets('a refused write is said', (tester) async {
      repository.failure = IdeaFailure.failed;
      await pump(tester);
      await tester.tap(addRow);
      await tester.pumpAndSettle();

      await tester.enterText(field, 'Gants');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'L\'idée n\'a pas pu être enregistrée. Vérifiez votre connexion et '
          'réessayez.',
        ),
        findsOneWidget,
      );
    });
  });
}
