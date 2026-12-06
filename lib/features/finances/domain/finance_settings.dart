import 'package:an_ki/core/text/text_folding.dart';
import 'package:flutter/foundation.dart';

/// Réglages de Finances, chiffrés comme les opérations : les catégories que
/// l'utilisateur a choisies par libellé, celles qu'il laisse hors budget, la
/// date du dernier import.
class const FinanceSettings({
  /// Libellé replié ([foldForMatching]) → catégorie, appliquée aux imports
  /// suivants.
  final Map<String, String> labelRules = const {},

  /// Catégories hors budget : ni dépense ni rentrée (virements vers ses
  /// propres comptes, débit différé de la carte).
  final Set<String> excludedCategories = const {},

  /// Dernier import réussi ; null avant le premier.
  final DateTime? lastImportAt,
}) {
  static const empty = FinanceSettings();

  /// Catégorie que l'utilisateur a choisie pour [label] ; null s'il n'en a
  /// pas choisi, ou si le libellé est vide : rien ne le relie à d'autres
  /// opérations.
  String? categoryFor(String label) {
    final folded = foldForMatching(label);
    return folded.isEmpty ? null : labelRules[folded];
  }

  bool isExcluded(String category) => excludedCategories.contains(category);

  /// Réglages modifiés. Un argument null signifie « inchangé ».
  FinanceSettings copyWith({
    Map<String, String>? labelRules,
    Set<String>? excludedCategories,
    DateTime? lastImportAt,
  }) => FinanceSettings(
    labelRules: labelRules ?? this.labelRules,
    excludedCategories: excludedCategories ?? this.excludedCategories,
    lastImportAt: lastImportAt ?? this.lastImportAt,
  );

  @override
  bool operator ==(Object other) =>
      other is FinanceSettings &&
      mapEquals(other.labelRules, labelRules) &&
      setEquals(other.excludedCategories, excludedCategories) &&
      other.lastImportAt == lastImportAt;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(
      labelRules.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
    Object.hashAllUnordered(excludedCategories),
    lastImportAt,
  );
}
