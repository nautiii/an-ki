import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/domain/release_date.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/shelf_failure.dart';
import 'package:an_ki/features/books/domain/shelf_takeover.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

final _added = DateTime(2026, 11, 8, 9, 30);

Volume _volume(
  String id, {
  String? seriesId,
  int? number,
  String title = 'One Piece',
  LookupState lookup = LookupState.found,
  List<String> authors = const ['Eiichirō Oda'],
}) => Volume(
  id: id,
  seriesId: seriesId,
  number: number,
  isbn: id,
  title: title,
  authors: authors,
  lookup: lookup,
  addedAt: _added,
);

Series _series(
  String id, {
  String name = 'One Piece',
  List<String> keys = const ['one piece'],
}) => Series(id: id, name: name, keys: keys, complete: false);

void main() {
  late FakeFirebaseFirestore db;
  late BookshelfRepository repository;

  CollectionReference<Map<String, dynamic>> seriesOf(String uid) =>
      db.collection('user').doc(uid).collection('bookSeries');
  CollectionReference<Map<String, dynamic>> volumesOf(String uid) =>
      db.collection('user').doc(uid).collection('bookVolumes');

  setUp(() {
    db = FakeFirebaseFirestore();
    repository = BookshelfRepository(firestore: db);
  });

  group('reading', () {
    test('streams the series and volumes of one user only', () async {
      await seriesOf('u1').doc('s1').set({
        'name': 'One Piece',
        'keys': ['one piece'],
        'complete': true,
        'next': {
          'number': 109,
          'status': 'announced',
          'date': '2026-12',
          'source': 'user',
          'checkedAt': Timestamp.fromDate(_added),
          'coverUrl': 'https://img/109.jpg',
        },
        'createdAt': Timestamp.fromDate(_added),
      });
      await seriesOf('u2')
          .doc('s2')
          .set({'name': 'Naruto', 'keys': <String>[]});
      await volumesOf('u1').doc('9782344059568').set({
        'seriesId': 's1',
        'number': 108,
        'isbn': '9782344059568',
        'title': 'One Piece',
        'authors': ['Eiichirō Oda'],
        'imageUrl': 'https://img/108.jpg',
        'publisher': 'Glénat',
        'publishedDate': '2024-09-04',
        'lookup': 'found',
        'addedAt': Timestamp.fromDate(_added),
      });
      await volumesOf('u2').doc('v2').set({'title': 'Naruto'});

      expect(await repository.watchSeries('u1').first, [
        Series(
          id: 's1',
          name: 'One Piece',
          keys: const ['one piece'],
          complete: true,
          next: NextVolumeInfo(
            number: 109,
            status: ReleaseStatus.announced,
            date: const ReleaseDate(year: 2026, month: 12),
            source: ReleaseSource.user,
            checkedAt: _added,
            coverUrl: 'https://img/109.jpg',
          ),
        ),
      ]);
      expect(await repository.watchVolumes('u1').first, [
        Volume(
          id: '9782344059568',
          seriesId: 's1',
          number: 108,
          isbn: '9782344059568',
          title: 'One Piece',
          authors: const ['Eiichirō Oda'],
          imageUrl: 'https://img/108.jpg',
          publisher: 'Glénat',
          publishedDate: '2024-09-04',
          lookup: LookupState.found,
          addedAt: _added,
        ),
      ]);
    });

    test('reads odd and partial documents with defaults', () async {
      await seriesOf('u1').doc('s1').set({
        'keys': ['a', 3, null],
        'complete': 'yes',
        // Statut inconnu (version plus récente) : pas d'information.
        'next': {
          'number': 2,
          'status': 'leaked',
          'source': 'bnf',
          'checkedAt': Timestamp.fromDate(_added),
        },
      });
      await seriesOf('u1').doc('s2').set({
        'name': 'Blacksad',
        'next': {
          'number': 8.0,
          'status': 'released',
          'date': 'bientôt',
          'source': 'bnf',
          'checkedAt': Timestamp.fromDate(_added),
        },
      });
      await volumesOf('u1').doc('v1').set({'number': 3.0, 'lookup': 'odd'});
      await volumesOf('u1').doc('v2').set({
        'title': 'Dune',
        'number': 2.5,
        'authors': 'Frank Herbert',
        'addedAt': '2026-11-08',
      });

      final series = await repository.watchSeries('u1').first;
      expect(series.first, _series('s1', name: '', keys: ['a']));
      expect(
        series.last.next,
        NextVolumeInfo(
          number: 8,
          status: ReleaseStatus.released,
          source: ReleaseSource.bnf,
          checkedAt: _added,
        ),
      );
      final volumes = await repository.watchVolumes('u1').first;
      expect(
        volumes.first,
        Volume(
          id: 'v1',
          number: 3,
          title: '',
          authors: const [],
          lookup: LookupState.pending,
          addedAt: DateTime.fromMillisecondsSinceEpoch(0),
        ),
      );
      expect(volumes.last.number, isNull);
      expect(volumes.last.authors, isEmpty);
      expect(volumes.last.lookup, LookupState.found);
    });

    test('fetches a shelf from the server', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);
      await repository.saveScannedVolume('u1', _volume('9782344059568'));

      final shelf = await repository.fetchShelf('u1');

      expect(shelf.series, [_series('s1')]);
      expect(shelf.volumes, [_volume('9782344059568')]);
      expect((await repository.fetchShelf('u2')).volumes, isEmpty);
    });
  });

  group('volumes', () {
    test('a scan writes the document of its ISBN, rescans included', () async {
      final pending = Volume(
        id: '9782344059568',
        isbn: '9782344059568',
        title: '',
        authors: const [],
        lookup: LookupState.pending,
        addedAt: _added,
      );
      await repository.saveScannedVolume('u1', pending);
      await repository.saveScannedVolume(
        'u1',
        _volume('9782344059568', seriesId: 's1', number: 108),
      );
      // Un tome en attente réécrit ensuite n'efface ni le titre, ni la série,
      // ni l'état trouvé.
      await repository.saveScannedVolume('u1', pending);

      final doc = await volumesOf('u1').doc('9782344059568').get();
      expect(doc.data(), {
        'seriesId': 's1',
        'number': 108,
        'isbn': '9782344059568',
        'title': 'One Piece',
        'authors': ['Eiichirō Oda'],
        'lookup': 'found',
        'addedAt': Timestamp.fromDate(_added),
      });
      expect((await volumesOf('u1').get()).docs, hasLength(1));
    });

    test('a volume that opens a series writes both together', () async {
      await repository.saveScannedVolume(
        'u1',
        _volume('v1', seriesId: 's1', number: 1),
        withSeries: (series: _series('s1'), createdAt: _added),
      );
      final shelf = await repository.fetchShelf('u1');
      expect(shelf.series, [_series('s1')]);
      expect(shelf.volumes, [_volume('v1', seriesId: 's1', number: 1)]);
      expect(
        (await seriesOf('u1').doc('s1').get()).data()!['createdAt'],
        Timestamp.fromDate(_added),
      );
    });

    test('with its series, a volume is still merged, not replaced', () async {
      await repository.saveScannedVolume('u1', _volume('v1'));

      await repository.saveScannedVolume(
        'u1',
        Volume(
          id: 'v1',
          seriesId: 's1',
          number: 1,
          title: '',
          authors: const [],
          lookup: LookupState.pending,
          addedAt: _added,
        ),
        withSeries: (series: _series('s1'), createdAt: _added),
      );

      final data = (await volumesOf('u1').doc('v1').get()).data()!;
      expect(
        (data['title'], data['lookup'], data['seriesId']),
        ('One Piece', 'found', 's1'),
      );
    });

    test('a scan removes the volumes it replaces in the same batch', () async {
      final byHand = Volume(
        id: 'by-hand',
        seriesId: 's1',
        number: 3,
        title: '',
        authors: const [],
        lookup: LookupState.found,
        addedAt: _added,
      );
      await repository.addManualVolumes('u1', [byHand]);
      await volumesOf('u2').doc('by-hand').set({'title': 'Autre compte'});

      await repository.saveScannedVolume(
        'u1',
        _volume('9782723488525', seriesId: 's1', number: 3),
        replacing: ['by-hand'],
      );

      final shelf = await repository.fetchShelf('u1');
      expect(shelf.volumes.map((v) => v.id), ['9782723488525']);
      expect((await volumesOf('u2').doc('by-hand').get()).exists, isTrue);
    });

    test(
      'completes an existing volume, never recreates a removed one',
      () async {
        final pending = Volume(
          id: 'p1',
          seriesId: 's1',
          number: 3,
          title: '',
          authors: const [],
          lookup: LookupState.pending,
          addedAt: _added,
        );
        await repository.addManualVolumes('u1', [pending]);
        final completed = Volume(
          id: 'p1',
          seriesId: 's1',
          number: 3,
          isbn: '9782723488525',
          title: 'One Piece - Tome 3',
          authors: const ['Eiichirō Oda'],
          publisher: 'Glénat',
          lookup: LookupState.found,
          addedAt: _added,
        );

        await repository.completeVolume('u1', completed);
        expect((await repository.fetchShelf('u1')).volumes, [completed]);

        await repository.deleteVolumes('u1', ['p1']);
        await expectLater(
          repository.completeVolume('u1', completed),
          throwsA(isA<ShelfFailure>()),
        );
        expect((await volumesOf('u1').doc('p1').get()).exists, isFalse);
      },
    );

    test('a removal or a move takes the series it empties', () async {
      await seriesOf('u1').doc('s1').set({'name': 'One Piece'});
      await seriesOf('u1').doc('s2').set({'name': 'Blacksad'});
      await repository.saveScannedVolume('u1', _volume('v1'));
      await repository.saveScannedVolume('u1', _volume('v2'));

      await repository.deleteVolumes('u1', ['v1'], emptiedSeries: ['s1']);
      expect((await seriesOf('u1').doc('s1').get()).exists, isFalse);
      expect((await volumesOf('u1').doc('v1').get()).exists, isFalse);

      await repository.classifyVolume(
        'u1',
        'v2',
        seriesId: null,
        number: null,
        emptiedSeries: ['s2'],
      );
      expect((await seriesOf('u1').doc('s2').get()).exists, isFalse);
      expect((await volumesOf('u1').doc('v2').get()).exists, isTrue);
    });

    test(
      'a move replaces and empties in one batch, for its user only',
      () async {
        await seriesOf('u1').doc('s1').set({'name': 'One Piece'});
        await seriesOf('u2').doc('s1').set({'name': 'One Piece'});
        await repository.saveScannedVolume('u1', _volume('v1'));
        await repository.saveScannedVolume('u1', _volume('by-hand'));

        await repository.classifyVolume(
          'u1',
          'v1',
          seriesId: 's9',
          number: 3,
          replacing: ['by-hand'],
          emptiedSeries: ['s1'],
        );

        expect((await volumesOf('u1').doc('by-hand').get()).exists, isFalse);
        expect((await seriesOf('u1').doc('s1').get()).exists, isFalse);
        expect((await seriesOf('u2').doc('s1').get()).exists, isTrue);
      },
    );

    test('deletes several volumes of one user', () async {
      await repository.saveScannedVolume('u1', _volume('v1'));
      await repository.saveScannedVolume('u1', _volume('v2'));
      await repository.saveScannedVolume('u1', _volume('v3'));
      await repository.saveScannedVolume('u2', _volume('v1'));

      await repository.deleteVolumes('u1', ['v1', 'v2']);

      expect((await repository.fetchShelf('u1')).volumes.map((v) => v.id), [
        'v3',
      ]);
      expect((await repository.fetchShelf('u2')).volumes, hasLength(1));
    });

    test('a volume without ISBN nor state reads as pending', () async {
      await volumesOf('u1').doc('p1').set({
        'seriesId': 's1',
        'number': 3,
        'addedAt': Timestamp.fromDate(_added),
      });

      final volume = (await repository.fetchShelf('u1')).volumes.single;
      expect((volume.isbn, volume.lookup), (null, LookupState.pending));
    });

    // Un lot refusé n'est pas testé ici : FakeFirebaseFirestore donne un
    // WriteBatch neuf à chaque batch(), que mock_exceptions ne peut viser ;
    // la traduction passe par le même _guard que les écritures simples.

    test('classifies, unclassifies and deletes a volume', () async {
      await repository.saveScannedVolume('u1', _volume('v1'));

      await repository.classifyVolume('u1', 'v1', seriesId: 's1', number: 4);
      var data = (await volumesOf('u1').doc('v1').get()).data()!;
      expect((data['seriesId'], data['number']), ('s1', 4));

      await repository.classifyVolume('u1', 'v1', seriesId: null, number: null);
      data = (await volumesOf('u1').doc('v1').get()).data()!;
      expect(data.containsKey('seriesId'), isFalse);
      expect(data.containsKey('number'), isFalse);

      await repository.deleteVolumes('u1', ['v1']);
      expect((await volumesOf('u1').doc('v1').get()).exists, isFalse);
    });

    test('classifying a volume removes the ones it replaces', () async {
      await repository.saveScannedVolume('u1', _volume('v1'));
      await repository.saveScannedVolume('u1', _volume('by-hand'));
      await repository.saveScannedVolume('u1', _volume('kept'));

      await repository.classifyVolume(
        'u1',
        'v1',
        seriesId: 's1',
        number: 4,
        replacing: ['by-hand'],
      );

      final data = (await volumesOf('u1').doc('v1').get()).data()!;
      expect((data['seriesId'], data['number']), ('s1', 4));
      expect((await volumesOf('u1').doc('by-hand').get()).exists, isFalse);
      expect((await volumesOf('u1').doc('kept').get()).exists, isTrue);
    });

    test('translates Firestore errors into shelf failures', () async {
      await repository.saveScannedVolume('u1', _volume('v1'));
      final doc = volumesOf('u1').doc('v1');
      whenCalling(Invocation.method(#update, null))
          .on(doc)
          .thenThrow(
            FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
            ),
          );
      whenCalling(Invocation.method(#delete, null))
          .on(doc)
          .thenThrow(
            FirebaseException(plugin: 'cloud_firestore', code: 'internal'),
          );

      await expectLater(
        repository.classifyVolume('u1', 'v1', seriesId: 's', number: 1),
        throwsA(ShelfFailure.denied),
      );
      await expectLater(
        repository.deleteVolumes('u1', ['v1']),
        throwsA(ShelfFailure.failed),
      );
    });
  });

  group('manual volumes', () {
    Volume manual(String id, int number, {String seriesId = 's1'}) => Volume(
      id: id,
      seriesId: seriesId,
      number: number,
      title: '',
      authors: const [],
      lookup: LookupState.found,
      addedAt: _added,
    );

    test('hands out distinct client ids', () {
      expect(repository.newVolumeId('u1'), isNotEmpty);
      expect(repository.newVolumeId('u1'), isNot(repository.newVolumeId('u1')));
    });

    test(
      'writes a new series and its volumes, without ISBN or title',
      () async {
        await repository.addManualVolumes(
          'u1',
          [manual('a', 1), manual('b', 2)],
          withSeries: (series: _series('s1'), createdAt: _added),
        );

        expect((await seriesOf('u1').doc('s1').get()).data(), {
          'name': 'One Piece',
          'keys': ['one piece'],
          'createdAt': Timestamp.fromDate(_added),
        });
        expect((await volumesOf('u1').doc('a').get()).data(), {
          'seriesId': 's1',
          'number': 1,
          'lookup': 'found',
          'addedAt': Timestamp.fromDate(_added),
        });
        final data = (await volumesOf('u1').doc('b').get()).data()!;
        expect(data['number'], 2);
        expect(data.containsKey('isbn'), isFalse);
        expect(data.containsKey('title'), isFalse);
      },
    );

    test('marks an existing series complete', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);

      await repository.addManualVolumes('u1', [
        manual('a', 3),
      ], completeSeriesId: 's1');

      final data = (await seriesOf('u1').doc('s1').get()).data()!;
      expect(data['complete'], isTrue);
      expect(data['keys'], ['one piece']);
      expect((await volumesOf('u1').doc('a').get()).exists, isTrue);
    });

    test('leaves the other accounts untouched', () async {
      await repository.createSeries('u2', _series('s1'), createdAt: _added);

      await repository.addManualVolumes(
        'u1',
        [manual('a', 1)],
        withSeries: (series: _series('s1'), createdAt: _added),
      );

      expect((await volumesOf('u2').get()).docs, isEmpty);
      expect((await seriesOf('u2').get()).docs, hasLength(1));
      expect((await volumesOf('u1').get()).docs, hasLength(1));
    });

    test('a refused write is a shelf failure', () async {
      // Marquer terminée une série absente : le lot est refusé.
      await expectLater(
        repository.addManualVolumes('u1', [
          manual('a', 1),
        ], completeSeriesId: 'missing'),
        throwsA(isA<ShelfFailure>()),
      );
    });
  });

  group('series', () {
    test('creates a series with a client id, dated', () async {
      final id = repository.newSeriesId('u1');
      expect(id, isNot(repository.newSeriesId('u1')));

      await repository.createSeries('u1', _series(id), createdAt: _added);

      expect((await seriesOf('u1').doc(id).get()).data(), {
        'name': 'One Piece',
        'keys': ['one piece'],
        'createdAt': Timestamp.fromDate(_added),
      });
    });

    test('a renamed series keeps its old keys', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);

      await repository.renameSeries(
        'u1',
        's1',
        name: 'One Piece (Glénat)',
        key: 'one piece glenat',
      );
      await repository.renameSeries(
        'u1',
        's1',
        name: 'One Piece (Glénat)',
        key: 'one piece glenat',
      );

      final data = (await seriesOf('u1').doc('s1').get()).data()!;
      expect(data['name'], 'One Piece (Glénat)');
      expect(data['keys'], ['one piece', 'one piece glenat']);
    });

    test('merges a series into another, keys and volumes included', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);
      await repository.createSeries(
        'u1',
        _series('s2', name: 'One-Piece', keys: ['one piece fr']),
        createdAt: _added,
      );
      await repository.createSeries(
        'u1',
        _series('s3', name: 'Naruto', keys: ['naruto']),
        createdAt: _added,
      );
      await repository.saveScannedVolume('u1', _volume('a', seriesId: 's2'));
      await repository.saveScannedVolume('u1', _volume('b', seriesId: 's3'));
      await repository.saveScannedVolume('u2', _volume('c', seriesId: 's2'));

      await repository.mergeSeries(
        'u1',
        sourceId: 's2',
        targetId: 's1',
        keys: ['one piece fr'],
      );

      expect((await seriesOf('u1').doc('s2').get()).exists, isFalse);
      expect((await seriesOf('u1').doc('s1').get()).data()!['keys'], [
        'one piece',
        'one piece fr',
      ]);
      final volumes = await repository.fetchShelf('u1');
      expect(
        {for (final v in volumes.volumes) v.id: v.seriesId},
        {'a': 's1', 'b': 's3'},
      );
      expect((await volumesOf('u2').doc('c').get()).data()!['seriesId'], 's2');
    });

    test('merging a series into itself changes nothing', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);

      await repository.mergeSeries(
        'u1',
        sourceId: 's1',
        targetId: 's1',
        keys: ['x'],
      );

      expect((await seriesOf('u1').doc('s1').get()).data()!['keys'], [
        'one piece',
      ]);
    });

    test('deletes a series and its volumes, nothing else', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);
      await repository.createSeries(
        'u1',
        _series('s2', name: 'Naruto', keys: ['naruto']),
        createdAt: _added,
      );
      await repository.createSeries('u2', _series('s1'), createdAt: _added);
      await repository.saveScannedVolume(
        'u1',
        _volume('a', seriesId: 's1', number: 1),
      );
      await repository.saveScannedVolume(
        'u1',
        _volume('b', seriesId: 's1', number: 1000),
      );
      await repository.saveScannedVolume(
        'u1',
        _volume('c', seriesId: 's2', number: 1),
      );
      await repository.saveScannedVolume('u1', _volume('d'));
      await repository.saveScannedVolume(
        'u2',
        _volume('e', seriesId: 's1', number: 1),
      );

      await repository.deleteSeries('u1', 's1');

      expect((await seriesOf('u1').doc('s1').get()).exists, isFalse);
      expect((await seriesOf('u1').doc('s2').get()).exists, isTrue);
      final left = await repository.fetchShelf('u1');
      expect({for (final v in left.volumes) v.id}, {'c', 'd'});
      // Un autre compte garde sa série du même id et son tome.
      expect((await seriesOf('u2').doc('s1').get()).exists, isTrue);
      expect((await volumesOf('u2').doc('e').get()).exists, isTrue);
    });

    test('volumes without a valid number are detached, not deleted', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);
      await repository.saveScannedVolume(
        'u1',
        _volume('ok', seriesId: 's1', number: 3),
      );
      await repository.saveScannedVolume('u1', _volume('none', seriesId: 's1'));
      await repository.saveScannedVolume(
        'u1',
        _volume('zero', seriesId: 's1', number: 0),
      );
      await repository.saveScannedVolume(
        'u1',
        _volume('negative', seriesId: 's1', number: -1),
      );
      await repository.saveScannedVolume(
        'u1',
        _volume('big', seriesId: 's1', number: 1001),
      );

      await repository.deleteSeries('u1', 's1');

      expect((await seriesOf('u1').doc('s1').get()).exists, isFalse);
      // Le tome 0 est un tome de la série : il part avec elle.
      expect((await volumesOf('u1').doc('ok').get()).exists, isFalse);
      expect((await volumesOf('u1').doc('zero').get()).exists, isFalse);
      for (final id in ['none', 'negative', 'big']) {
        final data = (await volumesOf('u1').doc(id).get()).data()!;
        expect(data.containsKey('seriesId'), isFalse, reason: id);
        expect(data.containsKey('number'), isFalse, reason: id);
        expect(data['title'], 'One Piece');
      }
    });

    test('a number stored as a whole double is shelved, so deleted', () async {
      // Ancien document ou saisie à la console : 3.0 se lit 3, comme ailleurs.
      await repository.createSeries('u1', _series('s1'), createdAt: _added);
      await volumesOf('u1')
          .doc('dbl')
          .set({'seriesId': 's1', 'number': 3.0, 'title': 'T3'});

      await repository.deleteSeries('u1', 's1');

      expect((await volumesOf('u1').doc('dbl').get()).exists, isFalse);
    });

    test('deleting an empty series just removes it', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);

      await repository.deleteSeries('u1', 's1');

      expect((await seriesOf('u1').doc('s1').get()).exists, isFalse);
    });

    test('a refused series deletion is a denied failure', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);
      whenCalling(Invocation.method(#delete, null))
          .on(seriesOf('u1').doc('s1'))
          .thenThrow(
            FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
            ),
          );

      await expectLater(
        repository.deleteSeries('u1', 's1'),
        throwsA(ShelfFailure.denied),
      );
    });

    test('marks complete, sets and clears the next volume', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);

      await repository.setSeriesComplete('u1', 's1', complete: true);
      await repository.setNextVolume(
        'u1',
        's1',
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.announced,
          date: const ReleaseDate(year: 2026, month: 12, day: 3),
          source: ReleaseSource.googleBooks,
          checkedAt: _added,
          coverUrl: 'https://img/109.jpg',
        ),
      );
      var data = (await seriesOf('u1').doc('s1').get()).data()!;
      expect(data['complete'], isTrue);
      // La date en chaîne, jamais en Timestamp : pas de décalage de fuseau.
      expect(data['next'], {
        'number': 109,
        'status': 'announced',
        'date': '2026-12-03',
        'source': 'googleBooks',
        'checkedAt': Timestamp.fromDate(_added),
        'coverUrl': 'https://img/109.jpg',
      });

      await repository.setNextVolume('u1', 's1', null);
      await repository.setSeriesComplete('u1', 's1', complete: false);
      data = (await seriesOf('u1').doc('s1').get()).data()!;
      expect(data.containsKey('next'), isFalse);
      expect(data['complete'], isFalse);
    });

    test('the end of the work is written and read back', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);

      await repository.setSeriesArtwork(
        'u1',
        's1',
        SeriesArtwork(
          url: 'https://a/tg.jpg',
          forName: 'S',
          checkedAt: _added,
          lastVolume: 14,
          endChecked: true,
        ),
      );
      final data = (await seriesOf('u1').doc('s1').get()).data()!;
      expect(data['artwork'], {
        'url': 'https://a/tg.jpg',
        'forName': 'S',
        'checkedAt': Timestamp.fromDate(_added),
        'lastVolume': 14,
        'endChecked': true,
      });
      final artwork = (await repository.watchSeries('u1').first).single.artwork;
      expect(artwork?.lastVolume, 14);
      expect(artwork?.endChecked, isTrue);
    });

    test('an artwork from before, or a last volume that cannot be read, '
        'means the end is not known', () async {
      await seriesOf('u1').doc('s1').set({
        'name': 'S',
        'artwork': {
          'url': 'https://a',
          'forName': 'S',
          'checkedAt': Timestamp.fromDate(_added),
          'lastVolume': -2,
        },
      });

      final artwork = (await repository.watchSeries('u1').first).single.artwork;

      expect(artwork?.url, 'https://a');
      expect(artwork?.lastVolume, isNull);
      expect(artwork?.endChecked, isFalse);
    });

    test('sets the artwork and reads it back', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);

      await repository.setSeriesArtwork(
        'u1',
        's1',
        SeriesArtwork(url: 'https://a/op.jpg', forName: 'S', checkedAt: _added),
      );
      var data = (await seriesOf('u1').doc('s1').get()).data()!;
      expect(data['artwork'], {
        'url': 'https://a/op.jpg',
        'forName': 'S',
        'checkedAt': Timestamp.fromDate(_added),
      });

      // Rien trouvé (après un renommage) : la recherche est gardée, l'ancienne
      // adresse effacée.
      await repository.setSeriesArtwork(
        'u1',
        's1',
        SeriesArtwork(forName: 'S', checkedAt: _added),
      );
      data = (await seriesOf('u1').doc('s1').get()).data()!;
      expect(data['artwork'], {
        'url': null,
        'forName': 'S',
        'checkedAt': Timestamp.fromDate(_added),
      });
      final series = await repository.watchSeries('u1').first;
      expect(
        series.single.artwork,
        SeriesArtwork(forName: 'S', checkedAt: _added),
      );
    });

    test('sets the edition and reads it back', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);

      await repository.setSeriesEdition(
        'u1',
        's1',
        SeriesEdition(name: 'grimoire', isbn: '9791043301438', since: _added),
      );
      var data = (await seriesOf('u1').doc('s1').get()).data()!;
      expect(data['edition'], {
        'name': 'grimoire',
        'isbn': '9791043301438',
        'since': Timestamp.fromDate(_added),
      });

      // L'édition courante : pas de nom.
      await repository.setSeriesEdition(
        'u1',
        's1',
        SeriesEdition(isbn: '9791043301445', since: _added),
      );
      data = (await seriesOf('u1').doc('s1').get()).data()!;
      expect(data['edition'], {
        'isbn': '9791043301445',
        'since': Timestamp.fromDate(_added),
      });
      expect(
        (await repository.watchSeries('u1').first).single.edition,
        SeriesEdition(isbn: '9791043301445', since: _added),
      );
    });

    test('an unknown edition is written, then cleared by a read one', () async {
      await repository.createSeries('u1', _series('s1'), createdAt: _added);

      await repository.setSeriesEdition(
        'u1',
        's1',
        SeriesEdition(isbn: '9791043301438', since: _added, unknown: true),
      );
      expect((await seriesOf('u1').doc('s1').get()).data()!['edition'], {
        'isbn': '9791043301438',
        'since': Timestamp.fromDate(_added),
        'unknown': true,
      });
      expect(
        (await repository.watchSeries('u1').first).single.edition?.unknown,
        isTrue,
      );

      await repository.setSeriesEdition(
        'u1',
        's1',
        SeriesEdition(name: 'grimoire', isbn: '9791043301438', since: _added),
      );
      expect((await seriesOf('u1').doc('s1').get()).data()!['edition'], {
        'name': 'grimoire',
        'isbn': '9791043301438',
        'since': Timestamp.fromDate(_added),
      });
    });

    test(
      'no edition, or one that cannot be read, means not read yet',
      () async {
        await seriesOf('u1').doc('s1').set({
          'name': 'One Piece',
          'edition': {'name': 'grimoire', 'since': 'hier'},
        });
        await seriesOf('u1').doc('s2').set({'name': 'Naruto'});

        final series = await repository.watchSeries('u1').first;

        expect(series.map((s) => s.edition), [isNull, isNull]);
      },
    );

    test('a created series keeps its edition', () async {
      final edition = SeriesEdition(name: 'grimoire', isbn: 'i', since: _added);
      final series = Series(
        id: 's1',
        name: 'S',
        keys: const ['s'],
        complete: false,
        edition: edition,
      );

      await repository.createSeries('u1', series, createdAt: _added);

      expect(
        (await repository.watchSeries('u1').first).single.edition,
        edition,
      );
    });

    test('an artwork map that cannot be read means no lookup yet', () async {
      await seriesOf('u1').doc('s1').set({
        'name': 'One Piece',
        'artwork': {'url': 'https://a', 'checkedAt': 'hier'},
      });
      await seriesOf('u1')
          .doc('s2')
          .set({'name': 'Naruto', 'artwork': 'https://a'});

      final series = await repository.watchSeries('u1').first;

      expect(series.map((s) => s.artwork), [isNull, isNull]);
    });

    test('a created series keeps its artwork', () async {
      final artwork = SeriesArtwork(
        url: 'https://a',
        forName: 'S',
        checkedAt: _added,
      );
      final series = Series(
        id: 's1',
        name: 'S',
        keys: const ['s'],
        complete: false,
        artwork: artwork,
      );

      await repository.createSeries('u1', series, createdAt: _added);

      expect(
        (await repository.watchSeries('u1').first).single.artwork,
        artwork,
      );
    });

    test('setting the artwork of a missing series is a failure', () async {
      await expectLater(
        repository.setSeriesArtwork(
          'u1',
          'missing',
          SeriesArtwork(forName: 'S', checkedAt: _added),
        ),
        throwsA(isA<ShelfFailure>()),
      );
    });
  });

  group('catalogues checked', () {
    test('a saved check date is read back', () async {
      await repository.saveScannedVolume(
        'u1',
        Volume(
          id: 'v1',
          isbn: '9782723492607',
          title: 'One Piece',
          authors: const [],
          imageUrl: 'https://a/1.jpg',
          lookup: LookupState.found,
          addedAt: _added,
          coverCheckedAt: _added,
        ),
      );

      final data = (await volumesOf('u1').doc('v1').get()).data()!;
      expect(data['coverCheckedAt'], Timestamp.fromDate(_added));
      final volume = (await repository.watchVolumes('u1').first).single;
      expect(volume.coverCheckedAt, _added);
    });

    test('an old-shape volume reads as never checked', () async {
      await volumesOf('u1').doc('v1').set({'title': 'One Piece'});
      await volumesOf('u1').doc('v2').set({'coverCheckedAt': 'hier'});

      final volumes = await repository.watchVolumes('u1').first;

      expect(volumes.map((v) => v.coverCheckedAt), [null, null]);
    });

    test('a volume saved without a check date writes none', () async {
      await repository.saveScannedVolume('u1', _volume('v1'));

      expect(
        (await volumesOf('u1').doc('v1').get()).data(),
        isNot(contains('coverCheckedAt')),
      );
    });
  });

  group('watchFromCache', () {
    test('says the answer does not come from the cache', () async {
      await seriesOf('u1').doc('s1').set({'name': 'One Piece'});

      expect(await repository.watchFromCache('u1').first, isFalse);
    });
  });

  group('reachesServer', () {
    test('is true when the server answers, shelf empty or not', () async {
      expect(await repository.reachesServer('u1'), isTrue);
      await seriesOf('u1').doc('s1').set({'name': 'One Piece'});
      expect(await repository.reachesServer('u1'), isTrue);
    });
  });

  group('account', () {
    test('erases the shelf of one user', () async {
      for (var i = 0; i < 520; i++) {
        await volumesOf('u1').doc('v$i').set({'title': 'T$i'});
      }
      await seriesOf('u1').doc('s1').set({'name': 'One Piece'});
      await volumesOf('u2').doc('v1').set({'title': 'Autre'});

      await repository.deleteAllUserData('u1');

      expect((await volumesOf('u1').get()).docs, isEmpty);
      expect((await seriesOf('u1').get()).docs, isEmpty);
      expect((await volumesOf('u2').get()).docs, hasLength(1));
    });

    test('marks a guest shelf and returns what it read', () async {
      await repository.createSeries('guest', _series('s1'), createdAt: _added);
      await repository.saveScannedVolume(
        'guest',
        _volume('v1', seriesId: 's1', number: 1),
      );

      final marked = await repository.markForTransfer('guest', 'b@x.fr');

      expect(
        marked,
        MarkedShelf(
          guestUid: 'guest',
          series: [_series('s1')],
          volumes: [_volume('v1', seriesId: 's1', number: 1)],
        ),
      );
      for (final doc in [
        seriesOf('guest').doc('s1'),
        volumesOf('guest').doc('v1'),
      ]) {
        expect((await doc.get()).data()!['transferTo'], 'b@x.fr');
      }
    });

    test('takes a guest shelf over by its plan', () async {
      await repository.createSeries('target', _series('t1'), createdAt: _added);
      await repository.createSeries('guest', _series('s1'), createdAt: _added);
      await repository.createSeries(
        'guest',
        _series('s2', name: 'Naruto', keys: ['naruto']),
        createdAt: _added,
      );
      await repository.saveScannedVolume('guest', _volume('v1'));
      // La série copiée garde son image.
      final naruto = Series(
        id: 's2',
        name: 'Naruto',
        keys: const ['naruto'],
        complete: false,
        artwork: SeriesArtwork(
          url: 'https://a',
          forName: 'Naruto',
          checkedAt: _added,
        ),
      );
      final plan = ShelfTakeOverPlan(
        guestUid: 'guest',
        seriesToCopy: [naruto],
        keysToAdd: const {
          't1': ['one piece fr'],
        },
        volumesToCopy: [_volume('v1', seriesId: 't1', number: 1)],
        guestSeriesIds: const ['s1', 's2'],
        guestVolumeIds: const ['v1'],
      );

      await repository.takeOver('target', plan);

      final target = await repository.fetchShelf('target');
      expect(
        target.series,
        unorderedEquals([
          naruto,
          _series('t1', keys: ['one piece', 'one piece fr']),
        ]),
      );
      expect(target.volumes, [_volume('v1', seriesId: 't1', number: 1)]);
      final guest = await repository.fetchShelf('guest');
      expect(guest.series, isEmpty);
      expect(guest.volumes, isEmpty);
    });

    test('an unreachable server is an offline failure', () async {
      whenCalling(Invocation.method(#set, null))
          .on(seriesOf('u1').doc('s1'))
          .thenThrow(
            FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
          );

      await expectLater(
        repository.createSeries('u1', _series('s1'), createdAt: _added),
        throwsA(ShelfFailure.offline),
      );
    });
  });
}
