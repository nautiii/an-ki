/// Échecs autour des idées cadeaux ; l'UI choisit les mots.
enum IdeaFailure implements Exception {
  /// Les idées n'ont pas pu être lues, ou une écriture a été refusée.
  failed,

  /// Aucune app n'a ouvert le lien.
  linkUnavailable,
}
