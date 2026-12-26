import 'dart:async';

import 'package:an_ki/core/services/contacts_service.dart';
import 'package:an_ki/core/services/phone_contact_service.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/data/contact_link_repository.dart';
import 'package:an_ki/features/birthday/domain/contact_link.dart';
import 'package:an_ki/features/birthday/domain/contact_link_failure.dart';
import 'package:an_ki/features/birthday/domain/contact_match.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Liaisons aux contacts du compte connecté, sur ce téléphone : id de fiche →
/// numéro choisi (P5). Dérivées de la session : vides hors session, celles
/// d'un autre compte jamais lues.
///
/// Elles ne viennent pas d'un flux Firestore mais du stockage de l'appareil :
/// ce notifier les garde en mémoire et les écrit lui-même, une écriture
/// après l'autre (chacune remplace l'entrée entière du compte). Un stockage
/// qui ne se lit pas donne `AsyncError` ([ContactLinkFailure.storageFailed]) :
/// rien ne s'écrit alors, l'entrée intacte n'est pas écrasée.
class ContactLinks extends AsyncNotifier<Map<String, ContactLink>> {
  /// Dernière écriture lancée : la suivante attend sa fin.
  Future<void> _writes = Future<void>.value();

  @override
  Future<Map<String, ContactLink>> build() async {
    final uid = ref.watch(currentUidProvider);
    if (uid == null) return const {};
    return ref.watch(contactLinkRepositoryProvider).fetchLinks(uid);
  }

  /// Relie la fiche [birthdayId] à [link], ou remplace sa liaison. Lève
  /// [ContactLinkFailure.storageFailed], la liaison d'avant rétablie.
  Future<void> link(String birthdayId, ContactLink link) =>
      _update((links) => {...links, birthdayId: link});

  /// Relie [birthdayId] à [link] seulement si elle ne l'est pas : une liaison
  /// choisie entre-temps n'est pas écrasée. Vrai une fois écrite.
  Future<bool> linkIfAbsent(String birthdayId, ContactLink link) => _update(
    (links) =>
        links.containsKey(birthdayId) ? null : {...links, birthdayId: link},
  );

  /// Délie la fiche [birthdayId] : son numéro est effacé de ce téléphone.
  /// Lève [ContactLinkFailure.storageFailed], la liaison rétablie.
  Future<void> unlink(String birthdayId) => _update(
    (links) => {
      for (final entry in links.entries)
        if (entry.key != birthdayId) entry.key: entry.value,
    },
  );

  /// Écrit ce que rend [change] ; faux si rien n'est écrit (null, ou session
  /// changée).
  Future<bool> _update(
    Map<String, ContactLink>? Function(Map<String, ContactLink> links) change,
  ) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return false;
    final before = await future;
    if (!ref.mounted || ref.read(currentUidProvider) != uid) return false;
    final after = change(state.value ?? before);
    if (after == null) return false;
    state = AsyncData(after);
    final repository = ref.read(contactLinkRepositoryProvider);
    final write = _writes.then((_) => repository.saveLinks(uid, after));
    // La chaîne continue après un échec : il est rendu à l'appelant.
    _writes = write.then<void>((_) {}, onError: (_) {});
    try {
      await write;
      return true;
    } catch (_) {
      // Relire la vérité du stockage : un état d'avant rétabli contiendrait
      // peut-être une autre modification, elle aussi refusée.
      if (ref.mounted) ref.invalidateSelf();
      rethrow;
    }
  }
}

final contactLinksProvider =
    AsyncNotifierProvider<ContactLinks, Map<String, ContactLink>>(
      ContactLinks.new,
    );

/// Liaison de la fiche [birthdayId] ; null tant qu'elle n'est pas liée (ou
/// pendant la lecture).
final contactLinkProvider = Provider.autoDispose.family<ContactLink?, String>(
  (ref, birthdayId) => ref.watch(
    // En erreur, la valeur gardée par Riverpod est périmée : celle d'un
    // autre compte, ou une liaison jamais écrite.
    contactLinksProvider.select(
      (links) => links.hasError ? null : links.value?[birthdayId],
    ),
  ),
);

/// Vrai quand WhatsApp peut ouvrir une conversation avec [number].
final whatsAppReachesProvider = FutureProvider.autoDispose.family<bool, String>(
  (ref, number) =>
      ref.watch(phoneContactServiceProvider).reachesWhatsApp(number),
);

/// Vrai là où une personne peut être reliée à son contact (Android).
final contactLinkSupportedProvider = Provider<bool>(
  (ref) => ref.watch(phoneContactServiceProvider).isSupported,
);

/// Liaison trouvée dans le répertoire pour [fullName] ; null sans contact de
/// ce nom, ou sans numéro sûr. Lit les noms, puis les numéros des seuls
/// contacts qui portent celui-là. L'accès doit être accordé.
Future<ContactLink?> findContactLink(
  ContactsService contacts,
  String fullName,
) async {
  final candidates = <ContactCandidate>[];
  for (final contact in await contacts.fetchNames()) {
    if (!isSameName(fullName, contact.name)) continue;
    candidates.add((
      name: contact.name,
      phones: await contacts.fetchPhones(contact.id),
    ));
  }
  return linkFromContacts(candidates);
}

/// Actions de la liaison : choisir le numéro, délier, appeler et écrire hors
/// du vœu. État : `AsyncLoading` pendant le sélecteur, `AsyncError` portant
/// un [ContactLinkFailure], sinon `AsyncData`.
class ContactLinker extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Ouvre le sélecteur de numéros du système et relie [birthdayId] au
  /// numéro choisi. Vrai une fois relié ; faux si le sélecteur est fermé
  /// sans choix, déjà ouvert, ou en échec (publié dans l'état).
  Future<bool> pick(String birthdayId) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    try {
      final picked = await ref.read(phoneContactServiceProvider).pickPhone();
      if (!ref.mounted) return false;
      if (picked == null) {
        state = const AsyncData(null);
        return false;
      }
      // Un nouveau numéro garde le canal choisi pour cette personne.
      final before = ref.read(contactLinksProvider).value?[birthdayId];
      await ref
          .read(contactLinksProvider.notifier)
          .link(
            birthdayId,
            ContactLink(
              number: picked.number,
              contactName: picked.contactName,
              channel: before?.channel ?? WishChannel.sms,
            ),
          );
      if (ref.mounted) state = const AsyncData(null);
      return true;
    } on PhoneContactUnavailable catch (_, stackTrace) {
      _fail(ContactLinkFailure.pickerUnavailable, stackTrace);
      return false;
    } on ContactLinkFailure catch (failure, stackTrace) {
      _fail(failure, stackTrace);
      return false;
    }
  }

  /// Relie [birthdayId] au contact qui porte le nom [fullName], après avoir
  /// demandé l'accès aux contacts s'il manque. Faux, l'échec publié, sans
  /// accès ([ContactLinkFailure.accessDenied]) ou sans contact sûr
  /// ([ContactLinkFailure.noMatch]).
  Future<bool> linkByName(String birthdayId, String fullName) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    final contacts = ref.read(contactsServiceProvider);
    try {
      if (await contacts.requestReadAccess() != ContactsAccess.granted) {
        throw ContactLinkFailure.accessDenied;
      }
      final link = await findContactLink(contacts, fullName);
      if (link == null) throw ContactLinkFailure.noMatch;
      if (!ref.mounted) return false;
      await ref.read(contactLinksProvider.notifier).link(birthdayId, link);
      _done();
      return true;
    } on ContactLinkFailure catch (failure, stackTrace) {
      _fail(failure, stackTrace);
      return false;
    } on Exception catch (error, stackTrace) {
      debugPrint(
        '[ContactLinker] contacts plugin failed: ${error.runtimeType}',
      );
      _fail(ContactLinkFailure.pickerUnavailable, stackTrace);
      return false;
    }
  }

  /// Réglages de l'app, où l'accès aux contacts s'accorde.
  Future<void> openAppSettings() =>
      ref.read(contactsServiceProvider).openAppSettings();

  /// Fait passer les vœux de [birthdayId] par [channel] ; un échec est publié.
  Future<void> setChannel(String birthdayId, WishChannel channel) async {
    final link = ref.read(contactLinksProvider).value?[birthdayId];
    if (link == null || link.channel == channel) return;
    try {
      await ref
          .read(contactLinksProvider.notifier)
          .link(birthdayId, link.through(channel));
      _done();
    } on ContactLinkFailure catch (failure, stackTrace) {
      _fail(failure, stackTrace);
    }
  }

  /// Délie [birthdayId] et renvoie la liaison retirée, pour « Annuler » ;
  /// null si elle n'était pas liée ou si l'effacement a échoué (publié).
  Future<ContactLink?> unlink(String birthdayId) async {
    final links = ref.read(contactLinksProvider.notifier);
    try {
      final link = (await ref.read(contactLinksProvider.future))[birthdayId];
      if (link == null) return null;
      await links.unlink(birthdayId);
      _done();
      return link;
    } on ContactLinkFailure catch (failure, stackTrace) {
      _fail(failure, stackTrace);
      return null;
    }
  }

  /// Rétablit [link] sur [birthdayId] (« Annuler » après [unlink]) ; faux
  /// si l'écriture a échoué. L'échec n'est pas publié : la page a pu
  /// disparaître, c'est la snackbar d'« Annuler » qui le dit.
  Future<bool> restore(String birthdayId, ContactLink link) async {
    try {
      await ref.read(contactLinksProvider.notifier).link(birthdayId, link);
      _done();
      return true;
    } on ContactLinkFailure {
      _done();
      return false;
    }
  }

  /// Ouvre le composeur avec [number] ; vrai s'il s'est ouvert.
  Future<bool> dial(String number) =>
      _open(ref.read(phoneContactServiceProvider).dial(number));

  /// Ouvre la conversation de [link], par son canal et sans texte ; vrai si
  /// elle s'est ouverte. WhatsApp absent, celle des SMS.
  Future<bool> message(ContactLink link) async {
    final phone = ref.read(phoneContactServiceProvider);
    if (link.channel == WishChannel.whatsApp &&
        await phone.sendWhatsApp(link.number, '')) {
      _done();
      return true;
    }
    return _open(phone.sendSms(link.number, ''));
  }

  Future<bool> _open(Future<bool> opening) async {
    final opened = await opening;
    if (opened) {
      _done();
    } else {
      _fail(ContactLinkFailure.appUnavailable, StackTrace.current);
    }
    return opened;
  }

  /// Un geste réussi efface l'échec d'avant.
  void _done() {
    if (ref.mounted) state = const AsyncData(null);
  }

  void _fail(ContactLinkFailure failure, StackTrace stackTrace) {
    if (ref.mounted) state = AsyncError(failure, stackTrace);
  }
}

final contactLinkerProvider =
    AsyncNotifierProvider.autoDispose<ContactLinker, void>(ContactLinker.new);
