import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// L'accès à Internet du téléphone, tel qu'Android le valide (canal
/// `an_ki/network_status` de `MainActivity`) : un état poussé à chaque
/// changement, sans requête ni lecture facturée. Sans côté natif ailleurs :
/// iOS n'a pas encore le sien.
class NetworkStatusService {
  @visibleForTesting
  const NetworkStatusService([this._channel = const EventChannel(channelName)]);

  static const channelName = 'an_ki/network_status';

  final EventChannel _channel;

  /// Vrai quand Android a validé l'accès à Internet, à l'écoute puis à chaque
  /// changement ; null sans côté natif (hors Android) : l'appelant décide
  /// sans lui.
  Stream<bool>? watchOnline() {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    return _channel.receiveBroadcastStream().map((online) => online == true);
  }
}

/// L'état du réseau, lu par les features à travers ce provider.
final networkStatusServiceProvider = Provider<NetworkStatusService>(
  (ref) => const NetworkStatusService(),
);
