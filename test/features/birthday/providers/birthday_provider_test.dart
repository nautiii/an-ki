import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/data/birthday_repository.dart';
import 'package:an_ki/features/birthday/domain/agenda.dart';
import 'package:an_ki/features/birthday/domain/birth_date.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/domain/birthday_category.dart';
import 'package:an_ki/features/birthday/domain/wish_suggestions.dart';
import 'package:an_ki/features/birthday/providers/birthday_provider.dart';
import 'package:an_ki/features/birthday/providers/category_provider.dart';
import 'package:an_ki/features/user/data/user_repository.dart';
import 'package:an_ki/features/user/domain/user_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

/// Session pilotable par le test (connexion, changement de compte…).
final _session = NotifierProvider<_Session, String?>(_Session.new);

class _Session extends Notifier<String?> {
  @override
  String? build() => 'u1';

  void signIn(String? uid) => state = uid;
}

/// Jour des tests : le 16 octobre 2026, jamais celui de l'exécution.
final _today = DateTime(2026, 10, 16);

/// Jour courant pilotable par le test, sans minuterie de minuit.
final _day = NotifierProvider<_Day, DateTime>(_Day.new);

class _Day extends Notifier<DateTime> {
  @override
  DateTime build() => _today;

  void next() => state = DateTime(state.year, state.month, state.day + 1);
}

/// Profils servis par compte : celui d'un compte peut tarder ([StreamController]).
class _PerAccountUsers extends FakeUserRepository {
  _PerAccountUsers(this.profiles);

  final Map<String, Stream<UserProfile?>> profiles;

  @override
  Stream<UserProfile?> watchUser(String uid) =>
      profiles[uid] ?? Stream.value(null);
}

class _ErroringBirthdayRepository extends FakeBirthdayRepository {
  @override
  Stream<List<Birthday>> watchBirthdays(String uid, {bool legacy = false}) =>
      Stream.error(Exception('stream failed'));
}

/// Anniversaire dont la date tombe [daysAhead] jours de calendrier après
/// [_today].
Birthday _relative(
  int daysAhead, {
  required String id,
  required String name,
  required String surname,
  List<String> categories = const [],
}) {
  final target = DateTime(_today.year, _today.month, _today.day + daysAhead);
  return Birthday(
    id: id,
    name: name,
    surname: surname,
    date: BirthDate.fromDate(DateTime(1990, target.month, target.day)),
    categories: categories,
  );
}

void main() {
  final SearchScope scope = (token: Object(), initialCategoryId: null);

  ProviderContainer sessionContainer(
    FakeBirthdayRepository repository, {
    UserRepository? users,
  }) => ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      birthdayRepositoryProvider.overrideWithValue(repository),
      userRepositoryProvider.overrideWithValue(
        users ?? RecordingUserRepository(),
      ),
      currentUidProvider.overrideWith((ref) => ref.watch(_session)),
    ],
  );

  const unmarked = UserProfile(id: 'u1', name: '', surname: '');
  const marked = UserProfile(
    id: 'u1',
    name: '',
    surname: '',
    migrations: {'m10'},
  );

  group('legacyBirthdaysProvider', () {
    test('is true without a profile', () async {
      final container = sessionContainer(RecordingBirthdayRepository());

      container.listen(legacyBirthdaysProvider, (_, _) {});
      expect(await container.read(legacyBirthdaysProvider.future), isTrue);
    });

    test('is true with a profile without m10', () async {
      final container = sessionContainer(
        RecordingBirthdayRepository(),
        users: RecordingUserRepository(stored: unmarked),
      );

      container.listen(legacyBirthdaysProvider, (_, _) {});
      expect(await container.read(legacyBirthdaysProvider.future), isTrue);
    });

    test('is false with a profile that has m10', () async {
      final container = sessionContainer(
        RecordingBirthdayRepository(),
        users: RecordingUserRepository(stored: marked),
      );

      container.listen(legacyBirthdaysProvider, (_, _) {});
      expect(await container.read(legacyBirthdaysProvider.future), isFalse);
    });
  });

  group('birthdaysProvider and the M10 path', () {
    test('switching straight to another account waits for its profile, '
        'then reads where it says', () async {
      final repo = RecordingBirthdayRepository();
      final nextProfile = StreamController<UserProfile?>();
      addTearDown(nextProfile.close);
      final container = sessionContainer(
        repo,
        users: _PerAccountUsers({
          'u1': Stream.value(marked),
          'u2': nextProfile.stream,
        }),
      );
      container.listen(birthdaysProvider, (_, _) {});
      await container.read(birthdaysProvider.future);

      container.read(_session.notifier).signIn('u2');
      await pumpEventQueue();
      // Le marqueur de u1 ne vaut pas pour u2.
      expect(repo.watchedUids, ['u1']);

      nextProfile.add(const UserProfile(id: 'u2', name: '', surname: ''));
      await pumpEventQueue();

      expect(repo.watchedUids, ['u1', 'u2']);
      expect(repo.watchedLegacy, [false, true]);
    });

    test('never reads a path for the next account before its own profile '
        'says which', () async {
      final repo = RecordingBirthdayRepository();
      final nextProfile = StreamController<UserProfile?>();
      addTearDown(nextProfile.close);
      final container = sessionContainer(
        repo,
        users: _PerAccountUsers({
          'u1': Stream.value(marked),
          'u2': nextProfile.stream,
        }),
      );
      container.listen(birthdaysProvider, (_, _) {});
      await container.read(birthdaysProvider.future);
      expect(repo.watchedLegacy, [false]);

      container.read(_session.notifier).signIn(null);
      await pumpEventQueue();
      container.read(_session.notifier).signIn('u2');
      await pumpEventQueue();
      // Profil de u2 pas encore arrivé : rien n'est lu pour lui, surtout
      // pas l'ancienne collection, restée en place.
      expect(repo.watchedUids, ['u1']);

      nextProfile.add(
        const UserProfile(id: 'u2', name: '', surname: '', migrations: {'m10'}),
      );
      await pumpEventQueue();

      expect(repo.watchedUids, ['u1', 'u2']);
      expect(repo.watchedLegacy, [false, false]);
    });

    test('watches the old path, then re-subscribes to the new one once '
        'the marker appears', () async {
      final repo = RecordingBirthdayRepository();
      final users = RecordingUserRepository(stored: unmarked);
      final container = sessionContainer(repo, users: users);
      container.listen(birthdaysProvider, (_, _) {});
      await container.read(birthdaysProvider.future);
      expect(repo.watchedLegacy, [true]);

      await users.recordMigration('u1', 'm10');
      await pumpEventQueue();

      expect(repo.watchedLegacy, [true, false]);
      expect(repo.watchedUids, ['u1', 'u1']);
    });

    test('watches the new path straight away for a migrated account', () async {
      final repo = RecordingBirthdayRepository();
      final container = sessionContainer(
        repo,
        users: RecordingUserRepository(stored: marked),
      );
      container.listen(birthdaysProvider, (_, _) {});

      await container.read(birthdaysProvider.future);

      expect(repo.watchedLegacy, [false]);
    });

    test('does not re-subscribe on a profile change that leaves migrations '
        'alone', () async {
      final repo = RecordingBirthdayRepository();
      final users = RecordingUserRepository(stored: unmarked);
      final container = sessionContainer(repo, users: users);
      container.listen(birthdaysProvider, (_, _) {});
      await container.read(birthdaysProvider.future);

      await users.setQuickAddPreferred('u1', quickAdd: true);
      await pumpEventQueue();

      expect(repo.watchedLegacy, [true]);
    });
  });

  group('birthdaysProvider', () {
    test('streams the birthdays of the signed-in user', () async {
      final repo = RecordingBirthdayRepository(
        initial: [_relative(5, id: '1', name: 'A', surname: 'B')],
      );
      final container = sessionContainer(repo);
      container.listen(birthdaysProvider, (_, _) {});

      final birthdays = await container.read(birthdaysProvider.future);

      expect(birthdays.single.id, '1');
      expect(repo.watchedUids, ['u1']);
    });

    test('follows the session without manual reset', () async {
      final repo = RecordingBirthdayRepository(
        initial: [_relative(5, id: '1', name: 'A', surname: 'B')],
      );
      final container = sessionContainer(repo);
      container.listen(birthdaysProvider, (_, _) {});
      await container.read(birthdaysProvider.future);

      container.read(_session.notifier).signIn('u2');
      await container.read(birthdaysProvider.future);
      expect(repo.watchedUids, ['u1', 'u2']);

      container.read(_session.notifier).signIn(null);
      expect(await container.read(birthdaysProvider.future), isEmpty);
      expect(repo.watchedUids, ['u1', 'u2']);
    });

    test('loading lasts until the first list, list empty on error', () async {
      final container = sessionContainer(_ErroringBirthdayRepository());
      container.listen(birthdaysProvider, (_, _) {});

      expect(container.read(birthdaysLoadingProvider), isTrue);
      await Future<void>.delayed(Duration.zero);

      expect(container.read(birthdaysProvider).hasError, isTrue);
      expect(container.read(birthdaysLoadingProvider), isFalse);
      expect(container.read(birthdaysListProvider), isEmpty);
    });

    test('loading ends with the first list', () async {
      final container = sessionContainer(RecordingBirthdayRepository());
      container.listen(birthdaysProvider, (_, _) {});

      await container.read(birthdaysProvider.future);

      expect(container.read(birthdaysLoadingProvider), isFalse);
    });
  });

  group('Derived providers', () {
    late Birthday near;
    late Birthday mid;
    late Birthday far;

    ProviderContainer containerWith(List<Birthday> birthdays) =>
        ProviderContainer.test(
          overrides: [
            birthdaysProvider.overrideWithValue(AsyncData(birthdays)),
            currentUidProvider.overrideWithValue('u1'),
            todayProvider.overrideWithValue(_today),
          ],
        );

    setUp(() {
      near = _relative(
        5,
        id: 'near',
        name: 'Alice',
        surname: 'Wonderland',
        categories: const ['cat1'],
      );
      mid = _relative(
        30,
        id: 'mid',
        name: 'Bob',
        surname: 'Builder',
        categories: const ['cat1', 'cat2'],
      );
      far = _relative(
        60,
        id: 'far',
        name: 'Charlie',
        surname: 'Chocolate',
        categories: const ['cat2'],
      );
    });

    test('nextBirthdaysProvider returns the closest birthday', () {
      final container = containerWith([far, near, mid]);

      final next = container.read(nextBirthdaysProvider);

      expect(next.map((b) => b.id), ['near']);
    });

    test('wishSuggestionsProvider takes the tone of predefined groups', () {
      // Les ids des groupes prédéfinis sont quelconques : c'est le nom qui
      // compte, et seulement dans la collection partagée.
      const hugo = Birthday(
        id: 'hugo',
        name: 'Hugo',
        surname: '',
        date: BirthDate(year: 1993, month: 10, day: 16),
        categories: ['c1', 'mine'],
      );
      final container = ProviderContainer.test(
        overrides: [
          todayProvider.overrideWith((ref) => ref.watch(_day)),
          sharedCategoriesProvider.overrideWithValue(
            const AsyncData([
              BirthdayCategory(id: 'c1', name: 'colleague', icon: 0),
            ]),
          ),
        ],
      );
      container.listen(wishSuggestionsProvider(hugo), (_, _) {});

      expect(
        container
            .read(wishSuggestionsProvider(hugo))
            .cast<TemplateWish>()
            .map((s) => (s.circle, s.tone)),
        [
          (WishCircle.work, WishTone.short),
          (WishCircle.work, WishTone.warm),
          (WishCircle.work, WishTone.warm),
        ],
      );
    });

    test('wishSuggestionsProvider: a private group named like a predefined '
        'one stays neutral', () {
      const hugo = Birthday(
        id: 'hugo',
        name: 'Hugo',
        surname: '',
        date: BirthDate(year: 1993, month: 10, day: 16),
        categories: ['mine'],
      );
      final container = ProviderContainer.test(
        overrides: [
          todayProvider.overrideWith((ref) => ref.watch(_day)),
          sharedCategoriesProvider.overrideWithValue(const AsyncData([])),
          ownCategoriesProvider.overrideWithValue(
            const AsyncData([
              BirthdayCategory(id: 'mine', name: 'colleague', icon: 0),
            ]),
          ),
        ],
      );
      container.listen(wishSuggestionsProvider(hugo), (_, _) {});

      expect(
        container
            .read(wishSuggestionsProvider(hugo))
            .cast<TemplateWish>()
            .every((s) => s.circle == WishCircle.other),
        isTrue,
      );
    });

    test('wishSuggestionsProvider follows the day', () {
      // _day commence le 16 octobre 2026 : le jour J de Léa, puis le lendemain.
      const lea = Birthday(
        id: 'lea',
        name: 'Léa',
        surname: '',
        date: BirthDate(year: 1996, month: 10, day: 16),
      );
      final container = ProviderContainer.test(
        overrides: [
          todayProvider.overrideWith((ref) => ref.watch(_day)),
          sharedCategoriesProvider.overrideWithValue(const AsyncData([])),
        ],
      );
      container.listen(wishSuggestionsProvider(lea), (_, _) {});

      expect(
        container.read(wishSuggestionsProvider(lea)).first,
        const MilestoneWish(age: 30, circle: WishCircle.other),
      );

      container.read(_day.notifier).next();
      expect(
        container
            .read(wishSuggestionsProvider(lea))
            .every((s) => s is TemplateWish && s.belated),
        isTrue,
      );
    });

    test('belatedBirthdaysProvider keeps yesterday, one day only', () {
      // _day commence le 16 octobre 2026.
      Birthday bornOn(String id, int day) => Birthday(
        id: id,
        name: id,
        surname: '',
        date: BirthDate(month: 10, day: day),
      );
      final container = ProviderContainer.test(
        overrides: [
          birthdaysProvider.overrideWithValue(
            AsyncData([bornOn('today', 16), bornOn('yesterday', 15)]),
          ),
          currentUidProvider.overrideWithValue('u1'),
          todayProvider.overrideWith((ref) => ref.watch(_day)),
        ],
      );
      container.listen(belatedBirthdaysProvider, (_, _) {});

      expect(container.read(belatedBirthdaysProvider).map((b) => b.id), [
        'yesterday',
      ]);

      // Le lendemain, la veille passe et le jour J devient « hier ».
      container.read(_day.notifier).next();
      expect(container.read(belatedBirthdaysProvider).map((b) => b.id), [
        'today',
      ]);

      // Supprimé, avec « Annuler » encore possible : plus de rappel.
      container.read(pendingDeletionsProvider.notifier).hide('today');
      expect(container.read(belatedBirthdaysProvider), isEmpty);
    });

    test('agendaProvider leaves the hero out and groups the rest', () {
      final soon = _relative(6, id: 'soon', name: 'Dan', surname: 'Brown');
      final container = containerWith([far, near, mid, soon]);

      final agenda = container.read(agendaProvider);

      expect(agenda.first.period, const AgendaSoon());
      expect(agenda.first.birthdays.map((b) => b.id), ['soon']);
      expect(
        [
          for (final section in agenda)
            for (final b in section.birthdays) b.id,
        ],
        ['soon', 'mid', 'far'],
      );
    });

    test('birthdaySearchResultsProvider searches everyone, by proximity', () {
      final container = containerWith([far, near, mid]);
      container.listen(birthdaySearchResultsProvider(scope), (_, _) {});

      expect(
        container.read(birthdaySearchResultsProvider(scope)).map((b) => b.id),
        ['near', 'mid', 'far'],
      );

      container.read(birthdaySearchProvider(scope).notifier).update('alice');
      expect(
        container.read(birthdaySearchResultsProvider(scope)).map((b) => b.id),
        ['near'],
      );

      container.read(birthdaySearchProvider(scope).notifier).update('');
      container
          .read(birthdayCategoryFilterProvider(scope).notifier)
          .toggle('cat2');
      expect(
        container.read(birthdaySearchResultsProvider(scope)).map((b) => b.id),
        ['mid', 'far'],
      );
    });
  });

  group('Pending deletions', () {
    final lea = Birthday(
      id: 'lea',
      name: 'Léa',
      surname: 'Martin',
      date: BirthDate.fromDate(DateTime(1990, 3, 12)),
    );
    final hugo = Birthday(
      id: 'hugo',
      name: 'Hugo',
      surname: 'Bernard',
      date: BirthDate.fromDate(DateTime(1990, 6)), // 1er juin
    );

    test('hide a birthday everywhere until it is restored', () async {
      final container = sessionContainer(
        RecordingBirthdayRepository(initial: [lea, hugo]),
      );
      container.listen(birthdaysListProvider, (_, _) {});
      container.listen(birthdaysProvider, (_, _) {});
      await container.read(birthdaysProvider.future);
      final pending = container.read(pendingDeletionsProvider.notifier);

      pending.hide('lea');
      expect(container.read(birthdaysListProvider), [hugo]);

      pending.restore('lea');
      expect(container.read(birthdaysListProvider), [lea, hugo]);
    });

    test('start empty again when the user changes', () {
      final container = sessionContainer(RecordingBirthdayRepository());
      container.listen(pendingDeletionsProvider, (_, _) {});
      container.read(pendingDeletionsProvider.notifier).hide('lea');

      container.read(_session.notifier).signIn('u2');

      expect(container.read(pendingDeletionsProvider), isEmpty);
    });
  });

  group('birthdayByIdProvider', () {
    final lea = Birthday(
      id: 'lea',
      name: 'Léa',
      surname: 'Martin',
      date: BirthDate.fromDate(DateTime(1990, 3, 12)),
    );

    test('finds the person once the list arrives', () async {
      final container = sessionContainer(
        RecordingBirthdayRepository(initial: [lea]),
      );
      container.listen(birthdayByIdProvider('lea'), (_, _) {});

      expect(container.read(birthdayByIdProvider('lea')).isLoading, isTrue);
      await container.read(birthdaysProvider.future);

      expect(
        container.read(birthdayByIdProvider('lea')),
        AsyncData<Birthday?>(lea),
      );
      expect(
        container.read(birthdayByIdProvider('unknown')),
        const AsyncData<Birthday?>(null),
      );
    });

    test('loses the person while a deletion is pending', () async {
      final container = sessionContainer(
        RecordingBirthdayRepository(initial: [lea]),
      );
      container.listen(birthdayByIdProvider('lea'), (_, _) {});
      await container.read(birthdaysProvider.future);

      container.read(pendingDeletionsProvider.notifier).hide('lea');

      expect(container.read(birthdayByIdProvider('lea')).value, isNull);
    });

    test('carries the error of the list', () async {
      final container = sessionContainer(_ErroringBirthdayRepository());
      container.listen(birthdayByIdProvider('lea'), (_, _) {});
      await expectLater(
        container.read(birthdaysProvider.future),
        throwsA(anything),
      );

      expect(container.read(birthdayByIdProvider('lea')).hasError, isTrue);
    });
  });

  group('celebratedTodayProvider', () {
    ProviderContainer celebrationContainer() => ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        currentUidProvider.overrideWith((ref) => ref.watch(_session)),
        todayProvider.overrideWith((ref) => ref.watch(_day)),
      ],
    );

    test('remembers whose petals already fell', () {
      final container = celebrationContainer();
      container.listen(celebratedTodayProvider, (_, _) {});

      container.read(celebratedTodayProvider.notifier).add('lea');

      expect(container.read(celebratedTodayProvider), {'lea'});
    });

    test('starts empty again the next day', () {
      final container = celebrationContainer();
      container.listen(celebratedTodayProvider, (_, _) {});
      container.read(celebratedTodayProvider.notifier).add('lea');

      container.read(_day.notifier).next();

      expect(container.read(celebratedTodayProvider), isEmpty);
    });

    test('starts empty again when the user changes', () {
      final container = celebrationContainer();
      container.listen(celebratedTodayProvider, (_, _) {});
      container.read(celebratedTodayProvider.notifier).add('lea');

      container.read(_session.notifier).signIn('u2');

      expect(container.read(celebratedTodayProvider), isEmpty);
    });
  });

  group('Search and category filter notifiers', () {
    test('they expose and update their value', () {
      final container = sessionContainer(RecordingBirthdayRepository());
      container.listen(birthdaySearchProvider(scope), (_, _) {});
      container.listen(birthdayCategoryFilterProvider(scope), (_, _) {});

      expect(container.read(birthdaySearchProvider(scope)), '');
      container.read(birthdaySearchProvider(scope).notifier).update('x');
      expect(container.read(birthdaySearchProvider(scope)), 'x');

      final filters = container.read(
        birthdayCategoryFilterProvider(scope).notifier,
      );
      expect(container.read(birthdayCategoryFilterProvider(scope)), isEmpty);
      filters
        ..toggle('a')
        ..toggle('b');
      expect(container.read(birthdayCategoryFilterProvider(scope)), ['a', 'b']);
      filters.toggle('a');
      expect(container.read(birthdayCategoryFilterProvider(scope)), ['b']);
      filters.clear();
      expect(container.read(birthdayCategoryFilterProvider(scope)), isEmpty);
    });

    test('the filter starts on the opening group, each screen on its own', () {
      final container = sessionContainer(RecordingBirthdayRepository());
      final SearchScope opened = (token: Object(), initialCategoryId: 'fam');
      container.listen(birthdayCategoryFilterProvider(scope), (_, _) {});
      container.listen(birthdayCategoryFilterProvider(opened), (_, _) {});

      expect(container.read(birthdayCategoryFilterProvider(opened)), ['fam']);
      container
          .read(birthdayCategoryFilterProvider(scope).notifier)
          .toggle('a');
      expect(container.read(birthdayCategoryFilterProvider(opened)), ['fam']);
    });

    test('they reset when the user changes', () {
      final container = sessionContainer(RecordingBirthdayRepository());
      container.listen(birthdaySearchProvider(scope), (_, _) {});
      container.listen(birthdayCategoryFilterProvider(scope), (_, _) {});
      container.read(birthdaySearchProvider(scope).notifier).update('x');
      container
          .read(birthdayCategoryFilterProvider(scope).notifier)
          .toggle('a');

      container.read(_session.notifier).signIn(null);

      expect(container.read(birthdaySearchProvider(scope)), '');
      expect(container.read(birthdayCategoryFilterProvider(scope)), isEmpty);
    });

    test('they start over once the search screen is gone', () async {
      final container = sessionContainer(RecordingBirthdayRepository());
      final search = container.listen(birthdaySearchProvider(scope), (_, _) {});
      container.read(birthdaySearchProvider(scope).notifier).update('x');

      search.close();
      await container.pump();

      expect(container.read(birthdaySearchProvider(scope)), '');
    });
  });
}
