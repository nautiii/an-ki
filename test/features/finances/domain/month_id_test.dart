import 'package:an_ki/features/finances/domain/month_id.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const january = MonthId(year: 2026, month: 1);
  const december = MonthId(year: 2025, month: 12);

  test('writes and reads its key', () {
    expect(january.key, '2026-01');
    expect(MonthId.tryParse('2026-01'), january);
    expect(MonthId.tryParse('2026-13'), isNull);
    expect(MonthId.tryParse('2026-1'), isNull);
    expect(MonthId.tryParse('main'), isNull);
  });

  test('steps across years', () {
    expect(january.previous, december);
    expect(december.next, january);
    expect(january.minus(13), const MonthId(year: 2024, month: 12));
    expect(january.minus(0), january);
  });

  test('knows its days and order', () {
    expect(MonthId.of(DateTime(2026, 2, 14)).length, 28);
    expect(const MonthId(year: 2028, month: 2).length, 29);
    expect(january.start, DateTime(2026));
    expect(december.isBefore(january), isTrue);
    expect([january, december]..sort(), [december, january]);
  });
}
