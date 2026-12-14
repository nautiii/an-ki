import 'package:an_ki/core/services/screen_awake_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(ScreenAwakeService.channelName);
  late ScreenAwakeService service;
  final calls = <MethodCall>[];

  TestDefaultBinaryMessenger messenger() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  List<Object?> awakeAsked() => [for (final call in calls) call.arguments];

  setUp(() {
    service = ScreenAwakeService();
    calls.clear();
    messenger().setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger().setMockMethodCallHandler(channel, null));
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  });

  test('asks Android to keep the screen on, then to let it sleep', () async {
    final scanner = Object();

    await service.keepOn(scanner);
    await service.release(scanner);

    expect(calls.map((call) => call.method), ['setAwake', 'setAwake']);
    expect(awakeAsked(), [
      {'awake': true},
      {'awake': false},
    ]);
  });

  test('the screen sleeps only once the last holder releases it', () async {
    final leaving = Object();
    final arriving = Object();

    // Un nouveau scanner s'ouvre avant que l'ancien ne se ferme.
    await service.keepOn(leaving);
    await service.keepOn(arriving);
    await service.release(leaving);

    expect(awakeAsked(), [
      {'awake': true},
    ]);

    await service.release(arriving);

    expect(awakeAsked(), [
      {'awake': true},
      {'awake': false},
    ]);
  });

  test(
    'a holder asking twice, or releasing unasked, changes nothing',
    () async {
      final scanner = Object();

      await service.release(scanner);
      await service.keepOn(scanner);
      await service.keepOn(scanner);

      expect(awakeAsked(), [
        {'awake': true},
      ]);
    },
  );

  test('does nothing on iOS', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    await service.keepOn(Object());

    expect(calls, isEmpty);
  });

  test(
    'a platform that fails or lacks the channel leaves the screen as is',
    () async {
      messenger().setMockMethodCallHandler(
        channel,
        (call) async => throw PlatformException(code: 'error'),
      );
      await expectLater(service.keepOn(Object()), completes);

      messenger().setMockMethodCallHandler(channel, null);
      await expectLater(service.keepOn(Object()), completes);
    },
  );
}
