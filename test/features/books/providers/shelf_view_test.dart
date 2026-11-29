import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/domain/release_date.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/shelf_failure.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/providers/shelf_providers.dart';
import 'package:an_ki/features/books/providers/shelf_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

const _onePiece = Series(
  id: 's1',
  name: 'One Piece',
  keys: ['one piece'],
  complete: false,
);
const _asterix = Series(
  id: 's2',
  name: 'Astérix',
  keys: ['asterix'],
  complete: false,
);

Volume _volume(String id, {String? seriesId, int? number}) => Volume(
  id: id,
  seriesId: seriesId,
  number: number,
  title: 'Titre $id',
  authors: const [],
  lookup: LookupState.found,
  addedAt: DateTime(2026, 11, 9),
);

/// Flux contrôlés par le test.
class _ControlledShelf extends FakeBookshelfRepository {
  final series = StreamController<List<Series>>();
  final volumes = StreamController<List<Volume>>();

  void close() {
    unawaited(series.close());
    unawaited(volumes.close());
  }

  @override
  Stream<List<Series>> watchSeries(String uid) => series.stream;

  @override
  Stream<List<Volume>> watchVolumes(String uid) => volumes.stream;
}

/// Session que le test change en cours de route.
class _Uid extends Notifier<String?> {
  @override
  String? build() => 'u1';

  void change(String? uid) => state = uid;
}

final _uidProvider = NotifierProvider<_Uid, String?>(_Uid.new);

void main() {
  late RecordingBookshelfRepository repository;

  setUp(() {
    repository = RecordingBookshelfRepository(
      series: const [_onePiece, _asterix],
      volumes: [
        _volume('a', seriesId: 's1', number: 1),
        _volume('b', seriesId: 's2', number: 1),
        _volume('loose'),
      ],
    );
  });

  ProviderContainer makeContainer({BookshelfRepository? shelf}) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(shelf ?? repository),
        currentUidProvider.overrideWith((ref) => ref.watch(_uidProvider)),
        todayProvider.overrideWithValue(DateTime(2026, 11, 24)),
      ],
    );
    return container;
  }

  Future<void> load(ProviderContainer container) async {
    await container.read(bookSeriesProvider.future);
    await container.read(bookVolumesProvider.future);
  }

  group('shelfSearchProvider', () {
    test('starts empty and keeps what is typed', () {
      final container = makeContainer();
      container.listen(shelfSearchProvider, (_, _) {});

      expect(container.read(shelfSearchProvider), '');
      container.read(shelfSearchProvider.notifier).update('pie');
      expect(container.read(shelfSearchProvider), 'pie');
    });

    test('resets when the session changes', () {
      final container = makeContainer();
      container.listen(shelfSearchProvider, (_, _) {});
      container.read(shelfSearchProvider.notifier).update('pie');

      container.read(_uidProvider.notifier).change('u2');

      expect(container.read(shelfSearchProvider), '');
    });
  });

  group('shelfSeriesListProvider', () {
    test('lists the series A to Z', () async {
      final container = makeContainer();
      container.listen(shelfSeriesListProvider, (_, _) {});
      await load(container);

      expect(
        container
            .read(shelfSeriesListProvider)
            .requireValue
            .map((e) => e.series.name),
        ['Astérix', 'One Piece'],
      );
    });

    test('filters by the search text', () async {
      final container = makeContainer();
      container.listen(shelfSeriesListProvider, (_, _) {});
      await load(container);

      container.read(shelfSearchProvider.notifier).update('PIE');

      expect(
        container
            .read(shelfSeriesListProvider)
            .requireValue
            .map((e) => e.series.id),
        ['s1'],
      );
    });
  });

  group('missingPreviousProvider', () {
    test('the numbers its series lacks before it', () async {
      repository = RecordingBookshelfRepository(
        series: const [_onePiece],
        volumes: [
          _volume('v2', seriesId: 's1', number: 2),
          _volume('v5', seriesId: 's1', number: 5),
        ],
      );
      final container = makeContainer();
      container.listen(missingPreviousProvider('v5'), (_, _) {});
      await load(container);

      expect(container.read(missingPreviousProvider('v5')), [1, 3, 4]);
    });

    test('empty for a volume to sort, unknown, or before loading', () async {
      final container = makeContainer();
      container
        ..listen(missingPreviousProvider('loose'), (_, _) {})
        ..listen(missingPreviousProvider('nope'), (_, _) {});
      expect(container.read(missingPreviousProvider('loose')), isEmpty);
      await load(container);

      expect(container.read(missingPreviousProvider('loose')), isEmpty);
      expect(container.read(missingPreviousProvider('nope')), isEmpty);
    });
  });

  group('seriesEntryProvider', () {
    test('finds the entry of a series', () async {
      final container = makeContainer();
      container.listen(seriesEntryProvider('s1'), (_, _) {});
      await load(container);

      final entry = container.read(seriesEntryProvider('s1')).requireValue;
      expect(entry?.series, _onePiece);
      expect(entry?.owned, [1]);
    });

    test('is null for an unknown id', () async {
      final container = makeContainer();
      container.listen(seriesEntryProvider('nope'), (_, _) {});
      await load(container);

      expect(container.read(seriesEntryProvider('nope')).requireValue, isNull);
    });

    test('is null while its removal is pending', () async {
      final container = makeContainer();
      container.listen(seriesEntryProvider('s1'), (_, _) {});
      await load(container);

      container.read(pendingSeriesRemovalsProvider.notifier).hide('s1');

      expect(container.read(seriesEntryProvider('s1')).requireValue, isNull);
    });

    test('passes the loading and error states of the shelf through', () async {
      final controlled = _ControlledShelf();
      addTearDown(controlled.close);
      final container = makeContainer(shelf: controlled);
      container.listen(seriesEntryProvider('s1'), (_, _) {});
      await pumpEventQueue();

      expect(container.read(seriesEntryProvider('s1')).isLoading, isTrue);

      controlled.series.add(const [_onePiece]);
      controlled.volumes.addError(ShelfFailure.offline);
      await pumpEventQueue();

      expect(
        container.read(seriesEntryProvider('s1')).error,
        ShelfFailure.offline,
      );
    });
  });

  group('volumeByIdProvider', () {
    test('finds a classified and an unclassified volume', () async {
      final container = makeContainer();
      container
        ..listen(volumeByIdProvider('a'), (_, _) {})
        ..listen(volumeByIdProvider('loose'), (_, _) {});
      await load(container);

      expect(container.read(volumeByIdProvider('a')).requireValue?.id, 'a');
      expect(
        container.read(volumeByIdProvider('loose')).requireValue?.id,
        'loose',
      );
    });

    test('follows a classification', () async {
      final container = makeContainer();
      container.listen(volumeByIdProvider('loose'), (_, _) {});
      await load(container);

      await repository.classifyVolume('u1', 'loose', seriesId: 's1', number: 2);
      await pumpEventQueue();

      final volume = container.read(volumeByIdProvider('loose')).requireValue;
      expect((volume?.seriesId, volume?.number), ('s1', 2));
    });

    test('is null once the volume is removed', () async {
      final container = makeContainer();
      container.listen(volumeByIdProvider('a'), (_, _) {});
      await load(container);

      await repository.deleteVolumes('u1', ['a']);
      await pumpEventQueue();

      expect(container.read(volumeByIdProvider('a')).requireValue, isNull);
    });
  });

  group('agenda', () {
    NextVolumeInfo next(ReleaseStatus status, {ReleaseDate? date}) =>
        NextVolumeInfo(
          number: 2,
          status: status,
          date: date,
          source: ReleaseSource.bnf,
          checkedAt: DateTime(2026, 11),
        );

    test('« À acheter » lists the released volumes the shelf lacks', () async {
      repository = RecordingBookshelfRepository(
        series: [
          Series(
            id: 's1',
            name: 'One Piece',
            keys: const ['one piece'],
            complete: false,
            next: next(ReleaseStatus.released),
          ),
          _asterix,
        ],
        volumes: [_volume('a', seriesId: 's1', number: 1)],
      );
      final container = makeContainer();
      container.listen(shelfToBuyProvider, (_, _) {});
      await load(container);

      final toBuy = container.read(shelfToBuyProvider).requireValue;
      expect(
        [for (final p in toBuy) (p.entry.series.id, p.number)],
        [('s1', 2)],
      );
    });

    test('« Prochaines sorties » lists the dated announcements', () async {
      repository = RecordingBookshelfRepository(
        series: [
          Series(
            id: 's1',
            name: 'One Piece',
            keys: const ['one piece'],
            complete: false,
            next: next(
              ReleaseStatus.announced,
              date: const ReleaseDate(year: 2026, month: 12, day: 3),
            ),
          ),
          _asterix,
        ],
        volumes: [_volume('a', seriesId: 's1', number: 1)],
      );
      final container = makeContainer();
      container.listen(upcomingReleasesProvider, (_, _) {});
      await load(container);

      final upcoming = container.read(upcomingReleasesProvider).requireValue;
      expect(
        [for (final r in upcoming) (r.entry.series.id, r.number, r.date.iso)],
        [('s1', 2, '2026-12-03')],
      );
    });
  });

  group('inboxHasSuggestionProvider', () {
    test('true when a volume to sort has a suggestion', () async {
      final container = makeContainer();
      container.listen(inboxHasSuggestionProvider, (_, _) {});
      expect(container.read(inboxHasSuggestionProvider), isFalse);
      await load(container);

      // « Titre loose » : une nouvelle série de ce nom.
      expect(container.read(inboxHasSuggestionProvider), isTrue);
    });

    test('false when no volume to sort has a title', () async {
      repository = RecordingBookshelfRepository(
        volumes: [
          Volume(
            id: 'blank',
            title: '',
            authors: const [],
            lookup: LookupState.pending,
            addedAt: DateTime(2026, 11, 9),
          ),
        ],
      );
      final container = makeContainer();
      container.listen(inboxHasSuggestionProvider, (_, _) {});
      await load(container);

      expect(container.read(inboxHasSuggestionProvider), isFalse);
    });
  });

  group('placementSuggestionProvider', () {
    test('suggests a place for a volume to sort', () async {
      repository = RecordingBookshelfRepository(
        series: const [_onePiece],
        volumes: [
          Volume(
            id: 'loose',
            title: 'One Piece - Tome 7',
            authors: const [],
            lookup: LookupState.found,
            addedAt: DateTime(2026, 11, 9),
          ),
        ],
      );
      final container = makeContainer();
      container.listen(placementSuggestionProvider('loose'), (_, _) {});
      await load(container);

      final suggestion = container.read(placementSuggestionProvider('loose'));
      expect((suggestion?.series, suggestion?.number), (_onePiece, 7));
    });

    test('null for a classified, unknown or not yet read volume', () async {
      final container = makeContainer();
      container
        ..listen(placementSuggestionProvider('a'), (_, _) {})
        ..listen(placementSuggestionProvider('nope'), (_, _) {});
      expect(container.read(placementSuggestionProvider('a')), isNull);
      await load(container);

      expect(container.read(placementSuggestionProvider('a')), isNull);
      expect(container.read(placementSuggestionProvider('nope')), isNull);
    });
  });
}
