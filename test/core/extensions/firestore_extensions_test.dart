import 'package:an_ki/core/extensions/firestore_extensions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// Compte les lots ouverts.
class _CountingFirestore extends FakeFirebaseFirestore {
  var batches = 0;

  @override
  WriteBatch batch() {
    batches++;
    return super.batch();
  }
}

void main() {
  late FakeFirebaseFirestore firestore;

  setUp(() => firestore = FakeFirebaseFirestore());

  test('writes every item, past the 500 operations of a batch', () async {
    final items = [for (var i = 0; i < 1001; i++) i];

    await firestore.writeInBatches(
      items,
      (batch, i) => batch.set(firestore.collection('c').doc('$i'), {'i': i}),
    );

    expect((await firestore.collection('c').get()).docs, hasLength(1001));
  });

  test('cuts the batches at 500 operations by default', () async {
    final counting = _CountingFirestore();

    await counting.writeInBatches([
      for (var i = 0; i < 1001; i++) i,
    ], (batch, i) => batch.set(counting.collection('c').doc('$i'), {'i': i}));

    expect(counting.batches, 3);
  });

  test('cuts smaller batches when asked, writing every item', () async {
    final counting = _CountingFirestore();

    await counting.writeInBatches(
      [for (var i = 0; i < 120; i++) i],
      (batch, i) => batch.set(counting.collection('c').doc('$i'), {'i': i}),
      perBatch: BatchedWrites.wholeDocumentsPerBatch,
    );

    expect(counting.batches, 3);
    expect((await counting.collection('c').get()).docs, hasLength(120));
  });

  test('does nothing without items', () async {
    await firestore.writeInBatches(
      const <int>[],
      (batch, i) => fail('no write expected'),
    );

    expect((await firestore.collection('c').get()).docs, isEmpty);
  });
}
