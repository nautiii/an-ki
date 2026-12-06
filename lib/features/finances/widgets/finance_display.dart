import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// Rendu des chiffres et des dates de Finances, dans la langue de l'app.
extension FinanceDisplay on BuildContext {
  String get _locale => Localizations.localeOf(this).languageCode;

  /// [cents] en euros : « 1 234,56 € », « -12,50 € ». [signed] ajoute « + »
  /// devant une rentrée. intl groupe les milliers par une espace fine
  /// (U+202F), absente d'Outfit : l'espace insécable s'affiche à sa place.
  String euros(int cents, {bool signed = false}) {
    final text = NumberFormat.currency(
      locale: _locale,
      symbol: '€',
    ).format(cents / 100).replaceAll('\u202f', '\u00a0');
    return signed && cents > 0 ? '+$text' : text;
  }

  /// Titre d'un mois : « Novembre 2026 ».
  String monthTitle(MonthId month) => toBeginningOfSentenceCase(
    DateFormat.yMMMM(_locale).format(month.start),
    _locale,
  );

  /// Nom d'un mois dans une phrase : « octobre ».
  String monthName(MonthId month) =>
      DateFormat.MMMM(_locale).format(month.start);

  /// Jour d'une opération : « Jeudi 27 novembre ».
  String operationDay(DateTime day) => toBeginningOfSentenceCase(
    DateFormat.MMMMEEEEd(_locale).format(day),
    _locale,
  );

  /// Date courte : « 28 novembre ».
  String shortDate(DateTime day) => DateFormat.MMMMd(_locale).format(day);

  /// Nom d'une catégorie ; « À catégoriser » pour la catégorie vide.
  String categoryName(String category) =>
      category.isEmpty ? l10n.financeUncategorized : category;

  /// Libellé d'une opération ; « Opération sans libellé » quand la banque
  /// n'avait mis que des numéros, qu'AnKi ne garde pas.
  String operationLabel(String label) =>
      label.isEmpty ? l10n.financeUnlabelledOperation : label;
}
