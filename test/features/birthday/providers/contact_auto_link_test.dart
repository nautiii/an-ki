import 'dart:async';

import 'package:an_ki/core/services/contacts_service.dart';
import 'package:an_ki/core/services/phone_contact_service.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/data/contact_link_repository.dart';
import 'package:an_ki/features/birthday/domain/birthdays_added.dart';
import 'package:an_ki/features/birthday/domain/contact_link.dart';
import 'package:an_ki/features/birthday/domain/contact_link_failure.dart';
import 'package:an_ki/features/birthday/providers/birthday_additions.dart';
import 'package:an_ki/features/birthday/providers/birthday_provider.dart';
import 'package:an_ki/features/birthday/providers/contact_auto_link.dart';
import 'package:an_ki/features/birthday/providers/contact_links.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

const _lea = BirthdaysAdded(
  count: 1,
  imported: false,
  first: false,
  name: 'Léa Martin',
  id: 'lea',
);

class _Uid extends Notifier<String?> {
  @override
  String? build() => 'u1';
}

void main() {
  late FakeContactLinkRepository links;
  late FakeContactsService contacts;

  setUp(() {
    links = FakeContactLinkRepository();
    contacts = FakeContactsService()
      ..phones = {
        'Léa Martin': [(number: '06', mobile: true, primary: false)],
      };
  });

  /// Compte connecté, changé en cours de test.
  final uidProvider = NotifierProvider<_Uid, String?>(_Uid.new);

  Future<ProviderContainer> add(
    BirthdaysAdded added, {
    bool supported = true,
  }) async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        currentUidProvider.overrideWith((ref) => ref.watch(uidProvider)),
        contactLinkRepositoryProvider.overrideWithValue(links),
        contactsServiceProvider.overrideWithValue(contacts),
        phoneContactServiceProvider.overrideWithValue(
          FakePhoneContactService(isSupported: supported),
        ),
      ],
    );
    container
      ..listen(contactAutoLinksProvider, (_, _) {})
      ..read(birthdayAdditionsProvider.notifier).record(added);
    await pumpEventQueue();
    return container;
  }

  test('links a person added by hand to the contact of that name', () async {
    final container = await add(_lea);

    expect(links.links['u1']!['lea']!.number, '06');
    expect(container.read(contactAutoLinksProvider), _lea);
    // Jamais de boîte système pour un simple ajout.
    expect(contacts.requests, 0);
  });

  test('does nothing without access, a match or Android', () async {
    contacts.access = ContactsAccess.denied;
    await add(_lea);
    contacts.access = ContactsAccess.granted;
    await add(_lea, supported: false);
    contacts.phones = {'Hugo': []};
    final container = await add(_lea);

    expect(links.links, isEmpty);
    expect(container.read(contactAutoLinksProvider), isNull);
  });

  group('during a slow search', () {
    /// Ajoute Léa, laisse [meanwhile] se produire, puis finit la recherche.
    Future<ProviderContainer> addThen(
      FutureOr<void> Function(ProviderContainer container) meanwhile,
    ) async {
      final read = contacts.pendingRead = Completer<void>();
      final container = await add(_lea);
      await meanwhile(container);
      await pumpEventQueue();
      read.complete();
      await pumpEventQueue();
      expect(container.read(contactAutoLinksProvider), isNull);
      return container;
    }

    test('a number picked by hand is kept', () async {
      const picked = ContactLink(number: '07', contactName: 'Léa');
      await addThen(
        (container) =>
            container.read(contactLinksProvider.notifier).link('lea', picked),
      );

      expect(links.links['u1'], {'lea': picked});
    });

    test('a deleted person keeps no number', () async {
      await addThen((container) {
        final pending = container.read(pendingDeletionsProvider.notifier);
        pending.hide('lea');
        pending.restore('lea');
      });

      expect(links.links, isEmpty);
    });

    test('another account gets nothing', () async {
      await addThen(
        (container) => container.read(uidProvider.notifier).state = 'u2',
      );

      expect(links.links, isEmpty);
    });
  });

  test('an import links nobody', () async {
    await add(const BirthdaysAdded(count: 3, imported: true, first: true));

    expect(contacts.phonesRead, isEmpty);
  });

  test('a storage failure stays silent', () async {
    links.failure = ContactLinkFailure.storageFailed;
    final container = await add(_lea);

    expect(container.read(contactAutoLinksProvider), isNull);
  });
}
