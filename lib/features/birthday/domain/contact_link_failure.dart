/// Échecs autour de la liaison d'une personne à son contact ; l'UI choisit
/// les mots.
enum ContactLinkFailure implements Exception {
  /// Le sélecteur de contacts du système ne s'est pas ouvert, ou n'a rien
  /// rendu de lisible.
  pickerUnavailable,

  /// La liaison n'a pas pu être lue, enregistrée ou effacée sur ce téléphone.
  storageFailed,

  /// Aucune app ne compose le numéro, ou n'envoie de message.
  appUnavailable,

  /// L'accès aux contacts est refusé : rien à chercher.
  accessDenied,

  /// Aucun contact ne porte ce nom avec un numéro, ou plusieurs sans qu'on
  /// sache lequel choisir.
  noMatch,
}
