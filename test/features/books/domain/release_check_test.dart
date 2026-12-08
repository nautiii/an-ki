import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/next_volume_status.dart';
import 'package:an_ki/features/books/domain/release_check.dart';
import 'package:an_ki/features/books/domain/release_date.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/shelf.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:flutter_test/flutter_test.dart';

final now = DateTime(2026, 11, 11, 9);

NextVolumeInfo info({
  int number = 109,
  ReleaseStatus status = ReleaseStatus.unknown,
  ReleaseDate? date,
  ReleaseSource source = ReleaseSource.bnf,
  DateTime? checkedAt,
}) => NextVolumeInfo(
  number: number,
  status: status,
  date: date,
  source: source,
  checkedAt: checkedAt ?? DateTime(2026, 11),
);

/// Étagère d'une série [id] qui possède les tomes 1 à [ownedUpTo].
ShelfEntry entry({
  String id = 'op',
  String name = 'One Piece',
  List<String> keys = const ['one piece'],
  NextVolumeInfo? next,
  bool complete = false,
  int ownedUpTo = 108,
  SeriesEdition? edition,
  int? lastVolume,
}) {
  final series = Series(
    id: id,
    name: name,
    keys: keys,
    complete: complete,
    next: next,
    edition: edition,
    artwork: lastVolume == null
        ? null
        : SeriesArtwork(
            url: 'https://a',
            forName: name,
            checkedAt: DateTime(2026, 11),
            lastVolume: lastVolume,
            endChecked: true,
          ),
  );
  final volumes = [
    for (var n = 1; n <= ownedUpTo; n++)
      Volume(
        id: '$id$n',
        seriesId: id,
        number: n,
        title: 'T$n',
        authors: const [],
        lookup: LookupState.found,
        addedAt: DateTime(2026),
      ),
  ];
  return shelfOf([series], volumes).entries.single;
}

/// Notice de la BnF : série et numéro structurés, date d'édition.
BookMetadata record({
  String title = 'One Piece',
  String? series = 'One Piece',
  int? number = 109,
  String? publishedDate = '2026',
  String? edition,
}) => BookMetadata(
  title: title,
  authors: const [],
  publishedDate: publishedDate,
  seriesTitle: series,
  seriesNumber: number,
  edition: edition,
);

void main() {
  group('needsReleaseCheck', () {
    test('a series nobody checked, or with stale info, is due', () {
      expect(needsReleaseCheck(entry(), now), isTrue);
      // L'information porte sur un tome désormais possédé.
      expect(
        needsReleaseCheck(
          entry(next: info(number: 108, source: ReleaseSource.user)),
          now,
        ),
        isTrue,
      );
      // Le dernier tome a été retiré : l'information de la BnF sur le
      // suivant du tome retiré est périmée.
      expect(
        needsReleaseCheck(
          entry(ownedUpTo: 107, next: info(status: ReleaseStatus.released)),
          now,
        ),
        isTrue,
      );
    });

    test('a date the user entered survives the removal of the last volume', () {
      // Saisie pour le 109, puis le 108 retiré : « Annuler » la retrouve.
      expect(
        needsReleaseCheck(
          entry(
            ownedUpTo: 107,
            next: info(
              source: ReleaseSource.user,
              status: ReleaseStatus.announced,
              date: const ReleaseDate(year: 2026, month: 12),
            ),
          ),
          now,
        ),
        isFalse,
      );
    });

    test('a closed series, a date the user entered, a released volume: '
        'nothing to learn', () {
      expect(needsReleaseCheck(entry(complete: true), now), isFalse);
      expect(
        needsReleaseCheck(
          entry(
            next: info(
              source: ReleaseSource.user,
              status: ReleaseStatus.announced,
              date: const ReleaseDate(year: 2026, month: 12),
              checkedAt: DateTime(2025),
            ),
          ),
          now,
        ),
        isFalse,
      );
      expect(
        needsReleaseCheck(
          entry(
            next: info(
              status: ReleaseStatus.released,
              checkedAt: DateTime(2025),
            ),
          ),
          now,
        ),
        isFalse,
      );
      // Une date annoncée passée vaut « paru ».
      expect(
        needsReleaseCheck(
          entry(
            next: info(
              status: ReleaseStatus.announced,
              date: const ReleaseDate(year: 2026, month: 10, day: 2),
              checkedAt: DateTime(2025),
            ),
          ),
          now,
        ),
        isFalse,
      );
    });

    test('a released volume without a cover, checked before the covers '
        'came, is checked once more from that day', () {
      final day = nextCoversSince;
      final before = day.subtract(const Duration(days: 1));
      bool due({String? cover, required DateTime checkedAt, DateTime? at}) =>
          needsReleaseCheck(
            entry(
              next: NextVolumeInfo(
                number: 109,
                status: ReleaseStatus.released,
                source: ReleaseSource.bnf,
                checkedAt: checkedAt,
                coverUrl: cover,
              ),
            ),
            at ?? day.add(const Duration(hours: 9)),
          );

      expect(due(checkedAt: before), isTrue);
      // Pas avant ce jour : la version d'avant le vérifierait sans image.
      expect(due(checkedAt: before, at: before), isFalse);
      // Une fois seulement, et jamais avec sa couverture.
      expect(due(checkedAt: day), isFalse);
      expect(due(checkedAt: before, cover: 'https://c/109.jpg'), isFalse);
    });

    test('a volume checked before its release, without a cover, is checked '
        'once more after it', () {
      bool due(DateTime checkedAt, DateTime at) => needsReleaseCheck(
        entry(
          next: NextVolumeInfo(
            number: 109,
            status: ReleaseStatus.announced,
            date: const ReleaseDate(year: 2026, month: 12, day: 15),
            source: ReleaseSource.bnf,
            checkedAt: checkedAt,
          ),
        ),
        at,
      );

      expect(due(DateTime(2026, 12, 10), DateTime(2026, 12, 16, 9)), isTrue);
      // Vérifié le jour même : la couverture a pu arriver avec le tome.
      expect(due(DateTime(2026, 12, 15, 9), DateTime(2026, 12, 16)), isTrue);
      expect(due(DateTime(2026, 12, 16, 9), DateTime(2026, 12, 17)), isFalse);
    });

    test('otherwise, once the last check is a week old', () {
      bool dueAfter(DateTime checkedAt) =>
          needsReleaseCheck(entry(next: info(checkedAt: checkedAt)), now);

      expect(dueAfter(now.subtract(const Duration(days: 7))), isTrue);
      expect(
        dueAfter(now.subtract(const Duration(days: 6, hours: 23))),
        isFalse,
      );
      // Une horloge en avance ne fait pas vérifier en boucle.
      expect(dueAfter(now.add(const Duration(days: 1))), isFalse);
      expect(
        needsReleaseCheck(
          entry(
            next: info(
              status: ReleaseStatus.announced,
              date: const ReleaseDate(year: 2026, month: 12, day: 3),
              checkedAt: DateTime(2026, 11, 2),
            ),
          ),
          now,
        ),
        isTrue,
      );
    });
  });

  group('entriesToCheck', () {
    test('never checked first, then the oldest check, within the limit', () {
      final fresh = entry(
        id: 'a',
        next: info(checkedAt: now),
      );
      final old = entry(
        id: 'b',
        next: info(checkedAt: DateTime(2026, 10)),
      );
      final older = entry(
        id: 'c',
        next: info(checkedAt: DateTime(2026, 9)),
      );
      final never = entry(id: 'd');
      final stale = entry(
        id: 'e',
        next: info(number: 100, checkedAt: DateTime(2026, 11, 10)),
      );

      final due = entriesToCheck([fresh, old, older, never, stale], now);

      expect(due.map((e) => e.series.id), ['d', 'e', 'c', 'b']);
      expect(
        entriesToCheck(
          [old, older, never],
          now,
          limit: 2,
        ).map((e) => e.series.id),
        ['d', 'c'],
      );
    });

    test('caps one opening at twenty series', () {
      final many = [for (var i = 0; i < 30; i++) entry(id: 's$i')];

      expect(entriesToCheck(many, now), hasLength(releaseChecksPerOpening));
      expect(releaseChecksPerOpening, 20);
    });
  });

  group('checkedRelease', () {
    test('a date the user entered beyond the checked volume is kept', () {
      // Saisie pour le 109, puis le 108 retiré : rien n'est écrit pour le 108.
      final removed = entry(
        ownedUpTo: 107,
        next: info(
          source: ReleaseSource.user,
          status: ReleaseStatus.announced,
          date: const ReleaseDate(year: 2026, month: 12),
        ),
      );

      expect(
        checkedRelease(
          removed,
          108,
          [record(number: 108, publishedDate: '2026-10-01')],
          now,
          google: const [],
        ),
        isNull,
      );
    });

    test('a record of the volume with a year only: released', () {
      expect(
        checkedRelease(entry(), 109, [record()], now),
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.released,
          source: ReleaseSource.bnf,
          checkedAt: now,
        ),
      );
    });

    test('a day to come (publisher metadata before release): announced', () {
      final result = checkedRelease(entry(), 109, [
        record(publishedDate: '2026-12-03'),
      ], now);

      expect(result!.status, ReleaseStatus.announced);
      expect(result.date, const ReleaseDate(year: 2026, month: 12, day: 3));
      expect(result.source, ReleaseSource.bnf);
    });

    test('a past day, or today: released, with its date', () {
      final past = checkedRelease(entry(), 109, [
        record(publishedDate: '2026-09-23'),
      ], now);
      final today = checkedRelease(entry(), 109, [
        record(publishedDate: '2026-11-11'),
      ], now);

      expect(past!.status, ReleaseStatus.released);
      expect(past.date, const ReleaseDate(year: 2026, month: 9, day: 23));
      expect(today!.status, ReleaseStatus.announced);
    });

    test('several records: the earliest dated one', () {
      final result = checkedRelease(entry(), 109, [
        record(),
        record(publishedDate: '2027-01-14'),
        record(publishedDate: '2026-12-03'),
        record(publishedDate: '2026-12'),
      ], now);

      expect(result!.date, const ReleaseDate(year: 2026, month: 12));
    });

    test('reads the title like a scan, « Édition originale » dropped', () {
      final result = checkedRelease(entry(), 109, [
        record(
          title: 'One Piece - Édition originale - Tome 109',
          series: 'Shonen One Piece',
          number: null,
        ),
      ], now);

      expect(result!.status, ReleaseStatus.released);
    });

    test('ignores another series, another number, a low-confidence guess', () {
      final result = checkedRelease(entry(), 109, [
        record(series: 'One Piece Party'),
        record(number: 1109),
        record(number: 110),
        // Repère en tête du titre : confiance basse.
        record(title: 'Tome 109 - One Piece', series: null, number: null),
      ], now);

      expect(result!.status, ReleaseStatus.unknown);
    });

    test('matches an old name of the series', () {
      final result = checkedRelease(
        entry(keys: const ['one piece', 'op']),
        109,
        [record(series: 'OP')],
        now,
      );

      expect(result!.status, ReleaseStatus.released);
    });

    test('no record: unknown, checked now', () {
      expect(
        checkedRelease(entry(), 109, const [], now),
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.unknown,
          source: ReleaseSource.bnf,
          checkedAt: now,
        ),
      );
    });

    test('no record keeps what is known of the same volume', () {
      final entered = info(
        source: ReleaseSource.user,
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2026, month: 12, day: 3),
      );
      final seen = info(
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2026, month: 12, day: 3),
      );

      expect(checkedRelease(entry(next: entered), 109, const [], now), isNull);
      // Une notice vue avant reste, vérifiée maintenant : la série n'est plus
      // due à chaque ouverture.
      expect(
        checkedRelease(entry(next: seen), 109, const [], now),
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.announced,
          date: const ReleaseDate(year: 2026, month: 12, day: 3),
          source: ReleaseSource.bnf,
          checkedAt: now,
        ),
      );
      // Une recherche vaine d'avant se met à jour.
      expect(
        checkedRelease(entry(next: info()), 109, const [], now)!.checkedAt,
        now,
      );
      // Un autre tome : ce qui était su est périmé.
      expect(
        checkedRelease(entry(next: seen), 110, const [], now)!.number,
        110,
      );
    });

    test('a dated record replaces a date the user entered', () {
      final entered = info(
        source: ReleaseSource.user,
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2026, month: 12, day: 3),
      );

      final result = checkedRelease(entry(next: entered), 109, [
        record(publishedDate: '2026-12-05'),
      ], now);

      expect(result!.source, ReleaseSource.bnf);
      expect(result.date, const ReleaseDate(year: 2026, month: 12, day: 5));
    });

    test('a record dated by its year only keeps a date the user entered', () {
      final entered = info(
        source: ReleaseSource.user,
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2026, month: 12, day: 3),
      );

      expect(
        checkedRelease(entry(next: entered), 109, [record()], now),
        isNull,
      );
    });

    test('a record of a year to come announces the volume, without date', () {
      expect(
        checkedRelease(entry(), 109, [record(publishedDate: 'DL 2027')], now),
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.announced,
          source: ReleaseSource.bnf,
          checkedAt: now,
        ),
      );
      // Une seule notice de cette année : paru.
      expect(
        checkedRelease(entry(), 109, [
          record(publishedDate: '2027'),
          record(),
        ], now)!.status,
        ReleaseStatus.released,
      );
    });
  });

  group('mentionsVolume', () {
    test('only a record of this series and this number counts', () {
      expect(mentionsVolume(entry(), 109, [record()]), isTrue);
      expect(mentionsVolume(entry(), 109, [record(number: 110)]), isFalse);
      expect(
        mentionsVolume(entry(), 109, [
          record(title: 'Tokyo ghoul Re', series: 'Tokyo ghoul Re'),
        ]),
        isFalse,
      );
      expect(mentionsVolume(entry(), 109, const []), isFalse);
    });
  });

  group('a series finished per AniList', () {
    test('is checked monthly, at the BnF only', () {
      NextVolumeInfo nothing(Duration age) =>
          info(checkedAt: now.subtract(age));

      expect(needsReleaseCheck(entry(lastVolume: 108), now), isTrue);
      expect(
        needsReleaseCheck(
          entry(lastVolume: 108, next: nothing(releaseCheckInterval)),
          now,
        ),
        isFalse,
      );
      expect(
        needsReleaseCheck(
          entry(lastVolume: 108, next: nothing(endedCheckInterval)),
          now,
        ),
        isTrue,
      );
      expect(
        needsGoogleCheck(entry(lastVolume: 108), 109, const [], now),
        isFalse,
      );
    });

    test('a BnF record of the next volume reopens it', () {
      final ended = entry(lastVolume: 108);
      final released = checkedRelease(ended, 109, [record()], now);

      expect(released?.status, ReleaseStatus.released);
      expect(
        nextVolumeStatus(entry(lastVolume: 108, next: released), now),
        NextVolumeStatus.released,
      );
    });
  });

  group('editions', () {
    final grimoire = SeriesEdition(
      name: 'grimoire',
      isbn: 'i',
      since: DateTime(2026, 11, 8),
    );

    test('only the records of the series edition count', () {
      final named = entry(edition: grimoire);
      final standard = entry(
        edition: SeriesEdition(isbn: 'i', since: DateTime(2026, 11, 8)),
      );
      final unread = entry();
      final plain = record(publishedDate: '2020');
      final special = record(edition: 'grimoire');

      expect(mentionsVolume(named, 109, [plain]), isFalse);
      expect(mentionsVolume(named, 109, [special]), isTrue);
      expect(mentionsVolume(standard, 109, [special]), isFalse);
      expect(mentionsVolume(standard, 109, [plain]), isTrue);
      expect(mentionsVolume(unread, 109, [special]), isTrue);
      // Le tome courant de 2020 ne dit pas « paru » pour la série Grimoire.
      expect(
        checkedRelease(named, 109, [plain], now)?.status,
        ReleaseStatus.unknown,
      );
    });

    test('Google, which names no edition, is not asked for a named one', () {
      expect(
        needsGoogleCheck(entry(edition: grimoire), 109, const [], now),
        isFalse,
      );
    });

    test('what the BnF said before the edition is not kept', () {
      final before = info(status: ReleaseStatus.released);
      final named = entry(next: before, edition: grimoire);

      // Sans notice de cette édition : inconnu, pas l'ancien « paru ».
      expect(
        checkedRelease(named, 109, const [], now)?.status,
        ReleaseStatus.unknown,
      );
      expect(needsReleaseCheck(named, now), isTrue);
    });

    test('cover candidates come from the series edition only', () {
      final candidates = coverCandidates(entry(edition: grimoire), 109, [
        const BookMetadata(
          title: 'One Piece',
          authors: [],
          seriesTitle: 'One Piece',
          seriesNumber: 109,
          catalogCoverUrl: 'https://bnf/standard',
        ),
        const BookMetadata(
          title: 'One Piece',
          authors: [],
          seriesTitle: 'One Piece',
          seriesNumber: 109,
          catalogCoverUrl: 'https://bnf/grimoire',
          edition: 'grimoire',
        ),
      ], shopCoverOf: (_) => null);

      expect(candidates, ['https://bnf/grimoire']);
    });
  });

  group('needsGoogleCheck', () {
    test('when the BnF has no record, or a year to come only', () {
      expect(needsGoogleCheck(entry(), 109, const [], now), isTrue);
      expect(
        needsGoogleCheck(entry(), 109, [record(publishedDate: '2027')], now),
        isTrue,
      );
    });

    test('never when the BnF dates or releases it, or the user entered it', () {
      expect(
        needsGoogleCheck(entry(), 109, [
          record(publishedDate: '2026-12-03'),
        ], now),
        isFalse,
      );
      expect(needsGoogleCheck(entry(), 109, [record()], now), isFalse);
      final entered = info(
        source: ReleaseSource.user,
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2026, month: 12),
      );
      expect(
        needsGoogleCheck(entry(next: entered), 109, const [], now),
        isFalse,
      );
    });

    test(
      'never over a BnF date or « paru » already known, nor a past Google date',
      () {
        for (final known in [
          info(
            status: ReleaseStatus.announced,
            date: const ReleaseDate(year: 2026, month: 12, day: 3),
          ),
          info(status: ReleaseStatus.released),
          info(
            source: ReleaseSource.googleBooks,
            status: ReleaseStatus.announced,
            date: const ReleaseDate(year: 2026, month: 11, day: 2),
          ),
        ]) {
          expect(
            needsGoogleCheck(entry(next: known), 109, const [], now),
            isFalse,
            reason: '$known',
          );
        }
        // Une date Google à venir se revérifie.
        expect(
          needsGoogleCheck(
            entry(
              next: info(
                source: ReleaseSource.googleBooks,
                status: ReleaseStatus.announced,
                date: const ReleaseDate(year: 2026, month: 12, day: 2),
              ),
            ),
            109,
            const [],
            now,
          ),
          isTrue,
        );
      },
    );
  });

  group('checkedRelease with Google Books', () {
    /// Volume Google : le titre seul, comme Google le donne.
    BookMetadata volume(
      String? date, {
      String title = 'One Piece - Édition originale - Tome 109',
    }) => BookMetadata(title: title, authors: const [], publishedDate: date);

    test('a day to come: announced, by Google Books', () {
      expect(
        checkedRelease(
          entry(),
          109,
          const [],
          now,
          google: [volume('2027-01-06'), volume('2026-12-02')],
        ),
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.announced,
          date: const ReleaseDate(year: 2026, month: 12, day: 2),
          source: ReleaseSource.googleBooks,
          checkedAt: now,
        ),
      );
    });

    test('a past date, a year only, a chapter, another volume: nothing', () {
      expect(
        checkedRelease(
          entry(),
          109,
          const [],
          now,
          google: [
            volume('2026-04-17'),
            volume('2027'),
            volume(
              '2026-12-02',
              title: 'One Piece édition originale - Chapitre 109',
            ),
            volume('2026-12-02', title: 'One Piece - Tome 110'),
          ],
        ),
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.unknown,
          source: ReleaseSource.bnf,
          checkedAt: now,
        ),
      );
    });

    test('this month, or today: announced', () {
      for (final date in ['2026-11', '2026-11-11']) {
        expect(
          checkedRelease(
            entry(),
            109,
            const [],
            now,
            google: [volume(date)],
          )!.status,
          ReleaseStatus.announced,
          reason: date,
        );
      }
    });

    test('a BnF date known before wins, even when the BnF is silent today', () {
      final seen = info(
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2026, month: 12, day: 3),
      );

      expect(
        checkedRelease(
          entry(next: seen),
          109,
          const [],
          now,
          google: [volume('2026-12-02')],
        ),
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.announced,
          date: const ReleaseDate(year: 2026, month: 12, day: 3),
          source: ReleaseSource.bnf,
          checkedAt: now,
        ),
      );
    });

    test('a dated BnF record wins', () {
      expect(
        checkedRelease(
          entry(),
          109,
          [record(publishedDate: '2026-12-05')],
          now,
          google: [volume('2026-12-02')],
        )!.source,
        ReleaseSource.bnf,
      );
    });

    test('dates a BnF announcement of a year to come', () {
      expect(
        checkedRelease(
          entry(),
          109,
          [record(publishedDate: '2027')],
          now,
          google: [volume('2027-01-06')],
        )!.date,
        const ReleaseDate(year: 2027, month: 1, day: 6),
      );
      // Une date Google d'une autre année que celle de la BnF : écartée.
      expect(
        checkedRelease(
          entry(),
          109,
          [record(publishedDate: '2027')],
          now,
          google: [volume('2026-12-02')],
        )!.date,
        isNull,
      );
    });

    test('never replaces a date the user entered', () {
      final entered = info(
        source: ReleaseSource.user,
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2026, month: 12),
      );

      expect(
        checkedRelease(
          entry(next: entered),
          109,
          const [],
          now,
          google: [volume('2026-12-02')],
        ),
        isNull,
      );
    });

    test('a Google date already known: kept while Google is down', () {
      final known = info(
        source: ReleaseSource.googleBooks,
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2026, month: 12, day: 2),
      );

      // Google n'a pu répondre : ni la BnF muette ni une année ne l'effacent,
      // et sa date de vérification ne bouge pas.
      expect(checkedRelease(entry(next: known), 109, const [], now), isNull);
      expect(
        checkedRelease(entry(next: known), 109, [
          record(publishedDate: '2027'),
        ], now),
        isNull,
      );
      // Google ne l'a plus : rien n'est su.
      expect(
        checkedRelease(
          entry(next: known),
          109,
          const [],
          now,
          google: const [],
        )!.status,
        ReleaseStatus.unknown,
      );
      // Passée, elle reste : le tome devrait être sorti.
      final passed = info(
        source: ReleaseSource.googleBooks,
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2026, month: 11, day: 2),
      );
      expect(
        checkedRelease(
          entry(next: passed),
          109,
          const [],
          now,
          google: [volume('2026-11-02')],
        ),
        isNull,
      );
      // Google ne l'a plus, la BnF annonce une année : annoncé sans date.
      expect(
        checkedRelease(
          entry(next: known),
          109,
          [record(publishedDate: '2027')],
          now,
          google: const [],
        ),
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.announced,
          source: ReleaseSource.bnf,
          checkedAt: now,
        ),
      );
      // La BnF le dit paru : paru.
      expect(
        checkedRelease(entry(next: known), 109, [record()], now)!.status,
        ReleaseStatus.released,
      );
    });
  });

  group('enteredDateOf', () {
    test('the date the user entered for the next volume only', () {
      const date = ReleaseDate(year: 2026, month: 12);
      NextVolumeInfo next({
        int number = 109,
        ReleaseSource source = ReleaseSource.user,
      }) => info(
        number: number,
        source: source,
        status: ReleaseStatus.announced,
        date: date,
      );

      expect(enteredDateOf(entry(next: next())), date);
      expect(enteredDateOf(entry()), isNull);
      expect(
        enteredDateOf(entry(next: next(source: ReleaseSource.bnf))),
        isNull,
      );
      // Tome désormais possédé.
      expect(enteredDateOf(entry(next: next(number: 108))), isNull);
    });
  });

  group('enteredRelease', () {
    test('announced until the day, released after', () {
      final coming = enteredRelease(
        109,
        const ReleaseDate(year: 2026, month: 11),
        now,
      );
      final gone = enteredRelease(
        109,
        const ReleaseDate(year: 2026, month: 11, day: 10),
        now,
      );

      expect(
        coming,
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.announced,
          date: const ReleaseDate(year: 2026, month: 11),
          source: ReleaseSource.user,
          checkedAt: now,
        ),
      );
      expect(gone.status, ReleaseStatus.released);
    });

    test('keeps the cover found for this volume, not for another', () {
      const date = ReleaseDate(year: 2026, month: 12);
      Series withNext(int number) => Series(
        id: 'op',
        name: 'One Piece',
        keys: const ['one piece'],
        complete: false,
        next: NextVolumeInfo(
          number: number,
          status: ReleaseStatus.released,
          source: ReleaseSource.bnf,
          checkedAt: DateTime(2026, 11),
          coverUrl: 'https://c/$number.jpg',
        ),
      );

      expect(
        enteredRelease(109, date, now, series: withNext(109)).coverUrl,
        'https://c/109.jpg',
      );
      expect(
        enteredRelease(109, date, now, series: withNext(110)).coverUrl,
        isNull,
      );
      expect(enteredRelease(109, date, now).coverUrl, isNull);
    });
  });

  group('coverCandidates', () {
    String? shop(String isbn) => 'https://shop/$isbn.jpg';

    test('the BnF covers first, then the shop by ISBN, then Google', () {
      const bnf = BookMetadata(
        title: 'One Piece',
        authors: [],
        seriesTitle: 'One Piece',
        seriesNumber: 109,
        isbn: '9782344000001',
        catalogCoverUrl: 'https://bnf/109',
      );
      const google = BookMetadata(
        title: 'One Piece - Tome 109',
        authors: [],
        isbn: '9782344000002',
        imageUrl: 'https://google/109',
      );
      // Un autre tome, et une notice sans couverture ni ISBN.
      final other = record(number: 110);

      expect(
        coverCandidates(
          entry(),
          109,
          [bnf, other, record()],
          google: [google],
          shopCoverOf: shop,
        ),
        [
          'https://bnf/109',
          'https://shop/9782344000001.jpg',
          'https://shop/9782344000002.jpg',
          'https://google/109',
        ],
      );
    });

    test('the same address once; Google not asked, the BnF alone', () {
      const bnf = BookMetadata(
        title: 'One Piece',
        authors: [],
        seriesTitle: 'One Piece',
        seriesNumber: 109,
        isbn: '9782344000001',
      );

      expect(coverCandidates(entry(), 109, [bnf, bnf], shopCoverOf: shop), [
        'https://shop/9782344000001.jpg',
      ]);
      expect(
        coverCandidates(entry(), 109, const [], shopCoverOf: shop),
        isEmpty,
      );
    });

    test('nothing to look for when this volume has its cover', () {
      final covered = entry(
        next: NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.released,
          source: ReleaseSource.bnf,
          checkedAt: DateTime(2026, 11),
          coverUrl: 'https://c/109.jpg',
        ),
      );
      const bnf = BookMetadata(
        title: 'One Piece',
        authors: [],
        seriesTitle: 'One Piece',
        seriesNumber: 109,
        catalogCoverUrl: 'https://bnf/109',
      );

      expect(coverCandidates(covered, 109, [bnf], shopCoverOf: shop), isEmpty);
    });
  });

  group('coveredRelease', () {
    final known = NextVolumeInfo(
      number: 109,
      status: ReleaseStatus.released,
      source: ReleaseSource.bnf,
      checkedAt: DateTime(2026, 11),
      coverUrl: 'https://c/109.jpg',
    );

    test('what the check writes, with the cover found', () {
      final checked = info(status: ReleaseStatus.released, checkedAt: now);

      expect(
        coveredRelease(entry(), 109, checked, 'https://bnf/109', now),
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.released,
          source: ReleaseSource.bnf,
          checkedAt: now,
          coverUrl: 'https://bnf/109',
        ),
      );
      expect(coveredRelease(entry(), 109, checked, null, now), checked);
    });

    test('no cover found: the one this volume had stays', () {
      final checked = info(status: ReleaseStatus.released, checkedAt: now);

      expect(
        coveredRelease(entry(next: known), 109, checked, null, now)?.coverUrl,
        'https://c/109.jpg',
      );
      // Celle d'un autre tome ne passe pas au suivant.
      expect(
        coveredRelease(
          entry(ownedUpTo: 109, next: known),
          110,
          info(number: 110, checkedAt: now),
          null,
          now,
        )?.coverUrl,
        isNull,
      );
    });

    test('nothing to write: the cover found is added to what was known', () {
      final entered = NextVolumeInfo(
        number: 109,
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2026, month: 12),
        source: ReleaseSource.user,
        checkedAt: DateTime(2026, 11),
      );

      expect(
        coveredRelease(entry(next: entered), 109, null, 'https://bnf/109', now),
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.announced,
          date: const ReleaseDate(year: 2026, month: 12),
          source: ReleaseSource.user,
          checkedAt: DateTime(2026, 11),
          coverUrl: 'https://bnf/109',
        ),
      );
      expect(
        coveredRelease(entry(next: entered), 109, null, null, now),
        isNull,
      );
      expect(coveredRelease(entry(next: known), 109, null, null, now), isNull);
      expect(
        coveredRelease(entry(), 109, null, 'https://bnf/109', now),
        isNull,
      );
    });

    test('a released volume still without a cover is said checked now, '
        'so its one more check does not come back', () {
      // Une date Google passée : la vérification ne réécrit rien.
      final passed = info(
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2026, month: 11, day: 2),
        source: ReleaseSource.googleBooks,
      );

      expect(
        coveredRelease(entry(next: passed), 109, null, null, now),
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.announced,
          date: const ReleaseDate(year: 2026, month: 11, day: 2),
          source: ReleaseSource.googleBooks,
          checkedAt: now,
        ),
      );
      // Pas une date saisie : elle garde le jour de sa saisie.
      final entered = info(
        status: ReleaseStatus.released,
        source: ReleaseSource.user,
      );
      expect(
        coveredRelease(entry(next: entered), 109, null, null, now),
        isNull,
      );
    });
  });

  group('awaitsCover', () {
    final known = info(status: ReleaseStatus.released);

    test('only a released volume told again, without a cover', () {
      expect(
        awaitsCover(
          entry(next: known),
          109,
          info(status: ReleaseStatus.released, checkedAt: now),
          now,
        ),
        isTrue,
      );
    });

    test('news is written even without its cover', () {
      // La BnF le dit paru pour la première fois.
      expect(
        awaitsCover(
          entry(next: info()),
          109,
          info(status: ReleaseStatus.released, checkedAt: now),
          now,
        ),
        isFalse,
      );
      expect(
        awaitsCover(
          entry(),
          109,
          info(status: ReleaseStatus.released, checkedAt: now),
          now,
        ),
        isFalse,
      );
      // Une couverture trouvée : rien à attendre.
      expect(
        awaitsCover(
          entry(next: known),
          109,
          NextVolumeInfo(
            number: 109,
            status: ReleaseStatus.released,
            source: ReleaseSource.bnf,
            checkedAt: now,
            coverUrl: 'https://c/109.jpg',
          ),
          now,
        ),
        isFalse,
      );
    });
  });

  group('isReleasedWithoutCover', () {
    test('released, or its date passed, and no cover', () {
      expect(
        isReleasedWithoutCover(info(status: ReleaseStatus.released), now),
        isTrue,
      );
      expect(
        isReleasedWithoutCover(
          info(
            status: ReleaseStatus.announced,
            date: const ReleaseDate(year: 2026, month: 10, day: 2),
          ),
          now,
        ),
        isTrue,
      );
      expect(
        isReleasedWithoutCover(
          info(
            status: ReleaseStatus.announced,
            date: const ReleaseDate(year: 2026, month: 12, day: 3),
          ),
          now,
        ),
        isFalse,
      );
      expect(isReleasedWithoutCover(info(), now), isFalse);
      expect(
        isReleasedWithoutCover(
          NextVolumeInfo(
            number: 109,
            status: ReleaseStatus.released,
            source: ReleaseSource.bnf,
            checkedAt: now,
            coverUrl: 'https://c/109.jpg',
          ),
          now,
        ),
        isFalse,
      );
    });
  });
}
