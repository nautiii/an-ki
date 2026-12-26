import 'package:an_ki/core/services/contacts_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('flutter_contacts');

  void mockChannel(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, handler);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
  }

  group('ContactsService', () {
    test(
      'fetchBirthdays returns an empty list when there are no contacts',
      () async {
        mockChannel((call) async => <dynamic>[]);

        final result = await const ContactsService().fetchBirthdays();

        expect(result, isEmpty);
      },
    );

    test(
      'fetchBirthdays keeps birthdays only, with their year when known',
      () async {
        // Contacts encodés par le plugin lui-même : le format du canal suit
        // sa version.
        mockChannel(
          (call) async => [
            const Contact(
              name: Name(first: 'Léa', last: 'Martin'),
              events: [
                Event(
                  year: 1990,
                  month: 3,
                  day: 12,
                  label: Label(EventLabel.birthday),
                ),
              ],
            ).toJson(),
            const Contact(
              name: Name(first: 'Mamie'),
              events: [
                Event(month: 10, day: 15, label: Label(EventLabel.birthday)),
              ],
            ).toJson(),
            const Contact(
              name: Name(first: 'Hugo', last: 'Bernard'),
              events: [
                Event(
                  year: 2015,
                  month: 6,
                  day: 1,
                  label: Label(EventLabel.anniversary),
                ),
              ],
            ).toJson(),
          ],
        );

        final result = await const ContactsService().fetchBirthdays();

        expect(
          [for (final b in result) (b.name, b.surname, b.year, b.month, b.day)],
          [('Léa', 'Martin', 1990, 3, 12), ('Mamie', '', null, 10, 15)],
        );
      },
    );

    test('fetchNames reads names, fetchPhones one contact', () async {
      final calls = <MethodCall>[];
      mockChannel((call) async {
        calls.add(call);
        final lea = const Contact(
          id: '7',
          displayName: 'Léa Martin',
          phones: [
            Phone(number: '01', label: Label(PhoneLabel.homeFax)),
            Phone(number: ' 06 ', label: Label(PhoneLabel.mobile)),
            Phone(number: '02', isPrimary: true, label: Label(PhoneLabel.home)),
          ],
        ).toJson();
        return call.method == 'crud.getAll' ? [lea] : lea;
      });

      expect(await const ContactsService().fetchNames(), [
        (id: '7', name: 'Léa Martin'),
      ]);
      expect((calls.single.arguments as Map)['properties'], isEmpty);
      expect(await const ContactsService().fetchPhones('7'), [
        (number: '06', mobile: true, primary: false),
        (number: '02', mobile: false, primary: true),
      ]);
      expect((calls.last.arguments as Map)['id'], '7');
    });

    test('maps every permission status to an access', () async {
      const statuses = {
        'granted': ContactsAccess.granted,
        'limited': ContactsAccess.granted,
        'denied': ContactsAccess.denied,
        'notDetermined': ContactsAccess.denied,
        'permanentlyDenied': ContactsAccess.blocked,
        'restricted': ContactsAccess.blocked,
      };
      for (final MapEntry(key: status, value: access) in statuses.entries) {
        final calls = <String>[];
        mockChannel((call) async {
          calls.add(call.method);
          return status;
        });

        expect(await const ContactsService().requestReadAccess(), access);
        expect(await const ContactsService().readAccess(), access);
        // La demande peut ouvrir la boîte système, la lecture jamais.
        expect(calls, ['permissions.request', 'permissions.check']);
      }
    });

    test('openAppSettings opens the app page of the settings', () async {
      final calls = <String>[];
      mockChannel((call) async {
        calls.add(call.method);
        return null;
      });

      // Le service tel que l'app le lit.
      await ProviderContainer.test()
          .read(contactsServiceProvider)
          .openAppSettings();

      expect(calls, ['permissions.openSettings']);
    });

    test('fetchBirthdays propagates plugin errors', () async {
      mockChannel((call) async => throw PlatformException(code: 'failed'));

      await expectLater(
        const ContactsService().fetchBirthdays(),
        throwsA(isA<Exception>()),
      );
    });
  });
}
