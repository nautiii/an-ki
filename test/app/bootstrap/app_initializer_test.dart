import 'dart:async';

import 'package:an_ki/app/bootstrap/app_initializer.dart';
import 'package:an_ki/core/services/biometric_service.dart';
import 'package:an_ki/features/auth/domain/guest_linked.dart';
import 'package:an_ki/features/auth/providers/guest_links.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/auth/providers/sign_up_names_provider.dart';
import 'package:an_ki/features/birthday/data/birthday_repository.dart';
import 'package:an_ki/features/birthday/providers/birthday_migration.dart';
import 'package:an_ki/core/providers/firebase_providers.dart';
import 'package:an_ki/features/settings/providers/account_deletion.dart';
import 'package:an_ki/features/user/data/user_repository.dart';
import 'package:an_ki/features/user/domain/user_profile.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart' as fam;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_providers.dart';
import '../../support/test_harness.dart';

/// Dépôt dont le profil n'arrive que lorsque le test le décide ; il note les
/// créations demandées, dont les [failures] premières échouent.
class _PendingUserRepository extends FakeUserRepository {
  _PendingUserRepository({this.failures = 0});

  final profile = StreamController<UserProfile?>();
  final created = <UserProfile>[];
  int failures;

  @override
  Stream<UserProfile?> watchUser(String uid) => profile.stream;

  @override
  Future<UserProfile> createUser(UserProfile user) async {
    created.add(user);
    if (failures > 0) {
      failures--;
      throw Exception('offline');
    }
    return user;
  }

  Future<void> close() => profile.close();
}

/// Migration M10 qui note les comptes qu'on lui demande de passer, sans
/// rien copier ; [fails] la fait échouer.
class _CountingMigration extends BirthdayMigration {
  _CountingMigration({this.fails = false, this.migrates = true})
    : super(
        birthdays: FakeBirthdayRepository(),
        users: FakeUserRepository(),
        passes: BirthdayMigrationPasses(),
      );

  final bool fails;

  /// Ce que rend chaque passage : faux sans profil où noter le marqueur.
  final bool migrates;
  final runs = <String>[];

  @override
  Future<bool> run(String uid) async {
    runs.add(uid);
    if (fails) throw Exception('offline');
    return migrates;
  }
}

const _profile = UserProfile(
  id: 'u1',
  name: 'Camille',
  surname: 'Durand',
  locale: 'fr',
);

void main() {
  Future<void> pumpInitializer(
    WidgetTester tester, {
    required FakeUserRepository users,
    String? displayName = 'Léa Martin',
    bool anonymous = false,
    SignUpNames? typedNames,
    Completer<void>? accountDeletion,
    BirthdayMigration? migration,
    FakeFirebaseFirestore? firestore,
  }) => tester.pumpHarness(
    const AppInitializer(child: _Child()),
    overrides: [
      authUserProvider.overrideWithValue(
        AsyncData(
          fam.MockUser(
            uid: 'u1',
            isAnonymous: anonymous,
            displayName: displayName,
          ),
        ),
      ),
      biometricServiceProvider.overrideWithValue(FakeBiometricService()),
      userRepositoryProvider.overrideWithValue(users),
      if (firestore != null) ...[
        firestoreProvider.overrideWithValue(firestore),
        birthdayRepositoryProvider.overrideWithValue(
          BirthdayRepository(firestore: firestore),
        ),
      ] else
        birthdayRepositoryProvider.overrideWithValue(FakeBirthdayRepository()),
      if (migration != null)
        birthdayMigrationProvider.overrideWithValue(migration),
      if (typedNames != null)
        signUpNamesProvider.overrideWithBuild((ref, notifier) => typedNames),
      // Suppression du compte en cours, jusqu'à ce que le test la termine.
      if (accountDeletion != null)
        accountDeletionProvider.overrideWithBuild(
          (ref, notifier) => accountDeletion.future,
        ),
    ],
  );

  testWidgets('waits for the first profile, then shows the app', (
    tester,
  ) async {
    final users = _PendingUserRepository();
    addTearDown(users.close);
    await pumpInitializer(tester, users: users);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    users.profile.add(_profile);
    await tester.pumpAndSettle();

    expect(find.text('Child ready'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('creates a nameless profile for a guest', (tester) async {
    final users = RecordingUserRepository();
    await pumpInitializer(
      tester,
      users: users,
      displayName: '',
      anonymous: true,
    );
    await tester.pumpAndSettle();

    // Pas de « Invité » écrit dans les données : l'accueil salue sans nom.
    expect(users.created.single.name, isEmpty);
    expect(users.created.single.surname, isEmpty);
    expect(users.created.single.id, 'u1');
    expect(find.text('Child ready'), findsOneWidget);
  });

  testWidgets('splits the Google display name', (tester) async {
    final users = RecordingUserRepository();
    await pumpInitializer(tester, users: users);
    await tester.pumpAndSettle();

    expect(users.created.single.name, 'Léa');
    expect(users.created.single.surname, 'Martin');
  });

  testWidgets('leaves the language to the phone in a new profile', (
    tester,
  ) async {
    final users = RecordingUserRepository();
    await pumpInitializer(tester, users: users);
    await tester.pumpAndSettle();

    expect(users.created.single.locale, isNull);
  });

  testWidgets('keeps the names typed at sign-up, then forgets them', (
    tester,
  ) async {
    final users = RecordingUserRepository();
    await pumpInitializer(
      tester,
      users: users,
      displayName: 'Jean Pierre Dupont',
      typedNames: (name: 'Jean Pierre', surname: 'Dupont'),
    );
    await tester.pumpAndSettle();

    expect(users.created.single.name, 'Jean Pierre');
    expect(users.created.single.surname, 'Dupont');
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppInitializer)),
    );
    expect(container.read(signUpNamesProvider), isNull);
  });

  testWidgets('never recreates the profile an account deletion erased', (
    tester,
  ) async {
    final users = RecordingUserRepository();
    final deletion = Completer<void>();
    await pumpInitializer(tester, users: users, accountDeletion: deletion);
    await tester.pump();
    await tester.pump();

    expect(users.created, isEmpty);

    // Échouée après l'effacement, la suppression laisse un compte : son
    // profil revient.
    deletion.completeError(Exception('delete failed'));
    await tester.pump();
    await tester.pump();

    expect(users.created.single.id, 'u1');
  });

  testWidgets('never creates a profile that already exists', (tester) async {
    final users = RecordingUserRepository(stored: _profile);
    await pumpInitializer(tester, users: users);
    await tester.pumpAndSettle();

    expect(users.created, isEmpty);
    expect(find.text('Child ready'), findsOneWidget);
  });

  testWidgets('never creates a profile that arrives just after an empty read', (
    tester,
  ) async {
    final users = _PendingUserRepository();
    addTearDown(users.close);
    await pumpInitializer(tester, users: users);

    // Le cache vide d'abord, puis le profil du serveur, avant la création.
    users.profile
      ..add(null)
      ..add(_profile);
    await tester.pumpAndSettle();

    expect(users.created, isEmpty);
  });

  testWidgets('tries the creation again at the next empty profile', (
    tester,
  ) async {
    final users = _PendingUserRepository(failures: 1);
    addTearDown(users.close);
    await pumpInitializer(tester, users: users);
    users.profile.add(null);
    await tester.pumpAndSettle();
    expect(users.created, hasLength(1));

    // Une lecture refusée, puis toujours pas de profil : un nouvel essai.
    users.profile.addError(Exception('unavailable'));
    await tester.pumpAndSettle();
    users.profile.add(null);
    await tester.pumpAndSettle();

    expect(users.created, hasLength(2));
  });

  group('M10 birthdays migration', () {
    const unmarked = UserProfile(id: 'u1', name: 'Camille', surname: 'Durand');
    const marked = UserProfile(
      id: 'u1',
      name: 'Camille',
      surname: 'Durand',
      migrations: {'m10'},
    );

    testWidgets('moves the old birthdays and notes it for an unmarked '
        'profile', (tester) async {
      final firestore = FakeFirebaseFirestore();
      await firestore.collection('birthday').doc('b1').set({
        'uid': 'u1',
        'name': 'Léa',
        'surname': '',
        'date': Timestamp.fromDate(DateTime(1990, 3, 12)),
        'yearKnown': true,
      });
      final users = RecordingUserRepository(stored: unmarked);

      await pumpInitializer(tester, users: users, firestore: firestore);
      await tester.pumpAndSettle();

      expect(users.recordedMigrations, ['m10']);
      final copy = await firestore
          .collection('user')
          .doc('u1')
          .collection('birthdays')
          .doc('b1')
          .get();
      expect(copy.data()?['name'], 'Léa');
    });

    testWidgets('runs once for an unmarked profile', (tester) async {
      final migration = _CountingMigration();
      final users = RecordingUserRepository(stored: unmarked);

      await pumpInitializer(tester, users: users, migration: migration);
      await tester.pumpAndSettle();

      expect(migration.runs, ['u1']);
      expect(find.text('Child ready'), findsOneWidget);
    });

    testWidgets('runs nothing for a marked profile', (tester) async {
      final migration = _CountingMigration();
      final users = RecordingUserRepository(stored: marked);

      await pumpInitializer(tester, users: users, migration: migration);
      await tester.pumpAndSettle();

      expect(migration.runs, isEmpty);
    });

    testWidgets('does not run again on a later profile emission of the '
        'session', (tester) async {
      // Elle ne note rien : le profil reste sans marque à chaque émission.
      final migration = _CountingMigration();
      final users = RecordingUserRepository(stored: unmarked);
      await pumpInitializer(tester, users: users, migration: migration);
      await tester.pumpAndSettle();

      await users.updateNames('u1', name: 'Cam', surname: 'Durand');
      await tester.pumpAndSettle();

      expect(migration.runs, ['u1']);
    });

    testWidgets('runs a second time, once, when the pass found no profile '
        'to note it on', (tester) async {
      final migration = _CountingMigration(migrates: false);
      final users = RecordingUserRepository(stored: unmarked);

      await pumpInitializer(tester, users: users, migration: migration);
      await tester.pumpAndSettle();

      expect(migration.runs, ['u1', 'u1']);
    });

    testWidgets('a failed run is only logged', (tester) async {
      final migration = _CountingMigration(fails: true);
      final users = RecordingUserRepository(stored: unmarked);

      await pumpInitializer(tester, users: users, migration: migration);
      await tester.pumpAndSettle();

      expect(migration.runs, ['u1']);
      expect(find.text('Child ready'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('waits while the account deletion is in progress', (
      tester,
    ) async {
      final migration = _CountingMigration();
      final deletion = Completer<void>();
      addTearDown(() {
        if (!deletion.isCompleted) deletion.complete();
      });
      final users = RecordingUserRepository(stored: unmarked);

      await pumpInitializer(
        tester,
        users: users,
        migration: migration,
        accountDeletion: deletion,
      );
      await tester.pumpAndSettle();

      expect(migration.runs, isEmpty);
    });
  });

  group('a guest linked to Google', () {
    /// Profil d'invité : sans nom (ou « Invité », des anciennes versions),
    /// avec un pseudo choisi.
    UserProfile guestProfile({String name = ''}) => UserProfile(
      id: 'u1',
      name: name,
      surname: '',
      pseudo: 'Cam',
      locale: 'fr',
    );

    /// Lie l'invité au compte Google nommé [displayName].
    Future<void> link(
      WidgetTester tester,
      RecordingUserRepository users, {
      required String displayName,
    }) async {
      await pumpInitializer(tester, users: users, anonymous: true);
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(AppInitializer)))
          .read(guestLinksProvider.notifier)
          .record(GuestLinked(uid: 'u1', displayName: displayName));
      await tester.pumpAndSettle();
    }

    testWidgets('takes the names of the Google account, keeps the pseudo', (
      tester,
    ) async {
      final users = RecordingUserRepository(stored: guestProfile());

      await link(tester, users, displayName: 'Camille Martin');

      expect(
        users.stored,
        const UserProfile(
          id: 'u1',
          name: 'Camille',
          surname: 'Martin',
          pseudo: 'Cam',
          locale: 'fr',
        ),
      );
    });

    testWidgets('replaces the « Invité » of earlier versions', (tester) async {
      final users = RecordingUserRepository(
        stored: guestProfile(name: 'Invité'),
      );

      await link(tester, users, displayName: 'Camille Martin');

      expect(users.stored?.name, 'Camille');
    });

    testWidgets('leaves the profile alone without a Google name', (
      tester,
    ) async {
      final users = RecordingUserRepository(stored: guestProfile());

      await link(tester, users, displayName: '');

      expect(users.updated, isEmpty);
      expect(users.stored, guestProfile());
    });

    testWidgets('keeps the profile as it was when its names cannot be '
        'written', (tester) async {
      final users = RecordingUserRepository(
        stored: guestProfile(),
        failure: Exception('offline'),
      );

      await link(tester, users, displayName: 'Camille Martin');

      expect(users.updated, isEmpty);
      expect(users.stored, guestProfile());
    });
  });
}

class _Child extends StatelessWidget {
  const _Child();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: Text('Child ready')));
  }
}
