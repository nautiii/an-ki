import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Écran allumé tant qu'une page le demande (le scanner : on scanne une pile
/// sans toucher l'écran) : sur Android, `FLAG_KEEP_SCREEN_ON` sur la fenêtre
/// de l'app (canal `an_ki/screen_awake` de `MainActivity`), qu'Android
/// n'applique qu'au premier plan. Sans effet ailleurs : iOS n'a pas encore
/// son côté natif.
///
/// Le service compte les demandeurs : l'écran reste allumé tant qu'il en
/// reste un. Un scanner qui se ferme après l'ouverture d'un autre (raccourci
/// du lanceur) ne l'éteint pas sous le nouveau.
class ScreenAwakeService {
  @visibleForTesting
  ScreenAwakeService([this._channel = const MethodChannel(channelName)]);

  static const channelName = 'an_ki/screen_awake';

  final MethodChannel _channel;
  final _holders = <Object>{};

  /// [holder] demande l'écran allumé ; le premier l'allume.
  Future<void> keepOn(Object holder) async {
    if (_holders.add(holder) && _holders.length == 1) await _setAwake(true);
  }

  /// [holder] n'en a plus besoin ; le dernier rend la veille au téléphone.
  /// Sans demande de sa part, rien.
  Future<void> release(Object holder) async {
    if (_holders.remove(holder) && _holders.isEmpty) await _setAwake(false);
  }

  /// Une plateforme qui ne répond pas laisse l'écran tel quel.
  Future<void> _setAwake(bool awake) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('setAwake', {'awake': awake});
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }
}

/// Écran allumé, lu par les features à travers ce provider : une instance
/// pour toute l'app, qui compte ses demandeurs.
final screenAwakeServiceProvider = Provider<ScreenAwakeService>(
  (ref) => ScreenAwakeService(),
);
