import 'package:an_ki/core/providers/firebase_providers.dart';
import 'package:an_ki/features/user/domain/user_profile.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Source de vérité du profil : `user/{uid}` dans Firestore.
///
/// Convertit document ↔ [UserProfile]. Ni logique métier, ni texte d'UI, ni état.
class UserRepository {
  UserRepository({required this._firestore});

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('user');

  /// Profil de [uid] en temps réel ; null tant que le document n'existe pas
  /// (premier lancement d'un compte).
  Stream<UserProfile?> watchUser(String uid) => _users
      .doc(uid)
      .snapshots()
      .map((doc) => doc.exists ? _userFromDoc(doc) : null);

  /// Crée le document utilisateur **uniquement s'il n'existe pas déjà**.
  ///
  /// S'exécute dans une transaction afin qu'une lecture amont échouée/obsolète
  /// ne puisse jamais écraser un profil existant (pseudo, token biométrique,
  /// catégories...). Un crash pendant la connexion ne doit jamais détruire de données.
  ///
  /// Renvoie l'utilisateur effectif : le document déjà stocké s'il est présent,
  /// sinon le [user] fraîchement créé.
  Future<UserProfile> createUser(UserProfile user) async {
    final DocumentReference<Map<String, dynamic>> docRef = _users.doc(user.id);

    return _firestore.runTransaction<UserProfile>((transaction) async {
      final DocumentSnapshot<Map<String, dynamic>> snapshot = await transaction
          .get(docRef);

      if (snapshot.exists) {
        return _userFromDoc(snapshot);
      }

      transaction.set(docRef, _userToMap(user));
      return user;
    });
  }

  /// Met à jour les préférences données, champ par champ : deux modifications
  /// rapprochées (thème puis langue) ne s'écrasent pas, contrairement à une
  /// réécriture du profil entier lu un instant plus tôt.
  Future<void> updatePreferences(
    String uid, {
    String? pseudo,
    ThemePreference? theme,
    String? locale,
  }) => _users.doc(uid).update({
    'pseudo': ?pseudo,
    if (theme != null) ...{
      'themeMode': theme.name,
      // L'ancien booléen cède sa place : le document prend sa nouvelle forme.
      'isDark': FieldValue.delete(),
    },
    'locale': ?locale,
  });

  /// Remplace le prénom et le nom du profil : ceux du compte Google, quand
  /// un invité vient de s'y lier.
  Future<void> updateNames(
    String uid, {
    required String name,
    required String surname,
  }) => _users.doc(uid).update({'name': name, 'surname': surname});

  /// Active ou désactive le module [moduleId] pour [uid] : son seul champ
  /// (`modules.<id>`), pour que deux appareils qui choisissent chacun un
  /// module ne s'écrasent pas. Écriture optimiste, comme les préférences.
  Future<void> setModuleEnabled(
    String uid,
    String moduleId, {
    required bool enabled,
  }) => _users.doc(uid).update({
    FieldPath(['modules', moduleId]): enabled,
  });

  /// Retient le mode d'ajout de [uid] : en une ligne ([quickAdd]) ou le
  /// formulaire. Son seul champ ; écriture optimiste, comme les préférences.
  Future<void> setQuickAddPreferred(String uid, {required bool quickAdd}) =>
      _users.doc(uid).update({'quickAdd': quickAdd});

  /// Profil de [uid] lu sur le serveur ; null s'il n'existe pas. Hors ligne,
  /// échoue : le cache pourrait ne pas connaître une migration déjà faite
  /// sur un autre appareil.
  Future<UserProfile?> fetchUser(String uid) async {
    final doc = await _users
        .doc(uid)
        .get(const GetOptions(source: Source.server));
    return doc.exists ? _userFromDoc(doc) : null;
  }

  /// Note sur le profil de [uid] la migration de données [migration], faite :
  /// son seul champ, par `arrayUnion` (deux appareils qui la finissent
  /// ensemble ne s'écrasent pas). Vrai à l'accusé du serveur, faux si le
  /// profil n'existe pas ; appliqué au cache aussitôt, après les écritures
  /// déjà envoyées.
  Future<bool> recordMigration(String uid, String migration) async {
    try {
      await _users.doc(uid).update({
        'migrations': FieldValue.arrayUnion([migration]),
      });
      return true;
    } on FirebaseException catch (error) {
      if (error.code == 'not-found') return false;
      rethrow;
    }
  }

  /// Marque le profil de [uid], un invité, pour le compte Google [email] qui
  /// l'effacera une fois ses données reprises, et renvoie ce profil (ses
  /// modules suivent l'invité) ; null s'il n'existe pas. Lu sur le serveur ;
  /// le Future attend l'accusé du serveur.
  Future<UserProfile?> markForTransfer(String uid, String email) async {
    final doc = await _users
        .doc(uid)
        .get(const GetOptions(source: Source.server));
    if (!doc.exists) return null;
    await doc.reference.update({'transferTo': email});
    return _userFromDoc(doc);
  }

  Future<void> deleteUser(String uid) async {
    await _users.doc(uid).delete();
  }
}

final userRepositoryProvider = Provider<UserRepository>(
  (ref) => UserRepository(firestore: ref.watch(firestoreProvider)),
);

// Conversion Firestore ↔ domaine : privée au data layer. Lecture tolérante
// (champ absent → valeur par défaut) pour survivre aux anciens documents.
UserProfile _userFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
  final data = doc.data() ?? const <String, dynamic>{};
  return UserProfile(
    id: doc.id,
    name: data['name'] as String? ?? '',
    surname: data['surname'] as String? ?? '',
    pseudo: data['pseudo'] as String?,
    theme: _themeFrom(data),
    // Absente (profils créés depuis 2026-11-08) : la langue du téléphone.
    locale: data['locale'] as String?,
    biometricToken: data['biometricToken'] as String?,
    moduleChoices: _moduleChoicesFrom(data['modules']),
    // Absent (profils d'avant l'ajout en une ligne) : le formulaire.
    quickAddPreferred: data['quickAdd'] == true,
    // Absent (profils d'avant M10) : aucune migration faite.
    migrations: {
      if (data['migrations'] case final List<dynamic> ids)
        for (final id in ids)
          if (id is String) id,
    },
  );
}

/// Choix des modules du document : absents (profils d'avant les modules),
/// aucun choix ; une valeur qui n'est pas un booléen est ignorée.
Map<String, bool> _moduleChoicesFrom(Object? modules) {
  if (modules is! Map<String, dynamic>) return const {};
  return Map.unmodifiable({
    for (final MapEntry(:key, :value) in modules.entries)
      if (value case final bool enabled) key: enabled,
  });
}

/// Thème du document : `themeMode`, sinon l'ancien `isDark`, gardé comme un
/// choix clair ou sombre, sinon celui du téléphone.
ThemePreference _themeFrom(Map<String, dynamic> data) {
  if (data['themeMode'] case final String mode) {
    if (ThemePreference.values.asNameMap()[mode] case final theme?) {
      return theme;
    }
  }
  return switch (data['isDark']) {
    true => ThemePreference.dark,
    false => ThemePreference.light,
    _ => ThemePreference.system,
  };
}

Map<String, Object> _userToMap(UserProfile user) => {
  'name': user.name,
  'surname': user.surname,
  'pseudo': ?user.pseudo,
  'themeMode': user.theme.name,
  'locale': ?user.locale,
  'biometricToken': ?user.biometricToken,
  if (user.moduleChoices.isNotEmpty) 'modules': user.moduleChoices,
  if (user.quickAddPreferred) 'quickAdd': true,
};
