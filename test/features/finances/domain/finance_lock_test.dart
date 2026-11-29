import 'package:an_ki/features/finances/domain/finance_lock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final away = DateTime(2026, 11, 29, 10);

  test('relocks after five minutes away, not before', () {
    expect(
      shouldRelock(
        backgroundedAt: away,
        now: away.add(const Duration(minutes: 4, seconds: 59)),
      ),
      isFalse,
    );
    expect(
      shouldRelock(backgroundedAt: away, now: away.add(relockAfter)),
      isTrue,
    );
  });

  test('relocks when the clock went back', () {
    expect(
      shouldRelock(
        backgroundedAt: away,
        now: away.subtract(const Duration(minutes: 1)),
      ),
      isTrue,
    );
  });

  test('opens, closes and remembers when it went to the background', () {
    const lock = FinanceLock(deviceSecure: true);

    expect(lock.unlocked, isFalse);
    expect(lock.opened, const FinanceLock(deviceSecure: true, unlocked: true));
    expect(lock.opened.backgroundedSince(away).backgroundedAt, away);
    expect(lock.opened.backgroundedSince(away).unlocked, isTrue);
    expect(lock.opened.backgroundedSince(away).opened.backgroundedAt, isNull);
    expect(lock.opened.closed, lock);
  });
}
