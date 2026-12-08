import 'package:an_ki/features/books/domain/next_volume_status.dart';
import 'package:an_ki/features/books/domain/release_date.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/shelf.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime(2026, 11, 8);

NextVolumeInfo info({
  int number = 109,
  ReleaseStatus status = ReleaseStatus.unknown,
  ReleaseDate? date,
  ReleaseSource source = ReleaseSource.user,
}) => NextVolumeInfo(
  number: number,
  status: status,
  date: date,
  source: source,
  checkedAt: DateTime(2026, 11),
);

/// Étagère d'une série qui possède les tomes 1 à [ownedUpTo].
ShelfEntry entry({
  NextVolumeInfo? next,
  bool complete = false,
  int ownedUpTo = 108,
  int? lastVolume,
  SeriesEdition? edition,
}) {
  final series = Series(
    id: 'op',
    name: 'One Piece',
    keys: const ['one piece'],
    complete: complete,
    next: next,
    artwork: lastVolume == null
        ? null
        : SeriesArtwork(
            url: 'https://a',
            forName: 'One Piece',
            checkedAt: DateTime(2026, 11),
            lastVolume: lastVolume,
            endChecked: true,
          ),
    edition: edition,
  );
  final volumes = [
    for (var n = 1; n <= ownedUpTo; n++)
      Volume(
        id: '$n',
        seriesId: 'op',
        number: n,
        title: 'T$n',
        authors: const [],
        lookup: LookupState.found,
        addedAt: DateTime(2026),
      ),
  ];
  return shelfOf([series], volumes).entries.single;
}

void main() {
  group('endedByCatalog', () {
    test('AniList says finished in N volumes and N is the highest owned', () {
      final ended = entry(ownedUpTo: 14, lastVolume: 14);

      expect(endedByCatalog(ended), isTrue);
      expect(nextVolumeStatus(ended, today), NextVolumeStatus.complete);
      // Le tome à vérifier chaque mois reste le suivant.
      expect(upcomingVolumeNumber(ended), 15);
    });

    test('owning fewer, or more, than N changes nothing', () {
      expect(endedByCatalog(entry(ownedUpTo: 13, lastVolume: 14)), isFalse);
      expect(endedByCatalog(entry(ownedUpTo: 15, lastVolume: 14)), isFalse);
      expect(endedByCatalog(entry(ownedUpTo: 14)), isFalse);
    });

    test('a catalogue that found volume N + 1 reopens the series', () {
      NextVolumeInfo found(ReleaseStatus status, {ReleaseDate? date}) => info(
        number: 15,
        status: status,
        date: date,
        source: ReleaseSource.bnf,
      );

      expect(
        endedByCatalog(
          entry(
            ownedUpTo: 14,
            lastVolume: 14,
            next: found(ReleaseStatus.unknown),
          ),
        ),
        isTrue,
      );
      final reopened = entry(
        ownedUpTo: 14,
        lastVolume: 14,
        next: found(ReleaseStatus.released),
      );
      expect(endedByCatalog(reopened), isFalse);
      expect(nextVolumeStatus(reopened, today), NextVolumeStatus.released);
      expect(
        endedByCatalog(
          entry(
            ownedUpTo: 14,
            lastVolume: 14,
            next: found(
              ReleaseStatus.announced,
              date: const ReleaseDate(year: 2027, month: 2),
            ),
          ),
        ),
        isFalse,
      );
    });

    test('a date entered for volume N + 1 reopens it', () {
      final entered = entry(
        ownedUpTo: 14,
        lastVolume: 14,
        next: info(
          number: 15,
          status: ReleaseStatus.announced,
          date: const ReleaseDate(year: 2027, month: 3, day: 4),
        ),
      );

      expect(endedByCatalog(entered), isFalse);
      expect(nextVolumeStatus(entered, today), NextVolumeStatus.announced);
    });

    test('a Google date for volume N + 1 does not reopen it', () {
      final google = entry(
        ownedUpTo: 14,
        lastVolume: 14,
        next: info(
          number: 15,
          status: ReleaseStatus.announced,
          date: const ReleaseDate(year: 2026, month: 5),
          source: ReleaseSource.googleBooks,
        ),
      );

      expect(endedByCatalog(google), isTrue);
      expect(nextVolumeStatus(google, today), NextVolumeStatus.complete);
    });

    test('a BnF announcement without a date reopens it, date unknown', () {
      final announced = entry(
        ownedUpTo: 14,
        lastVolume: 14,
        next: info(
          number: 15,
          status: ReleaseStatus.announced,
          source: ReleaseSource.bnf,
        ),
      );

      expect(endedByCatalog(announced), isFalse);
      expect(nextVolumeStatus(announced, today), NextVolumeStatus.unknown);
    });

    test('holes do not keep it open: the first one is still to buy', () {
      final series = Series(
        id: 'tg',
        name: 'Tokyo Ghoul',
        keys: const ['tokyo ghoul'],
        complete: false,
        artwork: SeriesArtwork(
          url: 'https://a',
          forName: 'Tokyo Ghoul',
          checkedAt: DateTime(2026, 11),
          lastVolume: 14,
          endChecked: true,
        ),
      );
      final holed = shelfOf(
        [series],
        [
          for (final n in [1, 2, 3, 14])
            Volume(
              id: '$n',
              seriesId: 'tg',
              number: n,
              title: 'T$n',
              authors: const [],
              lookup: LookupState.found,
              addedAt: DateTime(2026),
            ),
        ],
      ).entries.single;

      expect(nextVolumeStatus(holed, today), NextVolumeStatus.complete);
      expect(holed.nextToBuy, 4);
    });

    test('a named edition may count its volumes otherwise', () {
      expect(
        endedByCatalog(
          entry(
            ownedUpTo: 14,
            lastVolume: 14,
            edition: SeriesEdition(
              name: 'perfect',
              isbn: 'i',
              since: DateTime(2026),
            ),
          ),
        ),
        isFalse,
      );
    });
  });

  group('nextVolumeStatus', () {
    test('a closed series is complete, whatever it knows', () {
      expect(
        nextVolumeStatus(
          entry(complete: true, next: info(status: ReleaseStatus.released)),
          today,
        ),
        NextVolumeStatus.complete,
      );
    });

    test('unknown without any information', () {
      expect(nextVolumeStatus(entry(), today), NextVolumeStatus.unknown);
    });

    test('released when the source says the volume is out', () {
      final status = nextVolumeStatus(
        entry(next: info(status: ReleaseStatus.released)),
        today,
      );

      expect(status, NextVolumeStatus.released);
    });

    test('released when the source says so without a date', () {
      expect(
        nextVolumeStatus(
          entry(
            next: info(
              status: ReleaseStatus.released,
              source: ReleaseSource.bnf,
            ),
          ),
          today,
        ),
        NextVolumeStatus.released,
      );
    });

    group('with a date', () {
      NextVolumeStatus statusOn(String iso, {ReleaseStatus? status}) =>
          nextVolumeStatus(
            entry(
              next: info(
                status: status ?? ReleaseStatus.announced,
                date: ReleaseDate.tryParse(iso),
              ),
            ),
            today,
          );

      test('announced for a day after today', () {
        expect(statusOn('2026-12-03'), NextVolumeStatus.announced);
        expect(statusOn('2026-11-09'), NextVolumeStatus.announced);
      });

      test('announced today', () {
        expect(statusOn('2026-11-08'), NextVolumeStatus.announced);
      });

      test('released once the day has passed', () {
        expect(statusOn('2026-11-07'), NextVolumeStatus.released);
        expect(statusOn('2025-12-31'), NextVolumeStatus.released);
      });

      test('a month is announced until it ends', () {
        expect(statusOn('2026-12'), NextVolumeStatus.announced);
        expect(statusOn('2026-11'), NextVolumeStatus.announced);
        expect(statusOn('2026-10'), NextVolumeStatus.released);
      });

      test('a future date wins over an unknown status', () {
        expect(
          statusOn('2026-12-03', status: ReleaseStatus.unknown),
          NextVolumeStatus.announced,
        );
      });

      test('a past date wins over an announced status', () {
        expect(
          statusOn('2026-01-15', status: ReleaseStatus.announced),
          NextVolumeStatus.released,
        );
      });

      test('only the calendar day of today matters', () {
        final status = nextVolumeStatus(
          entry(
            next: info(
              status: ReleaseStatus.announced,
              date: const ReleaseDate(year: 2026, month: 11, day: 8),
            ),
          ),
          DateTime(2026, 11, 8, 23, 59, 59),
        );

        expect(status, NextVolumeStatus.announced);
      });
    });

    test('an announcement without a date tells nothing', () {
      expect(
        nextVolumeStatus(
          entry(next: info(status: ReleaseStatus.announced)),
          today,
        ),
        NextVolumeStatus.unknown,
      );
    });

    test('information about a volume the user already owns is stale', () {
      expect(
        nextVolumeStatus(
          entry(next: info(number: 108, status: ReleaseStatus.released)),
          today,
        ),
        NextVolumeStatus.unknown,
      );
      expect(
        nextVolumeStatus(
          entry(
            next: info(
              number: 50,
              status: ReleaseStatus.announced,
              date: const ReleaseDate(year: 2027, month: 1),
            ),
          ),
          today,
        ),
        NextVolumeStatus.unknown,
      );
    });

    test('information about a volume beyond the last owned + 1 is stale', () {
      expect(
        nextVolumeStatus(
          entry(
            ownedUpTo: 13,
            next: info(
              number: 15,
              status: ReleaseStatus.announced,
              date: const ReleaseDate(year: 2027, month: 1),
            ),
          ),
          today,
        ),
        NextVolumeStatus.unknown,
      );
    });

    test('information about a hole is still about a volume not owned', () {
      final series = Series(
        id: 'op',
        name: 'One Piece',
        keys: const ['one piece'],
        complete: false,
        next: info(number: 2, status: ReleaseStatus.released),
      );
      final shelf = shelfOf(
        [series],
        [
          Volume(
            id: '1',
            seriesId: 'op',
            number: 1,
            title: 'T1',
            authors: const [],
            lookup: LookupState.found,
            addedAt: DateTime(2026),
          ),
          Volume(
            id: '3',
            seriesId: 'op',
            number: 3,
            title: 'T3',
            authors: const [],
            lookup: LookupState.found,
            addedAt: DateTime(2026),
          ),
        ],
      );

      expect(
        nextVolumeStatus(shelf.entries.single, today),
        NextVolumeStatus.released,
      );
    });
  });

  group('nextVolumeCoverUrl', () {
    NextVolumeInfo covered(int number, String? url) => NextVolumeInfo(
      number: number,
      status: ReleaseStatus.released,
      source: ReleaseSource.bnf,
      checkedAt: DateTime(2026, 11),
      coverUrl: url,
    );

    test('the cover a source gave for the next volume', () {
      expect(
        nextVolumeCoverUrl(entry(next: covered(109, 'https://c/109.jpg'))),
        'https://c/109.jpg',
      );
    });

    test('none without one, or once that volume is owned', () {
      expect(nextVolumeCoverUrl(entry()), isNull);
      expect(nextVolumeCoverUrl(entry(next: covered(109, null))), isNull);
      expect(nextVolumeCoverUrl(entry(next: covered(109, ''))), isNull);
      expect(
        nextVolumeCoverUrl(
          entry(ownedUpTo: 109, next: covered(109, 'https://c/109.jpg')),
        ),
        isNull,
      );
    });
  });

  group('currentNextInfo', () {
    test('a catalogue answer from before the named edition is stale', () {
      // L'Atelier des Sorciers lue « Éd. grimoire » le 8 : le « tome 7
      // paru » dit avant était celui de l'édition courante.
      final released = NextVolumeInfo(
        number: 109,
        status: ReleaseStatus.released,
        source: ReleaseSource.bnf,
        checkedAt: DateTime(2026, 12),
      );
      Series series(SeriesEdition edition) => Series(
        id: 'op',
        name: 'One Piece',
        keys: const ['one piece'],
        complete: false,
        next: released,
        edition: edition,
      );
      ShelfEntry of(Series series) => shelfOf(
        [series],
        [
          for (var n = 1; n <= 108; n++)
            Volume(
              id: '$n',
              seriesId: 'op',
              number: n,
              title: 'T$n',
              authors: const [],
              lookup: LookupState.found,
              addedAt: DateTime(2026),
            ),
        ],
      ).entries.single;
      final since = DateTime(2026, 12, 8);

      expect(
        currentNextInfo(
          of(series(SeriesEdition(name: 'grimoire', isbn: 'i', since: since))),
        ),
        isNull,
      );
      expect(
        currentNextInfo(of(series(SeriesEdition(isbn: 'i', since: since)))),
        released,
      );
    });
  });

  group('upcomingVolumeNumber', () {
    test('a complete series has no upcoming volume', () {
      expect(upcomingVolumeNumber(entry(complete: true, next: info())), isNull);
    });

    test('takes the volume a source named when it is a hole', () {
      final series = Series(
        id: 'op',
        name: 'One Piece',
        keys: const ['one piece'],
        complete: false,
        next: info(number: 2, status: ReleaseStatus.released),
      );
      final shelf = shelfOf(
        [series],
        [
          for (final n in [1, 3])
            Volume(
              id: '$n',
              seriesId: 'op',
              number: n,
              title: 'T$n',
              authors: const [],
              lookup: LookupState.found,
              addedAt: DateTime(2026),
            ),
        ],
      );

      expect(upcomingVolumeNumber(shelf.entries.single), 2);
    });

    test('an info on an owned volume is stale: last owned + 1', () {
      expect(upcomingVolumeNumber(entry(next: info(number: 50))), 109);
    });

    test('an info beyond the last owned + 1 is stale: the last volume was '
        'removed', () {
      // Tome 15 renseigné, puis le 14 retiré : le prochain est le 14.
      expect(
        upcomingVolumeNumber(entry(ownedUpTo: 13, next: info(number: 15))),
        14,
      );
    });

    test('without info it is the last owned + 1', () {
      expect(upcomingVolumeNumber(entry()), 109);
    });

    test('an empty series starts at 1', () {
      expect(upcomingVolumeNumber(entry(ownedUpTo: 0)), 1);
    });
  });
}
