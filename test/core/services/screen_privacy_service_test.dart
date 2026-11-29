import 'package:an_ki/core/services/screen_privacy_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(ScreenPrivacyService.channelName);
  const service = ScreenPrivacyService();
  final calls = <MethodCall>[];

  TestDefaultBinaryMessenger messenger() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    calls.clear();
    messenger().setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger().setMockMethodCallHandler(channel, null));
  });

  test('asks Android to protect the window, then to free it', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await service.setSecure(true);
    await service.setSecure(false);

    expect(calls.map((call) => call.method), ['setSecure', 'setSecure']);
    expect(calls.map((call) => call.arguments), [
      {'secure': true},
      {'secure': false},
    ]);
  });

  test('does nothing on iOS', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await service.setSecure(true);

    expect(calls, isEmpty);
  });

  test(
    'a platform that fails or lacks the channel leaves the screen as is',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      messenger().setMockMethodCallHandler(
        channel,
        (call) async => throw PlatformException(code: 'error'),
      );
      await expectLater(service.setSecure(true), completes);

      messenger().setMockMethodCallHandler(channel, null);
      await expectLater(service.setSecure(true), completes);
    },
  );
}
