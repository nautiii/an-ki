import 'package:an_ki/core/services/network_status_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = EventChannel(NetworkStatusService.channelName);
  const service = NetworkStatusService();

  TestDefaultBinaryMessenger messenger() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    addTearDown(() => messenger().setMockStreamHandler(channel, null));
  });

  test('relays what Android says about the Internet access', () async {
    messenger().setMockStreamHandler(
      channel,
      MockStreamHandler.inline(
        onListen: (_, events) {
          events
            ..success(true)
            ..success(false)
            // Une valeur inattendue ne vaut pas une connexion.
            ..success(null)
            ..endOfStream();
        },
      ),
    );

    expect(await service.watchOnline()!.toList(), [true, false, false]);
  });

  test('has no state outside Android', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    expect(service.watchOnline(), isNull);
  });
}
