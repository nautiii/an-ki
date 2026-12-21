import 'dart:async';

import 'package:an_ki/features/birthday/data/birthday_repository.dart';
import 'package:an_ki/features/user/data/user_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Id de la migration M10 sur le profil (`UserProfile.migrations`) : les
/// anniversaires du compte sont passés sous `user/{uid}/birthdays`.
const perUserBirthdaysMigration = 'm10';

/// Passages M10 de cette session, par compte : en cours, basculés, ou faits.
/// Menés par [BirthdayMigration] ; les écritures et l'effacement du compte en
/// attendent l'issue ici, sans dépendre des dépôts.
class BirthdayMigrationPasses {
  BirthdayMigrationPasses({
    this.writeWait = const Duration(seconds: 10),
    this.settleWait = const Duration(seconds: 30),
  });

  /// Attente au plus d'une écriture faite pendant un passage ([legacyFor]),
  /// le temps des lectures serveur de la copie : au-delà, elle part au chemin
  /// que lit l'app ; l'app ne reste pas suspendue à un réseau lent.
  final Duration writeWait;

  /// Attente au plus de la fin d'un passage avant d'effacer le compte
  /// ([settle]) : hors ligne, l'effacement échoue de toute façon.
  final Duration settleWait;

  /// Passages en cours, par compte.
  final _running = <String, Future<bool>>{};

  /// Bascule de chaque passage en cours : complétée quand le compte lit et
  /// écrit au nouveau chemin, avant l'accusé du serveur.
  final _switching = <String, Completer<void>>{};

  /// Comptes que cette session sait passés au nouveau chemin.
  final _migrated = <String>{};

  /// Lance [pass] pour [uid], ou rend celui déjà en cours.
  Future<bool> _start(String uid, Future<bool> Function() pass) {
    if (_running[uid] case final running?) return running;
    _switching[uid] = Completer<void>();
    return _running[uid] = pass().whenComplete(() {
      // Un corps sans valeur : rendre le Future retiré ferait attendre
      // `whenComplete` sur lui-même, sans fin.
      _running.remove(uid);
      _switching.remove(uid);
    });
  }

  /// [uid] lit et écrit désormais au nouveau chemin : la copie et le
  /// marqueur sont dans le cache, envoyés au serveur dans cet ordre.
  void _switch(String uid) {
    _migrated.add(uid);
    if (_switching[uid] case final switching? when !switching.isCompleted) {
      switching.complete();
    }
  }

  /// Là où écrire les anniversaires de [uid] : [current] (le chemin que lit
  /// l'app), sauf pendant un passage. Une écriture faite à l'ancien chemin
  /// après la lecture de la copie serait perdue au basculement : elle attend
  /// la bascule ou la fin du passage (au plus [writeWait]), puis va au
  /// nouveau chemin si le compte y est passé.
  Future<bool> legacyFor(String uid, Future<bool> current) async {
    if (_running[uid] case final running?) {
      try {
        await Future.any([
          running,
          if (_switching[uid] case final switching?) switching.future,
        ]).timeout(writeWait);
      } on Object {
        // Échec ou attente trop longue : le chemin que lit l'app.
      }
    }
    if (_migrated.contains(uid)) {
      // Plus attendu : son échec éventuel ne doit pas remonter seul.
      current.ignore();
      return false;
    }
    return current;
  }

  /// Attend la fin d'un passage de [uid] en cours, réussi ou non, au plus
  /// [settleWait] : l'effacement du compte ou les marques d'un invité lancés
  /// pendant la copie laisseraient derrière eux les fiches qu'elle écrit
  /// encore.
  Future<void> settle(String uid) async {
    try {
      await _running[uid]?.timeout(settleWait);
    } on Object {
      // Son échec n'empêche pas d'effacer ni de marquer.
    }
  }
}

final birthdayMigrationPassesProvider = Provider<BirthdayMigrationPasses>(
  (ref) => BirthdayMigrationPasses(),
);

/// Passage des anniversaires d'un compte sous `user/{uid}/birthdays` (M10),
/// une fois par compte, en ligne : copie de ceux de l'ancienne collection
/// (`BirthdayRepository.copyLegacyBirthdays`, qui saute ceux déjà copiés),
/// puis la migration notée sur le profil, qui fait lire et écrire l'app au
/// nouveau chemin (`legacyBirthdaysProvider`). Hors ligne, les lectures
/// serveur échouent et rien n'est noté : le compte reste à l'ancien chemin
/// jusqu'au prochain essai.
class BirthdayMigration {
  BirthdayMigration({
    required this._birthdays,
    required this._users,
    required this._passes,
  });

  final BirthdayRepository _birthdays;
  final UserRepository _users;
  final BirthdayMigrationPasses _passes;

  /// Fait passer [uid], s'il ne l'est pas encore ; vrai une fois le marqueur
  /// noté, faux s'il ne l'est pas faute de profil (le compte a pu basculer
  /// pour cette session si son profil, lu, a disparu depuis). Rend la main à
  /// l'accusé du serveur. L'ouverture de session et une reprise d'invité qui le
  /// demandent ensemble partagent le même passage : deux copies croisées
  /// écraseraient ce que la reprise écrit entre-temps.
  Future<bool> run(String uid) => _passes._start(uid, () => _run(uid));

  Future<bool> _run(String uid) async {
    // Lu sur le serveur : un autre appareil a pu passer le compte, que le
    // cache ne sait pas encore.
    final profile = await _users.fetchUser(uid);
    if (profile?.migrations.contains(perUserBirthdaysMigration) ?? false) {
      _passes._switch(uid);
      return true;
    }
    final copy = await _birthdays.copyLegacyBirthdays(uid);
    // Noté sans attendre l'accusé de la copie : Firestore envoie les
    // écritures d'un appareil dans l'ordre, le marqueur arrive après les
    // fiches. Le profil connu, le compte bascule tout de suite : une coupure
    // du réseau ne renvoie plus ses écritures à l'ancien chemin, où elles se
    // perdraient.
    final recorded = _users.recordMigration(uid, perUserBirthdaysMigration);
    if (profile != null) _passes._switch(uid);
    await Future.wait<void>([copy.acknowledged, recorded]);
    // Sans profil lu, il a pu être créé pendant la copie (le compte qu'ouvre
    // une reprise d'invité) : le marqueur, envoyé après lui, l'a trouvé.
    if (!await recorded) return false;
    _passes._switch(uid);
    return true;
  }
}

final birthdayMigrationProvider = Provider<BirthdayMigration>(
  (ref) => BirthdayMigration(
    birthdays: ref.watch(birthdayRepositoryProvider),
    users: ref.watch(userRepositoryProvider),
    passes: ref.watch(birthdayMigrationPassesProvider),
  ),
);
