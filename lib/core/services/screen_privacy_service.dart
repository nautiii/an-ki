import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Protection de l'écran contre les regards : sur Android, `FLAG_SECURE`
/// sur la fenêtre de l'app (canal `an_ki/screen_privacy` de `MainActivity`) —
/// ni capture, ni enregistrement, et un aperçu vide dans les apps récentes.
/// Sans effet ailleurs : iOS ne bloque pas les captures. Quand protéger est
/// la décision de l'écran qui l'appelle.
class ScreenPrivacyService {
  @visibleForTesting
  const ScreenPrivacyService([
    this._channel = const MethodChannel(channelName),
  ]);

  static const channelName = 'an_ki/screen_privacy';

  final MethodChannel _channel;

  /// Protège la fenêtre ([secure]) ou la libère. Une plateforme qui ne
  /// répond pas laisse l'écran tel quel.
  Future<void> setSecure(bool secure) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('setSecure', {'secure': secure});
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }
}

/// Protection de l'écran, lue par les features à travers ce provider.
final screenPrivacyServiceProvider = Provider<ScreenPrivacyService>(
  (ref) => const ScreenPrivacyService(),
);
