import 'dart:async';

import 'package:an_ki/core/services/network_status_service.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Vrai quand le téléphone est hors ligne, faux hors session.
///
/// Sur Android, ce qu'en dit le téléphone (`NetworkStatusService`), sans
/// aucune requête : hors ligne à l'ouverture, le bandeau vient tout de suite ;
/// une perte d'Internet ensuite le montre [ShelfOffline.settle] après ; il
/// part dès le retour.
/// Limite : un réseau qu'Android ne valide pas (Wi-Fi d'entreprise qui
/// bloque son test de connectivité, DNS privé) montre le bandeau même quand
/// Firestore synchronise.
///
/// Sans cet état (iOS) : vrai quand l'étagère n'est lue que du cache depuis
/// [ShelfOffline.grace] et que le serveur ne répond pas. Firestore repasse
/// sur son cache sans perte de réseau (retour au premier plan, flux
/// reconnecté, rafale d'écritures) : avant le bandeau, une lecture sur le
/// serveur le confirme ; s'il répond, une autre attente commence, deux fois
/// plus longue (au plus [ShelfOffline.maxWait]). Une autre erreur que hors
/// ligne (`deadline-exceeded`, règles) compte comme une réponse. Faux quand
/// le flux échoue (l'étagère montre alors sa propre erreur).
class ShelfOffline extends Notifier<bool> {
  /// Temps sans Internet avant le bandeau : passer du Wi-Fi aux données
  /// mobiles traverse un court « sans Internet » qui ne doit pas le montrer.
  static const Duration settle = Duration(seconds: 3);

  /// Temps passé sur le seul cache avant de demander au serveur.
  static const Duration grace = Duration(seconds: 10);

  /// Temps laissé au serveur pour répondre ; au-delà, hors ligne.
  static const Duration probeTimeout = Duration(seconds: 5);

  /// Plus longue attente entre deux sondes quand le serveur répond.
  static const Duration maxWait = Duration(minutes: 2);

  @override
  bool build() {
    final uid = ref.watch(currentUidProvider);
    if (uid == null) return false;
    final device = ref.watch(networkStatusServiceProvider).watchOnline();
    if (device != null) return _followDevice(device);
    return _probeServer(uid);
  }

  /// Le bandeau suit l'état d'Android : tout de suite pour le premier état,
  /// [settle] après une perte, tout de suite au retour. Un flux en échec
  /// n'en montre pas.
  bool _followDevice(Stream<bool> online) {
    Timer? pending;
    var first = true;
    final subscription = online.listen(
      (isOnline) {
        pending?.cancel();
        final opening = first;
        first = false;
        if (isOnline || opening) {
          state = !isOnline;
        } else {
          pending = Timer(settle, () {
            if (ref.mounted) state = true;
          });
        }
      },
      onError: (Object _) {
        pending?.cancel();
        state = false;
      },
    );
    ref.onDispose(() {
      pending?.cancel();
      unawaited(subscription.cancel());
    });
    return false;
  }

  /// Sans l'état du téléphone : le cache de l'étagère, confirmé par une
  /// lecture sur le serveur.
  bool _probeServer(String uid) {
    final repository = ref.watch(bookshelfRepositoryProvider);
    Timer? pending;
    // Change à chaque réponse du flux : une sonde d'avant ne compte plus.
    var generation = 0;
    // Attente avant la sonde suivante : doublée à chaque réponse du serveur
    // (une lecture facturée), jusqu'à [maxWait].
    var wait = grace;

    Future<void> probe(int asked) async {
      final reached = await repository
          .reachesServer(uid)
          .timeout(probeTimeout, onTimeout: () => false)
          .catchError((Object _) => false);
      if (!ref.mounted || asked != generation) return;
      if (reached) {
        wait = wait * 2 > maxWait ? maxWait : wait * 2;
        pending = Timer(wait, () => unawaited(probe(asked)));
      } else {
        state = true;
      }
    }

    final subscription = repository
        .watchFromCache(uid)
        .listen(
          (fromCache) {
            pending?.cancel();
            final asked = ++generation;
            wait = grace;
            if (fromCache) {
              pending = Timer(grace, () => unawaited(probe(asked)));
            } else {
              state = false;
            }
          },
          onError: (Object _) {
            pending?.cancel();
            generation++;
            state = false;
          },
        );
    ref.onDispose(() {
      pending?.cancel();
      generation++;
      unawaited(subscription.cancel());
    });
    return false;
  }
}

final shelfOfflineProvider = NotifierProvider.autoDispose<ShelfOffline, bool>(
  ShelfOffline.new,
);
