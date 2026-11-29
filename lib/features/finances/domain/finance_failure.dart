/// Échecs de Finances, traduits en texte par l'UI.
enum FinanceFailure implements Exception {
  /// Personne n'est connecté.
  signedOut,

  /// Le fichier n'a pas les colonnes d'un relevé BoursoBank connu.
  unknownFormat,

  /// Relevé reconnu, mais aucune opération lisible.
  emptyStatement,

  /// Fichier trop gros pour un relevé (plus de [maxStatementBytes]).
  fileTooLarge,

  /// Le fichier choisi n'a pas pu être lu.
  unreadableFile,

  /// Des opérations chiffrées sur un autre téléphone (ou avant une
  /// réinstallation) sont là, sans leur clé : rien ne s'écrit par-dessus.
  foreignData,

  /// Premier import sur ce téléphone, hors ligne : le serveur doit d'abord
  /// confirmer qu'aucune donnée n'existe déjà.
  firstImportOffline,

  /// Un document ne s'ouvre pas avec la clé de ce téléphone (abîmé, déplacé,
  /// ou scellé par une autre clé).
  undecryptable,

  /// Le stockage sécurisé du téléphone n'a pas pu lire ou écrire la clé.
  keyStorage,

  /// Firestore a refusé la lecture ou l'écriture (réseau, droits).
  storage,
}

/// Taille au-delà de laquelle un fichier n'est pas lu : un relevé de deux ans
/// tient en quelques centaines de kilo-octets.
const maxStatementBytes = 5 * 1024 * 1024;
