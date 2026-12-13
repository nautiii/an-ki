import 'dart:async';

import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Vrai quand l'étagère n'est lue que du cache depuis [ShelfOffline.grace]
/// et que le serveur ne répond pas : hors ligne. Firestore repasse sur son
/// cache sans perte de réseau (retour au premier plan, flux reconnecté,
/// rafale d'écritures) : avant le bandeau, une lecture sur le serveur le
/// confirme ; s'il répond, une autre attente commence, deux fois plus longue
/// (au plus [ShelfOffline.maxWait]). Une autre erreur que hors ligne
/// (`deadline-exceeded`, règles) compte comme une réponse. Faux hors session, ou
/// quand le flux échoue (l'étagère montre alors sa propre erreur).
class ShelfOffline extends Notifier<bool> {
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
