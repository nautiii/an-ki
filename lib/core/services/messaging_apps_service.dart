import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// App de messagerie installée, telle que le téléphone la montre.
class const MessagingApp({
  /// Écran d'envoi de l'app, rendu tel quel à [MessagingAppsService.send].
  required final String target,

  /// Nom de l'app (« WhatsApp »).
  required final String name,

  /// Icône de l'app, en PNG.
  required final Uint8List icon,
});

/// Apps de messagerie du téléphone, par le canal `an_ki/messaging_apps` de
/// `MainActivity` (couche Service). Android seulement : ailleurs, aucune.
class MessagingAppsService {
  const MessagingAppsService();

  static const _channel = MethodChannel('an_ki/messaging_apps');

  /// Apps de [packages] installées, dans cet ordre, puis celles de SMS.
  /// Vide quand elles ne se lisent pas.
  Future<List<MessagingApp>> installed(List<String> packages) async {
    if (defaultTargetPlatform != TargetPlatform.android) return const [];
    try {
      final apps = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'installed',
        {'packages': packages},
      );
      return [
        for (final app in apps ?? const <Map<Object?, Object?>>[])
          if (app case {
            'target': final String target,
            'name': final String name,
            'icon': final Uint8List icon,
          })
            MessagingApp(target: target, name: name, icon: icon),
      ];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// Ouvre [app] avec [text] prêt à envoyer ; faux si elle ne s'ouvre pas.
  Future<bool> send(MessagingApp app, String text) async {
    try {
      return await _channel.invokeMethod<bool>('send', {
            'target': app.target,
            'text': text,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// Apps de messagerie du téléphone ; les tests le remplacent.
final messagingAppsServiceProvider = Provider<MessagingAppsService>(
  (ref) => const MessagingAppsService(),
);
