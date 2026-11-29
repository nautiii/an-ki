import 'package:an_ki/features/finances/domain/operation_identity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String key({
    DateTime? day,
    int amount = -1250,
    String label = 'PRIMEUR DU COIN',
  }) => operationIdentityKey(
    day: day ?? DateTime(2026, 11, 27),
    amountCents: amount,
    rawLabel: label,
  );

  test('the same line gives the same id, spaces aside', () {
    expect(
      operationId(identityKey: key(), occurrence: 0),
      operationId(
        identityKey: key(label: '  PRIMEUR   DU COIN '),
        occurrence: 0,
      ),
    );
  });

  test('ids are 16 hexadecimal digits', () {
    expect(
      operationId(identityKey: key(), occurrence: 0),
      matches(RegExp(r'^[0-9a-f]{16}$')),
    );
  });

  test('day, amount, label and rank each change the id', () {
    final base = operationId(identityKey: key(), occurrence: 0);
    expect({
      base,
      operationId(identityKey: key(day: DateTime(2026, 11, 28)), occurrence: 0),
      operationId(identityKey: key(amount: -1251), occurrence: 0),
      operationId(identityKey: key(label: 'KIOSQUE'), occurrence: 0),
      operationId(identityKey: key(), occurrence: 1),
    }, hasLength(5));
  });

  test('stays the same from one run to the next', () {
    // Valeur figée : un changement de l'algorithme dupliquerait toutes les
    // opérations au prochain import.
    expect(
      operationId(identityKey: key(), occurrence: 0),
      operationId(
        identityKey: '2026-11-27|-1250|PRIMEUR DU COIN',
        occurrence: 0,
      ),
    );
    expect(operationId(identityKey: key(), occurrence: 0), '8cffe001b5c59e2d');
    expect(operationId(identityKey: '', occurrence: 0), '08e31007b58142b1');
  });
}
