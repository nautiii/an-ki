import 'package:an_ki/core/routing/app_routes.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/domain/birth_date.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/widgets/next_birthday.dart';
import 'package:an_ki/features/ideas/data/idea_repository.dart';
import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/providers/ideas_provider.dart';
import 'package:an_ki/features/ideas/widgets/ideas_hero_chip.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../support/fake_providers.dart';
import '../../../support/test_harness.dart';

const _lea = Birthday(
  id: 'lea',
  name: 'Léa',
  surname: 'Martin',
  date: BirthDate(month: 12, day: 18),
);

Idea _idea(String id, {String personId = 'lea', DateTime? givenAt}) => Idea(
  id: id,
  personId: personId,
  title: 'Idée $id',
  createdAt: DateTime(2026, 11),
  givenAt: givenAt,
);

void main() {
  Future<RecordingIdeaRepository> pump(
    WidgetTester tester, {
    List<Idea> ideas = const [],
    Exception? readFailure,
  }) async {
    final repository = RecordingIdeaRepository(ideas: ideas)
      ..readFailure = readFailure;
    await tester.pumpHarness(
      const Center(child: IdeasHeroChip(person: _lea)),
      overrides: [
        currentUidProvider.overrideWithValue('fake-uid'),
        ideaRepositoryProvider.overrideWithValue(repository),
      ],
      routes: {
        AppRoutes.person('lea'): (context) =>
            Text('Page ${GoRouterState.of(context).uri}'),
      },
    );
    await tester.pumpAndSettle();
    return repository;
  }

  test('shows from seven days before to the day before', () {
    expect(IdeasHeroChip.forHero(_lea, 0), isNull);
    expect(IdeasHeroChip.forHero(_lea, 1), isA<IdeasHeroChip>());
    expect(IdeasHeroChip.forHero(_lea, 7), isA<IdeasHeroChip>());
    expect(IdeasHeroChip.forHero(_lea, 8), isNull);
  });

  testWidgets('counts the open ideas and opens the page on them', (
    tester,
  ) async {
    await pump(
      tester,
      ideas: [
        _idea('i1'),
        _idea('i2'),
        _idea('i3'),
        // Offerte, ou pour quelqu'un d'autre : pas comptée.
        _idea('i4', givenAt: DateTime(2025, 12, 24)),
        _idea('i5', personId: 'hugo'),
      ],
    );

    expect(find.text('3\u00a0idées'), findsOneWidget);
    expect(
      find.bySemanticsLabel('3\u00a0idées de cadeau pour Léa'),
      findsOneWidget,
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    await tester.tap(find.byType(IdeasHeroChip));
    await tester.pumpAndSettle();
    expect(find.text('Page /person/lea?section=ideas'), findsOneWidget);
  });

  testWidgets('says one idea in the singular', (tester) async {
    await pump(tester, ideas: [_idea('i1')]);

    expect(find.text('1\u00a0idée'), findsOneWidget);
    expect(
      find.bySemanticsLabel('1\u00a0idée de cadeau pour Léa'),
      findsOneWidget,
    );
  });

  testWidgets('without an idea, offers to note one', (tester) async {
    await pump(tester);

    expect(find.text('Une idée de cadeau\u00a0?'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Noter une idée de cadeau pour Léa'),
      findsOneWidget,
    );
  });

  testWidgets('keeps its place while the ideas load', (tester) async {
    await tester.pumpHarness(
      const Center(child: IdeasHeroChip(person: _lea)),
      overrides: [
        currentUidProvider.overrideWithValue('fake-uid'),
        ideasProvider.overrideWithValue(const AsyncLoading()),
      ],
    );
    await tester.pump();

    expect(find.byType(InkWell), findsNothing);
    expect(tester.getSize(find.byType(IdeasHeroChip)).height, 48);
  });

  testWidgets('gives the hero its usual bottom when unavailable', (
    tester,
  ) async {
    await pump(tester, readFailure: Exception('offline'));

    expect(find.byType(InkWell), findsNothing);
    expect(
      tester.getSize(find.byType(IdeasHeroChip)).height,
      NextBirthdayExtra.emptyHeight,
    );
  });
}
