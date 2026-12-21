import 'package:an_ki/features/user/data/user_repository.dart';
import 'package:an_ki/features/user/domain/user_profile.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late UserRepository repository;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    repository = UserRepository(firestore: firestore);
  });

  const user = UserProfile(
    id: 'user-1',
    name: 'Quentin',
    surname: 'Maillard',
    locale: 'fr',
    biometricToken: 'token-abc',
  );

  /// [user] avec d'autres valeurs pour les champs donnés.
  UserProfile userWith({
    String? pseudo,
    String? biometricToken = 'token-abc',
  }) => UserProfile(
    id: 'user-1',
    name: 'Quentin',
    surname: 'Maillard',
    pseudo: pseudo,
    locale: 'fr',
    biometricToken: biometricToken,
  );

  group('watchUser', () {
    test('emits null while the document does not exist', () async {
      expect(await repository.watchUser('missing').first, isNull);
    });

    test('emits the mapped user when it exists', () async {
      await repository.createUser(user);

      // Le faux Firestore applique la transaction un tick plus tard.
      final watched = await repository
          .watchUser('user-1')
          .firstWhere((user) => user != null);

      expect(watched, user);
    });

    test('maps every field of a complete document, old categories '
        'aside', () async {
      await firestore.collection('user').doc('user-2').set({
        'name': 'Quentin',
        'surname': 'Maillard',
        'pseudo': 'Q',
        // Champ d'avant les groupes privés, que la lecture ignore.
        'categories': ['family', 'friend'],
        'themeMode': 'dark',
        'locale': 'en',
        'biometricToken': 'token-123',
      });

      final watched = await repository.watchUser('user-2').first;

      expect(
        watched,
        const UserProfile(
          id: 'user-2',
          name: 'Quentin',
          surname: 'Maillard',
          pseudo: 'Q',
          theme: ThemePreference.dark,
          locale: 'en',
          biometricToken: 'token-123',
        ),
      );
    });

    test('reads the module choices', () async {
      await firestore.collection('user').doc('user-2').set({
        'name': 'Quentin',
        'modules': {'books': true, 'gifts': false},
      });

      final watched = await repository.watchUser('user-2').first;

      expect(watched?.moduleChoices, {'books': true, 'gifts': false});
    });

    test('a profile from before the modules has no choice', () async {
      await firestore.collection('user').doc('user-2').set({'name': 'Q'});

      final watched = await repository.watchUser('user-2').first;

      expect(watched?.moduleChoices, isEmpty);
    });

    test('ignores odd module values and an odd modules field', () async {
      await firestore.collection('user').doc('odd').set({
        'modules': {'books': 'yes', 'gifts': 1, 'films': null, 'maps': true},
      });
      await firestore.collection('user').doc('list').set({
        'modules': ['books'],
      });

      final odd = await repository.watchUser('odd').first;
      final list = await repository.watchUser('list').first;

      expect(odd?.moduleChoices, {'maps': true});
      expect(list?.moduleChoices, isEmpty);
    });

    test('reads an old isDark document as a light or dark choice', () async {
      await firestore.collection('user').doc('dark').set({'isDark': true});
      await firestore.collection('user').doc('light').set({'isDark': false});

      final dark = await repository.watchUser('dark').first;
      final light = await repository.watchUser('light').first;

      expect(dark?.theme, ThemePreference.dark);
      expect(light?.theme, ThemePreference.light);
    });

    test('themeMode wins over the old isDark field', () async {
      await firestore.collection('user').doc('user-2').set({
        'isDark': true,
        'themeMode': 'system',
      });

      final watched = await repository.watchUser('user-2').first;

      expect(watched?.theme, ThemePreference.system);
    });

    test('an unknown themeMode falls back to the old field', () async {
      await firestore.collection('user').doc('user-2').set({
        'isDark': true,
        'themeMode': 'sepia',
      });

      final watched = await repository.watchUser('user-2').first;

      expect(watched?.theme, ThemePreference.dark);
    });

    test('applies defaults to an old document missing fields', () async {
      await firestore.collection('user').doc('user-3').set({});

      final watched = await repository.watchUser('user-3').first;

      expect(
        watched,
        // Sans langue : celle du téléphone.
        const UserProfile(id: 'user-3', name: '', surname: ''),
      );
    });

    test('reads the chosen language', () async {
      await firestore.collection('user').doc('user-3').set({'locale': 'en'});

      final watched = await repository.watchUser('user-3').first;

      expect(watched?.locale, 'en');
    });
  });

  group('migrations', () {
    test('watchUser reads the ids as a set', () async {
      await firestore.collection('user').doc('u').set({
        'migrations': ['m10', 'm11', 'm10'],
      });

      final watched = await repository.watchUser('u').first;

      expect(watched?.migrations, {'m10', 'm11'});
    });

    test('watchUser reads none from an old document', () async {
      await firestore.collection('user').doc('u').set({'name': 'Q'});

      final watched = await repository.watchUser('u').first;

      expect(watched?.migrations, isEmpty);
    });

    test('watchUser skips what is not a string', () async {
      await firestore.collection('user').doc('u').set({
        'migrations': ['m10', 3, null, true],
      });

      final watched = await repository.watchUser('u').first;

      expect(watched?.migrations, {'m10'});
    });

    test('watchUser reads none from a field that is not a list', () async {
      await firestore.collection('user').doc('u').set({'migrations': 'm10'});

      final watched = await repository.watchUser('u').first;

      expect(watched?.migrations, isEmpty);
    });

    test('fetchUser returns the mapped profile', () async {
      await firestore.collection('user').doc('u').set({
        'name': 'Quentin',
        'migrations': ['m10'],
      });

      final fetched = await repository.fetchUser('u');

      expect(
        fetched,
        const UserProfile(
          id: 'u',
          name: 'Quentin',
          surname: '',
          migrations: {'m10'},
        ),
      );
    });

    test('fetchUser returns null when the profile is absent', () async {
      expect(await repository.fetchUser('missing'), isNull);
    });

    test('recordMigration adds the id and keeps the rest', () async {
      await firestore.collection('user').doc('u').set({
        'name': 'Quentin',
        'migrations': ['old'],
      });

      expect(await repository.recordMigration('u', 'm10'), isTrue);

      final data = (await firestore.collection('user').doc('u').get()).data()!;
      expect(data['migrations'], ['old', 'm10']);
      expect(data['name'], 'Quentin');
    });

    test('recordMigration twice records it once', () async {
      await firestore.collection('user').doc('u').set({'name': 'Quentin'});

      await repository.recordMigration('u', 'm10');
      await repository.recordMigration('u', 'm10');

      final data = (await firestore.collection('user').doc('u').get()).data()!;
      expect(data['migrations'], ['m10']);
    });

    test('recordMigration says so when there is no profile', () async {
      expect(await repository.recordMigration('missing', 'm10'), isFalse);

      final doc = await firestore.collection('user').doc('missing').get();
      expect(doc.exists, isFalse);
    });

    test('createUser writes no migrations field', () async {
      await repository.createUser(user);

      final doc = await firestore.collection('user').doc('user-1').get();
      expect(doc.data()!.containsKey('migrations'), isFalse);
    });
  });

  group('createUser', () {
    test('writes the document under its id', () async {
      await repository.createUser(user);

      final doc = await firestore.collection('user').doc('user-1').get();
      expect(doc.data(), {
        'name': 'Quentin',
        'surname': 'Maillard',
        'themeMode': 'system',
        'locale': 'fr',
        'biometricToken': 'token-abc',
      });
    });

    test('writes no language when none was chosen', () async {
      await repository.createUser(
        const UserProfile(id: 'user-4', name: 'Léa', surname: ''),
      );

      final doc = await firestore.collection('user').doc('user-4').get();
      expect(doc.data(), {'name': 'Léa', 'surname': '', 'themeMode': 'system'});
    });

    test('omits the absent pseudo and biometric token', () async {
      await repository.createUser(userWith(biometricToken: null));

      final data = (await firestore.collection('user').doc('user-1').get())
          .data()!;
      expect(data.containsKey('pseudo'), isFalse);
      expect(data.containsKey('biometricToken'), isFalse);
    });
  });

  group('createUser is non-destructive (crash safety)', () {
    test('never overwrites an existing profile and returns it', () async {
      // Existing rich profile in Firestore.
      await repository.createUser(userWith(pseudo: 'Quentinou'));

      // A later (erroneous) creation with a blank default user must NOT wipe it.
      const blank = UserProfile(
        id: 'user-1',
        name: 'guest',
        surname: '',
        locale: 'fr',
      );
      final effective = await repository.createUser(blank);

      // The returned user is the existing one, not the blank default.
      expect(effective.pseudo, 'Quentinou');
      expect(effective.biometricToken, 'token-abc');

      // The stored document is untouched.
      final doc = await firestore.collection('user').doc('user-1').get();
      expect(doc.data()!['pseudo'], 'Quentinou');
      expect(doc.data()!['biometricToken'], 'token-abc');
      expect(doc.data()!['name'], 'Quentin');
    });

    test('creates the document when absent and returns the new user', () async {
      final effective = await repository.createUser(user);

      expect(effective.id, 'user-1');
      final doc = await firestore.collection('user').doc('user-1').get();
      expect(doc.exists, isTrue);
    });
  });

  group('updatePreferences', () {
    test('writes only the given fields', () async {
      await repository.createUser(user);

      await repository.updatePreferences('user-1', pseudo: 'Q');

      final data = (await firestore.collection('user').doc('user-1').get())
          .data()!;
      expect(data['pseudo'], 'Q');
      expect(data['locale'], 'fr');
      expect(data['biometricToken'], 'token-abc');
    });

    test('two quick edits do not overwrite each other', () async {
      await repository.createUser(user);

      await Future.wait([
        repository.updatePreferences('user-1', theme: ThemePreference.dark),
        repository.updatePreferences('user-1', locale: 'en'),
      ]);

      final data = (await firestore.collection('user').doc('user-1').get())
          .data()!;
      expect(data['themeMode'], 'dark');
      expect(data['locale'], 'en');
    });

    test('writing the theme drops the old isDark field', () async {
      await firestore.collection('user').doc('user-1').set({
        'name': 'Quentin',
        'isDark': true,
        'locale': 'fr',
      });

      await repository.updatePreferences(
        'user-1',
        theme: ThemePreference.system,
      );

      final data = (await firestore.collection('user').doc('user-1').get())
          .data()!;
      expect(data, {'name': 'Quentin', 'themeMode': 'system', 'locale': 'fr'});
    });
  });

  test('updateNames replaces the names and keeps the rest', () async {
    // Profil d'invité : sans nom, avec un pseudo choisi.
    await firestore.collection('user').doc('user-1').set({
      'name': '',
      'surname': '',
      'pseudo': 'Cam',
      'isDark': true,
      'locale': 'fr',
    });

    await repository.updateNames('user-1', name: 'Camille', surname: 'Martin');

    final data = (await firestore.collection('user').doc('user-1').get())
        .data()!;
    expect(data, {
      'name': 'Camille',
      'surname': 'Martin',
      'pseudo': 'Cam',
      'isDark': true,
      'locale': 'fr',
    });
  });

  group('setModuleEnabled', () {
    test('writes one module and keeps the others', () async {
      await firestore.collection('user').doc('user-1').set({
        'name': 'Quentin',
        'modules': {'gifts': false},
      });

      await repository.setModuleEnabled('user-1', 'books', enabled: true);

      final data = (await firestore.collection('user').doc('user-1').get())
          .data()!;
      expect(data, {
        'name': 'Quentin',
        'modules': {'gifts': false, 'books': true},
      });
    });

    test('two devices choosing two modules do not overwrite each '
        'other', () async {
      await repository.createUser(user);

      await Future.wait([
        repository.setModuleEnabled('user-1', 'books', enabled: true),
        repository.setModuleEnabled('user-1', 'gifts', enabled: false),
      ]);

      final watched = await repository.watchUser('user-1').first;
      expect(watched?.moduleChoices, {'books': true, 'gifts': false});
    });

    test('turns a module off again', () async {
      await repository.createUser(user);
      await repository.setModuleEnabled('user-1', 'books', enabled: true);

      await repository.setModuleEnabled('user-1', 'books', enabled: false);

      final watched = await repository.watchUser('user-1').first;
      expect(watched?.moduleChoices, {'books': false});
    });
  });

  group('quickAddPreferred', () {
    test('is the form for a profile written before it existed', () async {
      await firestore.collection('user').doc('user-1').set({'name': 'Quentin'});

      final watched = await repository.watchUser('user-1').first;
      expect(watched?.quickAddPreferred, isFalse);
    });

    test('setQuickAddPreferred writes its one field, both ways', () async {
      await firestore.collection('user').doc('user-1').set({
        'name': 'Quentin',
        'locale': 'fr',
      });

      await repository.setQuickAddPreferred('user-1', quickAdd: true);

      final data = (await firestore.collection('user').doc('user-1').get())
          .data()!;
      expect(data, {'name': 'Quentin', 'locale': 'fr', 'quickAdd': true});
      final watched = await repository.watchUser('user-1').first;
      expect(watched?.quickAddPreferred, isTrue);

      await repository.setQuickAddPreferred('user-1', quickAdd: false);
      final back = await repository.watchUser('user-1').first;
      expect(back?.quickAddPreferred, isFalse);
    });

    test('createUser writes it only when the one-line add is chosen', () async {
      await repository.createUser(user);
      final doc = await firestore.collection('user').doc('user-1').get();
      expect(doc.data()!.containsKey('quickAdd'), isFalse);
    });
  });

  test('createUser writes no modules field without a choice', () async {
    await repository.createUser(user);

    final doc = await firestore.collection('user').doc('user-1').get();
    expect(doc.data()!.containsKey('modules'), isFalse);
  });

  test('deleteUser removes the document', () async {
    await repository.createUser(user);

    await repository.deleteUser('user-1');

    final doc = await firestore.collection('user').doc('user-1').get();
    expect(doc.exists, isFalse);
  });

  group('guest move (B5.5)', () {
    test('marks an existing profile and returns it', () async {
      await firestore.collection('user').doc('guest').set({
        'name': '',
        'modules': {'books': true},
      });

      final marked = await repository.markForTransfer('guest', 'lea@gmail.com');

      expect(marked?.id, 'guest');
      expect(marked?.moduleChoices, {'books': true});
      final doc = await firestore.collection('user').doc('guest').get();
      expect(doc.data()?['transferTo'], 'lea@gmail.com');
    });

    test('has nothing to mark without a profile', () async {
      expect(
        await repository.markForTransfer('guest', 'lea@gmail.com'),
        isNull,
      );
      expect(
        (await firestore.collection('user').doc('guest').get()).exists,
        isFalse,
      );
    });
  });
}
