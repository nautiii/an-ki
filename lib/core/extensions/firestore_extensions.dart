import 'package:cloud_firestore/cloud_firestore.dart';

/// Écritures groupées au-delà de la limite Firestore d'opérations par lot.
extension BatchedWrites on FirebaseFirestore {
  /// Limite Firestore d'opérations par lot.
  static const batchLimit = 500;

  /// Écritures de documents entiers par lot ([writeInBatches] `perBatch`) :
  /// une requête de commit ne dépasse pas 10 Mio, et une fiche avec sa photo
  /// en base64 pèse jusqu'à une centaine de Ko.
  static const wholeDocumentsPerBatch = 50;

  /// Applique [write] à chaque élément de [items], par lots d'au plus
  /// [perBatch] opérations ([batchLimit] par défaut), tous envoyés d'un
  /// coup : Firestore les applique au cache local aussitôt, le Future attend
  /// l'accusé du serveur.
  Future<void> writeInBatches<T>(
    Iterable<T> items,
    void Function(WriteBatch batch, T item) write, {
    int perBatch = batchLimit,
  }) {
    assert(perBatch > 0 && perBatch <= batchLimit);
    final list = items.toList();
    final commits = <Future<void>>[];
    for (var start = 0; start < list.length; start += perBatch) {
      final batch = this.batch();
      for (final item in list.skip(start).take(perBatch)) {
        write(batch, item);
      }
      commits.add(batch.commit());
    }
    return Future.wait(commits);
  }
}
