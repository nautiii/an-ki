import 'package:an_ki/core/services/messaging_apps_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('an_ki/messaging_apps');
  const service = MessagingAppsService();
  final calls = <MethodCall>[];

  void mockChannel(Object? Function(MethodCall call) handler) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return handler(call);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  setUp(calls.clear);

  final messenger = MessagingApp(
    target: 'com.facebook.orca/.Share',
    name: 'Messenger',
    icon: Uint8List.fromList([1]),
  );

  test('reads the installed apps, skipping an unreadable one', () async {
    mockChannel(
      (_) => [
        {
          'target': messenger.target,
          'name': 'Messenger',
          'icon': messenger.icon,
        },
        {'name': 'Sans cible'},
      ],
    );

    final apps = await service.installed(['com.facebook.orca']);

    expect(
      [for (final app in apps) (app.target, app.name)],
      [(messenger.target, 'Messenger')],
    );
    expect(calls.single.arguments, {
      'packages': ['com.facebook.orca'],
    });
  });

  test('sends the text to the app', () async {
    mockChannel((_) => true);

    expect(await service.send(messenger, 'Coucou'), isTrue);
    expect(calls.single.arguments, {
      'target': messenger.target,
      'text': 'Coucou',
    });
  });

  test('no app and no sending on an error or a missing channel', () async {
    expect(await service.installed(['a']), isEmpty);
    expect(await service.send(messenger, 'Coucou'), isFalse);

    mockChannel((_) => throw PlatformException(code: 'unavailable'));
    expect(await service.installed(['a']), isEmpty);
    expect(await service.send(messenger, 'Coucou'), isFalse);
  });

  test('asks nothing outside Android', () async {
    mockChannel((_) => const <Object>[]);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    expect(await service.installed(['a']), isEmpty);
    expect(calls, isEmpty);
    debugDefaultTargetPlatformOverride = null;
  });
}
