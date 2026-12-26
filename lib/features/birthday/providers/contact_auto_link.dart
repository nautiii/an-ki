import 'dart:async';

import 'package:an_ki/core/services/contacts_service.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/domain/birthdays_added.dart';
import 'package:an_ki/features/birthday/providers/birthday_additions.dart';
import 'package:an_ki/features/birthday/providers/birthday_provider.dart';
import 'package:an_ki/features/birthday/providers/contact_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Relie une personne saisie à la main à son contact du même nom, sans rien
/// demander : seulement si l'accès aux contacts est déjà accordé. Sinon, sa
/// page le propose (`ContactLinker.linkByName`).
///
/// État : le dernier ajout relié ainsi, un événement que `app/bootstrap`
/// annonce ; null avant, et à chaque changement de compte.
class ContactAutoLinks extends Notifier<BirthdaysAdded?> {
  /// Personnes supprimées depuis l'ouverture de la session : une recherche
  /// encore en cours ne garde pas leur numéro.
  final _deleted = <String>{};

  @override
  BirthdaysAdded? build() {
    ref.watch(currentUidProvider);
    _deleted.clear();
    ref.listen(pendingDeletionsProvider, (_, ids) => _deleted.addAll(ids));
    ref.listen(birthdayAdditionsProvider, (_, added) {
      if (added != null) unawaited(_link(added));
    });
    return null;
  }

  Future<void> _link(BirthdaysAdded added) async {
    final BirthdaysAdded(:id, :name, :imported) = added;
    if (imported || id == null || name == null) return;
    if (!ref.read(contactLinkSupportedProvider)) return;
    final uid = ref.read(currentUidProvider);
    final contacts = ref.read(contactsServiceProvider);
    try {
      if (await contacts.readAccess() != ContactsAccess.granted) return;
      final link = await findContactLink(contacts, name);
      if (link == null) return;
      if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
      if (_deleted.contains(id)) return;
      final linked = await ref
          .read(contactLinksProvider.notifier)
          .linkIfAbsent(id, link);
      if (!linked) return;
      if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
      state = added;
    } catch (error) {
      // Au mieux : la personne est ajoutée, sa page permet de la relier.
      debugPrint('[ContactAutoLinks] not linked: ${error.runtimeType}');
    }
  }

  /// Un événement, même identique au précédent.
  @override
  bool updateShouldNotify(BirthdaysAdded? previous, BirthdaysAdded? next) =>
      true;
}

final contactAutoLinksProvider =
    NotifierProvider<ContactAutoLinks, BirthdaysAdded?>(ContactAutoLinks.new);
