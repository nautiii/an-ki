import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Efface toutes les données d'un module pour le compte [uid] (suppression du
/// compte). Lu sur le serveur : hors ligne, il échoue avant de commencer.
typedef UserDataEraser = Future<void> Function(String uid);

/// Efface ce qu'un module garde sur la personne [personId] du compte [uid],
/// dont la fiche vient d'être supprimée (ses idées cadeaux).
typedef PersonDataEraser = Future<void> Function(String uid, String personId);

/// Reprend pour le compte [targetUid], qui vient de s'ouvrir, les données
/// qu'un invité a marquées pour lui. [keptPeople] : chaque fiche de l'invité
/// effacée comme doublon → la fiche gardée pour cette personne ; ce qui s'y
/// rattachait la suit. Une fiche absente garde son id.
typedef GuestDataTakeOver = Future<void> Function(
  String targetUid,
  Map<String, String> keptPeople,
);

/// Marque les données de l'invité [guestUid] pour le compte Google [email]
/// (lues sur le serveur, marques attendues jusqu'à son accusé), et renvoie de
/// quoi les reprendre une fois ce compte ouvert.
typedef GuestDataTransfer = Future<GuestDataTakeOver> Function(
  String guestUid,
  String email,
);

/// Effaceurs des données de chaque module, actif ou non : `app/` les fournit
/// depuis son registre, les features qui suppriment un compte ignorent les
/// modules. Sans eux, la suppression échoue plutôt que d'oublier des données.
final userDataErasersProvider = Provider<List<UserDataEraser>>(
  (ref) => throw UnimplementedError(
    'userDataErasersProvider is overridden by app/.',
  ),
);

/// Effaceurs de ce que chaque module garde sur une personne, actif ou non,
/// appelés quand sa fiche est supprimée : `app/` les fournit depuis son
/// registre, `birthday` ignore les modules. Vide sans `app/` (tests) : la
/// suppression de la personne ne dépend pas d'eux, et ce qui resterait
/// n'est montré nulle part et part avec le compte.
final personDataErasersProvider = Provider<List<PersonDataEraser>>(
  (ref) => const [],
);

/// Reprises d'invité de chaque module, actif ou non, hormis celles qu'une
/// feature fait elle-même (les anniversaires et leurs doublons) : `app/` les
/// fournit depuis son registre.
final guestDataTransfersProvider = Provider<List<GuestDataTransfer>>(
  (ref) => throw UnimplementedError(
    'guestDataTransfersProvider is overridden by app/.',
  ),
);
