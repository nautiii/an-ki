import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/cover_status.dart';
import 'package:an_ki/features/books/domain/shelf.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/domain/volume_guess.dart';
import 'package:an_ki/features/books/domain/volume_identification.dart';
import 'package:an_ki/features/books/providers/burst_scan.dart';
import 'package:an_ki/features/books/providers/shelf_editor.dart';
import 'package:an_ki/features/books/providers/shelf_providers.dart';
import 'package:an_ki/features/books/providers/volume_lookup.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

/// ISBN-13 valides (clé de contrôle juste).
const _isbn = '9782344059562';
const _other = '9782723488525';
final _now = DateTime(2026, 11, 11, 10);

IdentifiedVolume _onePiece(String isbn) => IdentifiedVolume(
  isbn: isbn,
  metadata: const BookMetadata(title: 'One Piece', authors: ['Eiichirō Oda']),
  guess: const VolumeGuess(
    seriesName: 'One Piece',
    number: 108,
    confidence: GuessConfidence.high,
  ),
);

/// Trouvé, mais la série n'est devinée qu'en confiance basse.
IdentifiedVolume _lowGuess(String isbn) => IdentifiedVolume(
  isbn: isbn,
  metadata: const BookMetadata(title: 'Coffret Naruto', authors: []),
  guess: const VolumeGuess(
    seriesName: 'Naruto',
    number: 1,
    confidence: GuessConfidence.low,
  ),
);

const _series = Series(
  id: 's1',
  name: 'One Piece',
  keys: ['one piece'],
  complete: false,
);

Volume _owned(String isbn, {String? seriesId = 's1', int? number = 107}) =>
    Volume(
      id: isbn,
      seriesId: seriesId,
      number: number,
      isbn: isbn,
      title: 'One Piece',
      authors: const [],
      lookup: LookupState.found,
      addedAt: _now,
    );

void main() {
  late RecordingBookshelfRepository shelf;
  late VolumeLookup lookup;

  setUp(() {
    shelf = RecordingBookshelfRepository();
    lookup = RecordingVolumeLookup(found: _onePiece);
  });

  Future<ProviderContainer> makeContainer({String? uid = 'u1'}) async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(shelf),
        volumeLookupProvider.overrideWithValue(lookup),
        currentUidProvider.overrideWithValue(uid),
        clockProvider.overrideWithValue(() => _now),
      ],
    );
    // La page tient la rafale en vie, et la rafale l'étagère.
    container.listen(burstScanProvider, (_, _) {});
    container.listen(burstRowsProvider, (_, _) {});
    await settle(container);
    return container;
  }

  BurstScan burstOf(ProviderContainer container) =>
      container.read(burstScanProvider.notifier);

  test('a new ISBN is written and stacks, newest first', () async {
    final container = await makeContainer();

    expect(burstOf(container).scan(_isbn).outcome, ScanOutcome.added);
    expect(burstOf(container).scan(_other).outcome, ScanOutcome.added);
    await settle(container);

    expect(container.read(burstScanProvider), [_other, _isbn]);
    expect(shelf.volumes.map((v) => v.id), containsAll([_isbn, _other]));
    final rows = container.read(burstRowsProvider);
    expect(rows.map((r) => r.isbn), [_other, _isbn]);
    expect(rows.first.status, BurstRowStatus.classified);
    expect((rows.first.seriesName, rows.first.number), ('One Piece', 108));
  });

  test('the camera re-reading a code in the same burst is ignored', () async {
    final container = await makeContainer();

    burstOf(container).scan(_isbn);
    final again = burstOf(container).scan(_isbn);
    await settle(container);

    expect(again.outcome, ScanOutcome.repeated);
    expect(container.read(burstScanProvider), [_isbn]);
    expect((lookup as RecordingVolumeLookup).lookedUp, [_isbn]);
  });

  test('an ISBN already on the shelf says so, writes nothing', () async {
    shelf = RecordingBookshelfRepository(
      series: [_series],
      volumes: [_owned(_isbn)],
    );
    final container = await makeContainer();

    final result = burstOf(container).scan(_isbn);

    expect(result.outcome, ScanOutcome.alreadyOwned);
    expect((result.row?.seriesName, result.row?.number), ('One Piece', 107));
    expect(container.read(burstScanProvider), isEmpty);
    expect(shelf.savedVolumes, isEmpty);
  });

  test('an ISBN carried by a volume found by its number is owned', () async {
    shelf = RecordingBookshelfRepository(
      series: [_series],
      volumes: [
        Volume(
          id: 'found-by-number',
          seriesId: 's1',
          number: 3,
          isbn: _isbn,
          title: 'One Piece - Tome 3',
          authors: const [],
          lookup: LookupState.found,
          addedAt: _now,
        ),
      ],
    );
    final container = await makeContainer();

    final result = burstOf(container).scan(_isbn);

    expect(result.outcome, ScanOutcome.alreadyOwned);
    expect((result.row?.seriesName, result.row?.number), ('One Piece', 3));
    expect(shelf.savedVolumes, isEmpty);
  });

  test('a shelved row carries the numbers its series lacks before', () async {
    shelf = RecordingBookshelfRepository(
      series: [_series],
      volumes: [_owned(_other, number: 105)],
    );
    final container = await makeContainer();

    burstOf(container).scan(_isbn);
    await settle(container);

    final row = container.read(burstRowsProvider).single;
    expect(row.number, 108);
    expect(row.missingPrevious, [
      for (var n = 1; n < 108; n++)
        if (n != 105) n,
    ]);
  });

  test('a typed ISBN already in the burst says "already owned"', () async {
    final container = await makeContainer();

    burstOf(container).scan(_isbn);
    final typed = burstOf(container).scan(_isbn, typed: true);

    expect(typed.outcome, ScanOutcome.alreadyOwned);
    expect(container.read(burstScanProvider), [_isbn]);
  });

  test('a code with a wrong check digit is invalid', () async {
    final container = await makeContainer();

    expect(
      burstOf(container).scan('9782344059563').outcome,
      ScanOutcome.invalid,
    );
    expect(container.read(burstScanProvider), isEmpty);
  });

  test('offline, the row waits with "infos à compléter"', () async {
    lookup = RecordingVolumeLookup(failure: BookFailure.network);
    final container = await makeContainer();

    burstOf(container).scan(_isbn);
    await settle(container);

    expect(
      container.read(burstRowsProvider).single.status,
      BurstRowStatus.pending,
    );
    expect(shelf.volumes.single.lookup, LookupState.pending);
  });

  test('an ISBN no catalogue knows is "not found"', () async {
    lookup = RecordingVolumeLookup();
    final container = await makeContainer();

    burstOf(container).scan(_isbn);
    await settle(container);

    expect(
      container.read(burstRowsProvider).single.status,
      BurstRowStatus.notFound,
    );
  });

  test('a low-confidence guess stays unclassified, with its title', () async {
    lookup = RecordingVolumeLookup(found: _lowGuess);
    final container = await makeContainer();

    burstOf(container).scan(_isbn);
    await settle(container);

    final row = container.read(burstRowsProvider).single;
    expect(
      (row.status, row.title),
      (BurstRowStatus.unclassified, 'Coffret Naruto'),
    );
    expect(shelf.createdSeries, isEmpty);
  });

  test(
    'a volume removed for good leaves the burst, can be rescanned',
    () async {
      final container = await makeContainer();
      burstOf(container).scan(_isbn);
      await settle(container);

      await container.read(shelfEditorProvider.notifier).removeVolume(_isbn);
      await settle(container);

      expect(container.read(burstScanProvider), isEmpty);
      expect(burstOf(container).scan(_isbn).outcome, ScanOutcome.added);
    },
  );

  test(
    'while « Annuler » runs, a rescan is ignored; undone, the row is back',
    () async {
      final container = await makeContainer();
      burstOf(container).scan(_isbn);
      await settle(container);

      // Retiré depuis sa feuille : masqué le temps d'« Annuler ».
      final removals = container.read(pendingVolumeRemovalsProvider.notifier)
        ..hide(_isbn);
      await settle(container);
      expect(container.read(burstRowsProvider), isEmpty);
      // La caméra le relit : ni ajouté, ni vibré, ni retenu.
      expect(burstOf(container).scan(_isbn).outcome, ScanOutcome.repeated);

      removals.restore(_isbn);
      await settle(container);

      expect(container.read(burstRowsProvider).single.isbn, _isbn);
      expect(shelf.volumes.single.id, _isbn);
    },
  );

  test('a code read before the shelf is loaded is ignored, not kept', () async {
    final gate = Completer<void>();
    shelf = _SlowShelf(gate.future);
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(shelf),
        volumeLookupProvider.overrideWithValue(lookup),
        currentUidProvider.overrideWithValue('u1'),
        clockProvider.overrideWithValue(() => _now),
      ],
    );
    container.listen(burstScanProvider, (_, _) {});

    expect(burstOf(container).scan(_isbn).outcome, ScanOutcome.repeated);

    gate.complete();
    await settle(container);
    expect(burstOf(container).scan(_isbn).outcome, ScanOutcome.added);
  });

  test('a new session starts an empty burst', () async {
    final container = await makeContainer();
    burstOf(container).scan(_isbn);

    container.updateOverrides([
      bookshelfRepositoryProvider.overrideWithValue(shelf),
      volumeLookupProvider.overrideWithValue(lookup),
      currentUidProvider.overrideWithValue('u2'),
      clockProvider.overrideWithValue(() => _now),
    ]);
    await settle(container);

    expect(container.read(burstScanProvider), isEmpty);
  });

  test('while the lookup runs the row is searching, then settles', () async {
    final answer = Completer<IdentifiedVolume?>();
    lookup = _GatedLookup(answer.future);
    final container = await makeContainer();

    burstOf(container).scan(_isbn);
    await settle(container);
    expect(
      container.read(burstRowsProvider).single.status,
      BurstRowStatus.searching,
    );

    answer.complete(_onePiece(_isbn));
    await settle(container);
    expect(
      container.read(burstRowsProvider).single.status,
      BurstRowStatus.classified,
    );
  });

  test('a failed lookup leaves the row pending, not searching', () async {
    final answer = Completer<IdentifiedVolume?>();
    lookup = _GatedLookup(answer.future);
    final container = await makeContainer();

    burstOf(container).scan(_isbn);
    await settle(container);
    answer.completeError(BookFailure.network);
    await settle(container);

    expect(
      container.read(burstRowsProvider).single.status,
      BurstRowStatus.pending,
    );
  });

  group('burstRowOf', () {
    test('pending while the shelf has not loaded', () {
      expect(burstRowOf(_isbn, null).status, BurstRowStatus.pending);
    });

    test('searching replaces pending only for the ISBNs in the set', () {
      expect(
        burstRowOf(_isbn, null, searching: {_isbn}).status,
        BurstRowStatus.searching,
      );
      expect(
        burstRowOf(_isbn, null, searching: {_other}).status,
        BurstRowStatus.pending,
      );
      final pendingVolume = Volume(
        id: _isbn,
        isbn: _isbn,
        title: '',
        authors: const [],
        lookup: LookupState.pending,
        addedAt: _now,
      );
      expect(
        burstRowOf(
          _isbn,
          shelfOf(const [], [pendingVolume]),
          searching: {_isbn},
        ).status,
        BurstRowStatus.searching,
      );
    });

    test('a found volume is never searching', () {
      final row = burstRowOf(
        _isbn,
        shelfOf([_series], [_owned(_isbn)]),
        searching: {_isbn},
      );
      expect(row.status, BurstRowStatus.classified);
    });

    test('a shelved volume carries its series and its own cover', () {
      Volume covered(String isbn, int number) => Volume(
        id: isbn,
        seriesId: 's1',
        number: number,
        isbn: isbn,
        title: 'One Piece',
        authors: const [],
        imageUrl: 'https://c/$number.jpg',
        lookup: LookupState.found,
        addedAt: _now,
      );
      final shelf = shelfOf(
        [_series],
        [covered(_isbn, 107), covered('9782344059579', 108)],
      );

      final row = burstRowOf(_isbn, shelf);

      expect(
        (row.status, row.seriesId, row.seriesName),
        (BurstRowStatus.classified, 's1', 'One Piece'),
      );
      // Pas l'image de la série (le tome 108) : celle du tome scanné.
      expect(shelf.entries.single.coverUrl, 'https://c/108.jpg');
      expect(row.coverUrl, 'https://c/107.jpg');
    });
  });

  group('a shelved volume without cover', () {
    Volume bare({DateTime? checkedAt}) => Volume(
      id: _isbn,
      seriesId: 's1',
      number: 107,
      isbn: _isbn,
      title: 'One Piece',
      authors: const [],
      lookup: LookupState.found,
      addedAt: _now,
      coverCheckedAt: checkedAt,
    );

    test('never checked to the end: searching', () {
      final row = burstRowOf(_isbn, shelfOf([_series], [bare()]));

      expect(row.coverStatus, CoverStatus.searching);
    });

    test('checked: missing', () {
      final row = burstRowOf(
        _isbn,
        shelfOf([_series], [bare(checkedAt: _now)]),
      );

      expect(row.coverStatus, CoverStatus.missing);
    });
  });

  group('burstGroupsOf', () {
    BurstRow shelved(String isbn, String seriesId, int number) => BurstRow(
      isbn: isbn,
      status: BurstRowStatus.classified,
      seriesId: seriesId,
      seriesName: seriesId,
      number: number,
    );

    test('groups the volumes of a series where its newest one was', () {
      final op109 = shelved('a', 'op', 109);
      const loose = BurstRow(isbn: 'b', status: BurstRowStatus.pending);
      final naruto = shelved('c', 'naruto', 3);
      final op108 = shelved('d', 'op', 108);

      final groups = burstGroupsOf([op109, loose, naruto, op108]);

      expect(groups, [
        BurstGroup(rows: [op109, op108]),
        const BurstGroup(rows: [loose]),
        BurstGroup(rows: [naruto]),
      ]);
      expect(groups.first.isSeries, isTrue);
      expect(groups.first.numbers, [108, 109]);
      expect(groups[1].isSeries, isFalse);
    });

    test('nothing to group in an empty burst', () {
      expect(burstGroupsOf(const []), isEmpty);
    });
  });

  test('a series deleted meanwhile leaves the burst until restored', () async {
    shelf = RecordingBookshelfRepository(series: [_series]);
    final container = await makeContainer();
    container.listen(burstRowsProvider, (_, _) {});
    await settle(container);
    burstOf(container).scan(_isbn);
    await settle(container);
    expect(container.read(burstRowsProvider).single.seriesId, 's1');

    final pending = container.read(pendingSeriesRemovalsProvider.notifier)
      ..hide('s1');
    await settle(container);
    // Ni « infos à compléter » : il part avec sa série.
    expect(container.read(burstRowsProvider), isEmpty);

    pending.restore('s1');
    await settle(container);
    expect(container.read(burstRowsProvider).single.seriesId, 's1');
  });

  test('a volume of a series waiting for « Annuler » is ignored', () async {
    shelf = RecordingBookshelfRepository(
      series: [_series],
      volumes: [_owned(_isbn)],
    );
    final container = await makeContainer();
    container.read(pendingSeriesRemovalsProvider.notifier).hide('s1');
    await settle(container);

    expect(burstOf(container).scan(_isbn).outcome, ScanOutcome.repeated);
    expect(container.read(burstScanProvider), isEmpty);
    expect(shelf.savedVolumes, isEmpty);
  });

  test(
    'typed while its removal can be undone, it is "already owned"',
    () async {
      shelf = RecordingBookshelfRepository(
        series: [_series],
        volumes: [_owned(_isbn)],
      );
      final container = await makeContainer();
      container.read(pendingVolumeRemovalsProvider.notifier).hide(_isbn);
      await settle(container);

      final typed = burstOf(container).scan(_isbn, typed: true);

      expect(typed.outcome, ScanOutcome.alreadyOwned);
      expect(shelf.savedVolumes, isEmpty);
    },
  );
}

/// Laisse passer les écritures et les flux de l'étagère.
Future<void> settle(ProviderContainer container) async {
  for (var i = 0; i < 5; i++) {
    await pumpEventQueue();
  }
}

/// Recherche qui répond quand le test le décide.
class _GatedLookup extends Fake implements VolumeLookup {
  _GatedLookup(this._answer);

  final Future<IdentifiedVolume?> _answer;

  @override
  Future<IdentifiedVolume?> lookUp(String isbn, {bool urgent = false}) =>
      _answer;
}

/// Une étagère dont les flux ne répondent qu'une fois [ready] passé.
class _SlowShelf extends RecordingBookshelfRepository {
  _SlowShelf(this.ready);

  final Future<void> ready;

  @override
  Stream<List<Series>> watchSeries(String uid) async* {
    await ready;
    yield* super.watchSeries(uid);
  }

  @override
  Stream<List<Volume>> watchVolumes(String uid) async* {
    await ready;
    yield* super.watchVolumes(uid);
  }
}
