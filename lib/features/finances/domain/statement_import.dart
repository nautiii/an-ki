import 'package:an_ki/features/finances/domain/bourso_statement.dart';
import 'package:an_ki/features/finances/domain/finance_month.dart';
import 'package:an_ki/features/finances/domain/finance_operation.dart';
import 'package:an_ki/features/finances/domain/finance_settings.dart';
import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:an_ki/features/finances/domain/operation_identity.dart';
import 'package:an_ki/features/finances/domain/operation_label.dart';
import 'package:flutter/foundation.dart';

/// Mois que Finances garde : les 24 derniers, celui du jour compris.
const keptMonths = 24;

/// Le plus ancien mois gardé quand on est le [today].
MonthId oldestKeptMonth(DateTime today) =>
    MonthId.of(today).minus(keptMonths - 1);

/// Compte rendu d'un import, montré à l'utilisateur.
class const ImportReport({
  /// Lignes lues dans le fichier.
  required final int read,

  /// Opérations nouvelles, ajoutées.
  required final int added,

  /// Opérations déjà importées : laissées telles quelles (catégorie choisie
  /// comprise).
  required final int alreadyKnown,

  /// Opérations plus anciennes que la conservation ([keptMonths]), ignorées.
  required final int tooOld,

  /// Lignes sautées : date ou montant illisible.
  required final int skipped,

  /// Parmi les ajoutées, celles sans catégorie.
  required final int uncategorized,

  /// Le plus récent mois du relevé gardé ; null s'il n'en reste aucun.
  final MonthId? latestMonth,
}) {
  @override
  bool operator ==(Object other) =>
      other is ImportReport &&
      other.read == read &&
      other.added == added &&
      other.alreadyKnown == alreadyKnown &&
      other.tooOld == tooOld &&
      other.skipped == skipped &&
      other.uncategorized == uncategorized &&
      other.latestMonth == latestMonth;

  @override
  int get hashCode => Object.hash(
    read,
    added,
    alreadyKnown,
    tooOld,
    skipped,
    uncategorized,
    latestMonth,
  );
}

/// Ce qu'un import écrit : les mois qui gagnent des opérations, ceux qui
/// sortent de la conservation, et le compte rendu.
class const ImportPlan({
  required final List<FinanceMonth> changedMonths,
  required final List<MonthId> expiredMonths,
  required final ImportReport report,
}) {
  @override
  bool operator ==(Object other) =>
      other is ImportPlan &&
      listEquals(other.changedMonths, changedMonths) &&
      listEquals(other.expiredMonths, expiredMonths) &&
      other.report == report;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(changedMonths),
    Object.hashAll(expiredMonths),
    report,
  );
}

/// Import de [statement] dans les mois [existing], le [today].
///
/// Une opération déjà connue (même identifiant, [operationId]) ne change
/// pas : sa catégorie, peut-être choisie par l'utilisateur, reste. Une
/// nouvelle prend la catégorie que l'utilisateur a choisie pour son libellé
/// ([FinanceSettings.categoryFor]), sinon la catégorie parente de la banque,
/// sinon sa catégorie, sinon aucune. Les opérations plus anciennes que
/// [keptMonths] mois sont ignorées, et les mois déjà gardés au-delà sortent.
/// Les opérations d'un mois sont rangées de la plus récente à la plus
/// ancienne, l'ordre du fichier à jour égal.
ImportPlan planImport({
  required Statement statement,
  required Map<MonthId, FinanceMonth> existing,
  required FinanceSettings settings,
  required DateTime today,
}) {
  final oldest = oldestKeptMonth(today);
  final occurrences = <String, int>{};
  final knownIds = {
    for (final month in existing.values)
      for (final operation in month.operations) operation.id,
  };
  final additions = <MonthId, List<FinanceOperation>>{};
  var alreadyKnown = 0;
  var tooOld = 0;
  var uncategorized = 0;
  MonthId? latest;

  for (final line in statement.lines) {
    final key = operationIdentityKey(
      day: line.day,
      amountCents: line.amountCents,
      rawLabel: line.rawLabel,
    );
    final occurrence = occurrences[key] ?? 0;
    occurrences[key] = occurrence + 1;
    final month = MonthId.of(line.day);
    if (month.isBefore(oldest)) {
      tooOld++;
      continue;
    }
    if (latest == null || latest.isBefore(month)) latest = month;
    final id = operationId(identityKey: key, occurrence: occurrence);
    if (!knownIds.add(id)) {
      alreadyKnown++;
      continue;
    }
    final label = displayLabel(line);
    final chosen = settings.categoryFor(label);
    final category = chosen ?? line.parentCategory ?? line.category ?? '';
    if (category.isEmpty) uncategorized++;
    additions
        .putIfAbsent(month, () => [])
        .add(
          FinanceOperation(
            id: id,
            day: line.day,
            amountCents: line.amountCents,
            label: label,
            category: category,
            subcategory:
                chosen == null &&
                    line.parentCategory != null &&
                    line.category != line.parentCategory
                ? line.category
                : null,
          ),
        );
  }

  final changed = [
    for (final MapEntry(key: month, value: added) in additions.entries)
      FinanceMonth(
        id: month,
        operations: newestFirst([...?existing[month]?.operations, ...added]),
      ),
  ]..sort((a, b) => b.id.compareTo(a.id));

  final added = additions.values.fold(0, (sum, list) => sum + list.length);
  return ImportPlan(
    changedMonths: changed,
    expiredMonths: [
      for (final month in existing.keys)
        if (month.isBefore(oldest)) month,
    ]..sort(),
    report: ImportReport(
      read: statement.lines.length,
      added: added,
      alreadyKnown: alreadyKnown,
      tooOld: tooOld,
      skipped: statement.skippedLines,
      uncategorized: uncategorized,
      latestMonth: latest,
    ),
  );
}

/// [operations] de la plus récente à la plus ancienne ; à jour égal, dans
/// leur ordre (tri stable).
List<FinanceOperation> newestFirst(Iterable<FinanceOperation> operations) {
  final indexed = operations.indexed.toList()
    ..sort((a, b) {
      final byDay = b.$2.day.compareTo(a.$2.day);
      return byDay != 0 ? byDay : a.$1.compareTo(b.$1);
    });
  return [for (final (_, operation) in indexed) operation];
}
