/// Une opération du compte courant, telle que Finances la garde : ce qu'un
/// écran affiche, rien de plus (ni numéro de compte, ni solde, ni libellé
/// brut de la banque).
class const FinanceOperation({
  /// Identifiant stable ([operationId]) : réimporter un relevé n'ajoute rien.
  required final String id,

  /// Date de l'opération, à minuit.
  required final DateTime day,

  /// Montant en centimes d'euro : négatif pour une dépense, positif pour une
  /// rentrée.
  required final int amountCents,

  /// Libellé affiché : celui que suggère la banque, sinon le sien nettoyé.
  required final String label,

  /// Catégorie qui compte dans les totaux ; vide : à catégoriser.
  required final String category,

  /// Sous-catégorie de la banque, affichée sous le libellé.
  final String? subcategory,
}) {
  /// Rangée dans [category] : la sous-catégorie de la banque ne vaut plus
  /// quand l'utilisateur choisit lui-même.
  FinanceOperation withCategory(String category) => FinanceOperation(
    id: id,
    day: day,
    amountCents: amountCents,
    label: label,
    category: category,
  );

  @override
  bool operator ==(Object other) =>
      other is FinanceOperation &&
      other.id == id &&
      other.day == day &&
      other.amountCents == amountCents &&
      other.label == label &&
      other.category == category &&
      other.subcategory == subcategory;

  @override
  int get hashCode =>
      Object.hash(id, day, amountCents, label, category, subcategory);
}
