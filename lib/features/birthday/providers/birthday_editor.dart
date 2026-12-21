import 'dart:async';

import 'package:an_ki/core/providers/user_data_hooks.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/data/birthday_repository.dart';
import 'package:an_ki/features/birthday/domain/birthday_draft.dart';
import 'package:an_ki/features/birthday/domain/birthdays_added.dart';
import 'package:an_ki/features/birthday/domain/reminder_lead.dart';
import 'package:an_ki/features/birthday/providers/birthday_additions.dart';
import 'package:an_ki/features/birthday/providers/birthday_migration.dart';
import 'package:an_ki/features/birthday/providers/birthday_provider.dart';
import 'package:an_ki/features/birthday/providers/contact_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Écritures sur les anniversaires (ViewModel des actions) et état de la
/// dernière : `AsyncLoading` pendant l'écriture, `AsyncError` si elle échoue,
/// sinon `AsyncData`.
///
/// Écritures optimistes : l'UI n'attend pas ces méthodes, car Firestore
/// applique l'écriture au cache local tout de suite (le flux d'anniversaires
/// se met à jour) et ne résout le Future qu'à l'accusé du serveur — jamais
/// hors ligne. L'écran d'accueil écoute ce provider pour signaler un échec.
class BirthdayEditor extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // Écouté pour que ses écritures le trouvent résolu : Riverpod met en
    // pause un provider que personne n'écoute, et le profil dont il dépend
    // n'émettrait jamais.
    ref.listen(legacyBirthdaysProvider, (_, _) {});
  }

  /// Crée [draft] et annonce l'ajout ([birthdayAdditionsProvider]) : qui,
  /// son id (pour ouvrir sa page), et si l'agenda était vide ; [announced]
  /// quand l'écran d'ajout, resté ouvert, l'a déjà dit.
  Future<void> create(BirthdayDraft draft, {bool announced = false}) {
    final repository = ref.read(birthdayRepositoryProvider);
    final birthdayId = repository.newBirthdayId();
    if (ref.read(currentUidProvider) != null) {
      ref
          .read(birthdayAdditionsProvider.notifier)
          .record(
            BirthdaysAdded(
              count: 1,
              imported: false,
              first: ref.read(birthdaysListProvider).isEmpty,
              name: draft.fullName,
              id: birthdayId,
              announced: announced,
            ),
          );
    }
    return _write(
      (repository, uid, legacy) =>
          repository.createBirthday(uid, birthdayId, draft, legacy: legacy),
    );
  }

  /// Crée plusieurs personnes d'un coup (une liste collée dans l'ajout en
  /// une ligne) et annonce leur nombre ([birthdayAdditionsProvider]).
  Future<void> createAll(List<BirthdayDraft> drafts) {
    if (drafts.isEmpty) return Future.value();
    if (drafts case [final draft]) return create(draft);
    if (ref.read(currentUidProvider) != null) {
      ref
          .read(birthdayAdditionsProvider.notifier)
          .record(
            BirthdaysAdded(
              count: drafts.length,
              imported: false,
              first: ref.read(birthdaysListProvider).isEmpty,
            ),
          );
    }
    return _write(
      (repository, uid, legacy) =>
          repository.createBirthdays(uid, drafts, legacy: legacy),
    );
  }

  Future<void> edit(String birthdayId, BirthdayDraft draft) => _write(
    (repository, uid, legacy) =>
        repository.updateBirthday(uid, birthdayId, draft, legacy: legacy),
  );

  /// Rappels propres à la personne : null suit le réglage par défaut, vide
  /// n'en envoie aucun.
  Future<void> setReminders(String birthdayId, Set<ReminderLead>? reminders) =>
      _write(
        (repository, uid, legacy) => repository.updateReminders(
          uid,
          birthdayId,
          reminders,
          legacy: legacy,
        ),
      );

  /// Message de vœu propre à la personne, déjà normalisé
  /// (`customWishMessage`) : null prend le message par défaut.
  Future<void> setWishMessage(String birthdayId, String? message) => _write(
    (repository, uid, legacy) =>
        repository.updateWishMessage(uid, birthdayId, message, legacy: legacy),
  );

  /// Supprime [birthdayId]. [uid] est le compte connecté quand la suppression
  /// a commencé : différée par « Annuler », elle est abandonnée si le compte a
  /// changé entre-temps (les règles la refuseraient, et l'autre compte lirait
  /// une erreur sur une personne qu'il ne connaît pas).
  Future<void> delete(String birthdayId, {required String? uid}) async {
    if (uid == null || uid != ref.read(currentUidProvider)) return;
    // La liaison au contact ne vit que sur ce téléphone : elle part avec la
    // fiche, tout de suite (l'effacement Firestore attend le serveur). Au
    // mieux : une liaison restée là n'est lue par personne, et part avec
    // le compte.
    unawaited(
      ref
          .read(contactLinksProvider.notifier)
          .unlink(birthdayId)
          .catchError((Object _) {}),
    );
    // Ce que les modules gardent sur elle (ses idées cadeaux) part avec
    // elle, sans attendre le serveur. Au mieux : ce qui resterait n'est
    // montré nulle part, et part avec le compte.
    for (final erase in ref.read(personDataErasersProvider)) {
      unawaited(
        erase(uid, birthdayId).catchError(
          (Object error) =>
              debugPrint('[BirthdayEditor] person data not erased: $error'),
        ),
      );
    }
    await _write(
      (repository, uid, legacy) =>
          repository.deleteBirthday(uid, birthdayId, legacy: legacy),
    );
  }

  /// Marque souhaité l'anniversaire de [year] (`BirthdayWishes.wishYear`).
  Future<void> markWished(String birthdayId, int year) => _write(
    (repository, uid, legacy) =>
        repository.markWished(uid, birthdayId, year, legacy: legacy),
  );

  /// Annule [markWished].
  Future<void> unmarkWished(String birthdayId, int year) => _write(
    (repository, uid, legacy) =>
        repository.unmarkWished(uid, birthdayId, year, legacy: legacy),
  );

  /// Exécute une écriture pour l'utilisateur courant, là où sont ses
  /// anniversaires ([legacyBirthdaysProvider], déjà connu dès que la liste
  /// s'affiche), et publie son issue. Hors session, ne fait rien (comme l'UI
  /// avant elle).
  /// Le dépôt est lu avant l'attente : l'écran a pu se fermer entre-temps.
  Future<void> _write(
    Future<void> Function(
      BirthdayRepository repository,
      String uid,
      bool legacy,
    )
    write,
  ) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    final repository = ref.read(birthdayRepositoryProvider);
    // Pendant le passage du compte (M10), attend son issue.
    final legacy = ref
        .read(birthdayMigrationPassesProvider)
        .legacyFor(uid, ref.read(legacyBirthdaysProvider.future));
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () async => write(repository, uid, await legacy),
    );
    // Le provider a pu être libéré pendant l'attente (écran fermé).
    if (ref.mounted) state = result;
  }
}

final birthdayEditorProvider =
    AsyncNotifierProvider.autoDispose<BirthdayEditor, void>(BirthdayEditor.new);
