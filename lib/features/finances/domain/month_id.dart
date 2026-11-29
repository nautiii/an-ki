/// Un mois du calendrier, clé des documents de Finances (`2026-11`).
class const MonthId({required final int year, required final int month})
    implements Comparable<MonthId> {
  /// Le mois de [day].
  factory MonthId.of(DateTime day) => MonthId(year: day.year, month: day.month);

  /// Mois écrit `yyyy-MM` ([key]) ; null pour tout autre texte.
  static MonthId? tryParse(String key) {
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(key);
    if (match == null) return null;
    final month = int.parse(match.group(2)!);
    if (month < 1 || month > 12) return null;
    return MonthId(year: int.parse(match.group(1)!), month: month);
  }

  /// Clé du document : `yyyy-MM`.
  String get key =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

  /// Premier jour du mois, à minuit.
  DateTime get start => DateTime(year, month);

  /// Nombre de jours du mois.
  int get length => DateTime(year, month + 1, 0).day;

  MonthId get previous => month == 1
      ? MonthId(year: year - 1, month: 12)
      : MonthId(year: year, month: month - 1);

  MonthId get next => month == 12
      ? MonthId(year: year + 1, month: 1)
      : MonthId(year: year, month: month + 1);

  /// Le mois [count] mois avant celui-ci.
  MonthId minus(int count) {
    final index = year * 12 + (month - 1) - count;
    return MonthId(year: index ~/ 12, month: index % 12 + 1);
  }

  bool isBefore(MonthId other) => compareTo(other) < 0;

  @override
  int compareTo(MonthId other) => year != other.year
      ? year.compareTo(other.year)
      : month.compareTo(other.month);

  @override
  bool operator ==(Object other) =>
      other is MonthId && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => key;
}
