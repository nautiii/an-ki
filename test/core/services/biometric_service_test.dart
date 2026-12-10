import 'package:an_ki/core/services/biometric_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';

import '../../support/platform_mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBiometricChannels channels;
  late BiometricService service;

  setUp(() {
    channels = FakeBiometricChannels();
    channels.install();
    service = channels.biometricService;
  });

  tearDown(() => channels.uninstall());

  group('canUseFingerprint', () {
    test('is true when the device supports a fingerprint sensor', () async {
      channels
        ..deviceSupported = true
        ..availableBiometrics = const ['fingerprint'];

      expect(await service.canUseFingerprint(), isTrue);
    });

    test('is false when the device is not supported', () async {
      channels.deviceSupported = false;

      expect(await service.canUseFingerprint(), isFalse);
    });

    test('is false when no biometrics are enrolled', () async {
      channels.availableBiometrics = const [];

      expect(await service.canUseFingerprint(), isFalse);
    });

    test('is false when only a non-matching biometric is available', () async {
      channels.availableBiometrics = const ['face'];

      expect(await service.canUseFingerprint(), isFalse);
    });

    test('is false when the platform throws', () async {
      channels.throwPlatformException = true;

      expect(await service.canUseFingerprint(), isFalse);
    });

    test('is false when local_auth has no screen for the prompt', () async {
      channels.availableBiometricsException = const LocalAuthException(
        code: LocalAuthExceptionCode.uiUnavailable,
      );

      expect(await service.canUseFingerprint(), isFalse);
    });
  });

  group('authenticate', () {
    test('shows the reason chosen by the UI', () async {
      await service.authenticate(reason: 'Empreinte ?');

      expect(
        (channels.authenticateArguments! as Map)['localizedReason'],
        'Empreinte ?',
      );
    });

    test('returns the platform result', () async {
      channels.authenticateResult = true;
      expect(await service.authenticate(reason: 'Empreinte ?'), isTrue);

      channels.authenticateResult = false;
      expect(await service.authenticate(reason: 'Empreinte ?'), isFalse);
    });

    test('returns false when the platform throws', () async {
      channels.throwPlatformException = true;

      expect(await service.authenticate(reason: 'Empreinte ?'), isFalse);
    });

    // local_auth lève une LocalAuthException, pas une PlatformException,
    // pour une invite fermée : ce n'est pas un échec à annoncer.
    for (final code in const [
      LocalAuthExceptionCode.userCanceled,
      LocalAuthExceptionCode.systemCanceled,
      LocalAuthExceptionCode.timeout,
      LocalAuthExceptionCode.userRequestedFallback,
      LocalAuthExceptionCode.authInProgress,
    ]) {
      test(
        'returns false when the prompt is dismissed (${code.name})',
        () async {
          channels.authenticateException = LocalAuthException(code: code);

          expect(await service.authenticate(reason: 'Empreinte ?'), isFalse);
        },
      );
    }

    test('throws when the fingerprint cannot be used', () async {
      channels.authenticateException = const LocalAuthException(
        code: LocalAuthExceptionCode.biometricLockout,
      );

      await expectLater(
        service.authenticate(reason: 'Empreinte ?'),
        throwsA(
          isA<LocalAuthException>().having(
            (e) => e.code,
            'code',
            LocalAuthExceptionCode.biometricLockout,
          ),
        ),
      );
    });
  });

  group('device lock', () {
    test(
      'canAuthenticateDevice follows the platform, false when it throws',
      () async {
        expect(await service.canAuthenticateDevice(), isTrue);

        channels.deviceSupported = false;
        expect(await service.canAuthenticateDevice(), isFalse);

        channels.throwPlatformException = true;
        expect(await service.canAuthenticateDevice(), isFalse);
      },
    );

    test('authenticateDevice accepts the device code as well', () async {
      channels.authenticateResult = true;
      expect(await service.authenticateDevice(reason: 'Finances ?'), isTrue);
      final arguments = channels.authenticateArguments! as Map;
      expect(arguments['localizedReason'], 'Finances ?');
      expect(arguments['biometricOnly'], isFalse);

      channels.authenticateResult = false;
      expect(await service.authenticateDevice(reason: 'Finances ?'), isFalse);

      channels.throwPlatformException = true;
      expect(await service.authenticateDevice(reason: 'Finances ?'), isFalse);
    });
  });

  test('generateToken produces distinct non-empty tokens', () {
    final a = service.generateToken();
    final b = service.generateToken();

    expect(a, isNotEmpty);
    expect(a, isNot(b));
  });

  test('never lets the plugin wipe the storage on an error', () async {
    await service.saveBiometricData('user-1', 'token-123');
    await service.getStoredToken();
    await service.getStoredUserId();
    await service.clearBiometricData();

    expect(channels.storageOptions, hasLength(6));
    for (final options in channels.storageOptions) {
      expect(options['resetOnError'], 'false');
    }
  });

  test('a read error reaches the caller', () async {
    await service.saveBiometricData('user-1', 'token-123');
    channels.storageReadFails = true;

    await expectLater(
      service.getStoredToken(),
      throwsA(isA<PlatformException>()),
    );
    expect(channels.storage['biometric_auth_token'], 'token-123');
  });

  test('biometric data can be saved, read and cleared', () async {
    await service.saveBiometricData('user-1', 'token-123');

    expect(await service.getStoredToken(), 'token-123');
    expect(await service.getStoredUserId(), 'user-1');

    await service.clearBiometricData();

    expect(await service.getStoredToken(), isNull);
    expect(await service.getStoredUserId(), isNull);
  });
}
