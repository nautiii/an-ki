import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bnf_catalog.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:an_ki/features/books/data/google_books_catalog.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/release_check.dart';
import 'package:an_ki/features/books/domain/release_date.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/shelf_failure.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/providers/release_check.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

final _now = DateTime(2026, 11, 11, 9);

Series _series(String id, String name, {NextVolumeInfo? next}) => Series(
  id: id,
  name: name,
  keys: [name.toLowerCase()],
  complete: false,
  next: next,
);

Volume _volume(String seriesId, int number) => Volume(
  id: '$seriesId-$number',
  seriesId: seriesId,
  number: number,
  title: 'T$number',
  authors: const [],
  lookup: LookupState.found,
  addedAt: DateTime(2026),
);

BookMetadata _record(
  String series,
  int number, {
  String? date,
  String? isbn,
  String? cover,
}) => BookMetadata(
  title: series,
  authors: const [],
  seriesTitle: series,
  seriesNumber: number,
  publishedDate: date,
  isbn: isbn,
  catalogCoverUrl: cover,
);

const _bnf109 = 'https://catalogue.bnf.fr/couverture?idArk=ark:/12148/cb109';
const _decitre109 =
    'https://products-images.di-static.com/image/x/9782344000109-475x500-1.jpg';

void main() {
  late RecordingBookshelfRepository shelf;
  late RecordingBnfCatalog bnf;
  late RecordingGoogleBooksCatalog google;
  late RecordingCoverStore covers;

  ProviderContainer makeContainer({
    String? uid = 'u1',
    Override? session,
    DateTime? now,
  }) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(shelf),
        bnfCatalogProvider.overrideWithValue(bnf),
        googleBooksCatalogProvider.overrideWithValue(google),
        coverStoreProvider.overrideWithValue(covers),
        session ?? currentUidProvider.overrideWithValue(uid),
        clockProvider.overrideWithValue(() => now ?? _now),
      ],
    );
    container.listen(releaseCheckProvider, (_, _) {});
    return container;
  }

  ReleaseCheck checkOf(ProviderContainer container) =>
      container.read(releaseCheckProvider.notifier);

  /// Laisse partir les écritures non attendues.
  Future<void> flush() => Future<void>.delayed(Duration.zero);

  setUp(() {
    shelf = RecordingBookshelfRepository(
      series: [_series('op', 'One Piece'), _series('bl', 'Blue Lock')],
      volumes: [_volume('op', 108), _volume('bl', 35)],
    );
    bnf = RecordingBnfCatalog({
      ('One Piece', 109): [_record('One Piece', 109, date: '2026-12-03')],
    });
    google = RecordingGoogleBooksCatalog();
    covers = RecordingCoverStore();
  });

  group('checkStale', () {
    test('checks every due series and keeps what the BnF says', () async {
      final container = makeContainer();

      await checkOf(container).checkStale();
      await flush();

      expect(
        bnf.asked,
        unorderedEquals([('One Piece', 109), ('Blue Lock', 36)]),
      );
      final bySeries = {for (final s in shelf.series) s.id: s.next};
      expect(
        bySeries['op'],
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.announced,
          date: const ReleaseDate(year: 2026, month: 12, day: 3),
          source: ReleaseSource.bnf,
          checkedAt: _now,
        ),
      );
      expect(
        bySeries['bl'],
        NextVolumeInfo(
          number: 36,
          status: ReleaseStatus.unknown,
          source: ReleaseSource.bnf,
          checkedAt: _now,
        ),
      );
      // Rien n'a été demandé : l'état reste au repos.
      expect(container.read(releaseCheckProvider), const AsyncData<void>(null));
    });

    test(
      'asks Google what the BnF does not date, for a date to come',
      () async {
        google = RecordingGoogleBooksCatalog({
          ('Blue Lock', 36): [
            const BookMetadata(
              title: 'Blue Lock - Tome 36',
              authors: [],
              publishedDate: '2026-12-15',
            ),
          ],
        });
        final container = makeContainer();

        await checkOf(container).checkStale();
        await flush();

        // One Piece est daté par la BnF : Google n'est pas interrogé.
        expect(google.asked, [('Blue Lock', 36)]);
        expect(
          shelf.series.firstWhere((s) => s.id == 'bl').next,
          NextVolumeInfo(
            number: 36,
            status: ReleaseStatus.announced,
            date: const ReleaseDate(year: 2026, month: 12, day: 15),
            source: ReleaseSource.googleBooks,
            checkedAt: _now,
          ),
        );
      },
    );

    test(
      'Google failing: nothing undated written, Google asked again next pass',
      () async {
        shelf = RecordingBookshelfRepository(
          series: [_series('bl', 'Blue Lock'), _series('fr', 'Frieren')],
          volumes: [_volume('bl', 35), _volume('fr', 15)],
        );
        google.failure = BookFailure.quotaExceeded;
        final container = makeContainer();

        await checkOf(container).checkStale();
        await flush();

        expect(bnf.asked, hasLength(2));
        // Le quota tombé, Google n'est plus interrogé de la passe.
        expect(google.asked, hasLength(1));
        // « Rien à la BnF » repousserait la vérification d'une semaine.
        expect(shelf.series.every((s) => s.next == null), isTrue);
        expect(
          container.read(releaseCheckProvider),
          const AsyncData<void>(null),
        );

        google.failure = null;
        await checkOf(container).checkStale();
        await flush();

        expect(google.asked, hasLength(3));
        expect(
          shelf.series.map((s) => s.next?.status),
          everyElement(ReleaseStatus.unknown),
        );
      },
    );

    test('skips a series checked this week, or by the user', () async {
      shelf = RecordingBookshelfRepository(
        series: [
          _series(
            'op',
            'One Piece',
            next: NextVolumeInfo(
              number: 109,
              status: ReleaseStatus.unknown,
              source: ReleaseSource.bnf,
              checkedAt: DateTime(2026, 11, 8),
            ),
          ),
          _series(
            'bl',
            'Blue Lock',
            next: NextVolumeInfo(
              number: 36,
              status: ReleaseStatus.announced,
              date: const ReleaseDate(year: 2027, month: 1),
              source: ReleaseSource.user,
              checkedAt: DateTime(2026, 9),
            ),
          ),
        ],
        volumes: [_volume('op', 108), _volume('bl', 35)],
      );
      final container = makeContainer();

      await checkOf(container).checkStale();

      expect(bnf.asked, isEmpty);
    });

    test('keeps the cover of the next volume, downloaded', () async {
      bnf = RecordingBnfCatalog({
        ('One Piece', 109): [
          _record(
            'One Piece',
            109,
            date: '2026-12-03',
            isbn: '9782344000109',
            cover: _bnf109,
          ),
        ],
      });
      covers = RecordingCoverStore(answers: {_bnf109: true});
      final container = makeContainer();

      await checkOf(container).checkStale();
      await flush();

      expect(covers.fetched, [_bnf109]);
      final op = shelf.series.firstWhere((s) => s.id == 'op');
      expect(op.next!.coverUrl, _bnf109);
      expect(op.next!.status, ReleaseStatus.announced);
    });

    test('without a BnF cover, Decitre gives it by ISBN', () async {
      bnf = RecordingBnfCatalog({
        ('One Piece', 109): [
          _record(
            'One Piece',
            109,
            date: '2026-12-03',
            isbn: '9782344000109',
            cover: _bnf109,
          ),
        ],
      });
      covers = RecordingCoverStore(answers: {_decitre109: true});
      final container = makeContainer();

      await checkOf(container).checkStale();
      await flush();

      expect(covers.fetched, [_bnf109, _decitre109]);
      final op = shelf.series.firstWhere((s) => s.id == 'op');
      expect(op.next!.coverUrl, _decitre109);
    });

    test('a released volume without a cover is checked once more for it, '
        'and waits when the cover could not be checked', () async {
      final day = nextCoversSince.add(const Duration(hours: 9));
      shelf = RecordingBookshelfRepository(
        series: [
          _series(
            'op',
            'One Piece',
            next: NextVolumeInfo(
              number: 109,
              status: ReleaseStatus.released,
              source: ReleaseSource.bnf,
              checkedAt: DateTime(2026, 12),
            ),
          ),
        ],
        volumes: [_volume('op', 108)],
      );
      bnf = RecordingBnfCatalog({
        ('One Piece', 109): [
          _record('One Piece', 109, isbn: '9782344000109', cover: _bnf109),
        ],
      });
      // Le réseau tombe : rien n'est écrit, la série reste due.
      covers = RecordingCoverStore(answers: {_bnf109: null});
      final offline = makeContainer(now: day);

      await checkOf(offline).checkStale();
      await flush();

      expect(bnf.asked, [('One Piece', 109)]);
      expect(shelf.series.single.next!.checkedAt, DateTime(2026, 12));

      // Il revient : la couverture est gardée, et plus rien n'est dû.
      covers = RecordingCoverStore(answers: {_bnf109: true});
      final online = makeContainer(now: day);
      await checkOf(online).checkStale();
      await flush();

      expect(
        shelf.series.single.next,
        NextVolumeInfo(
          number: 109,
          status: ReleaseStatus.released,
          source: ReleaseSource.bnf,
          checkedAt: day,
          coverUrl: _bnf109,
        ),
      );
      await checkOf(makeContainer(now: day)).checkStale();
      expect(bnf.asked, hasLength(2));
    });

    test('a past Google date without a cover is checked once more, '
        'not at every opening', () async {
      final day = nextCoversSince.add(const Duration(hours: 9));
      shelf = RecordingBookshelfRepository(
        series: [
          _series(
            'op',
            'One Piece',
            next: NextVolumeInfo(
              number: 109,
              status: ReleaseStatus.announced,
              date: const ReleaseDate(year: 2026, month: 11, day: 20),
              source: ReleaseSource.googleBooks,
              checkedAt: DateTime(2026, 12),
            ),
          ),
        ],
        volumes: [_volume('op', 108)],
      );
      // La BnF n'en a aucune notice.
      bnf = RecordingBnfCatalog();

      await checkOf(makeContainer(now: day)).checkStale();
      await flush();

      expect(shelf.series.single.next!.checkedAt, day);
      await checkOf(makeContainer(now: day)).checkStale();
      expect(bnf.asked, [('One Piece', 109)]);
    });

    test('news is written even when its cover could not be checked', () async {
      bnf = RecordingBnfCatalog({
        ('One Piece', 109): [_record('One Piece', 109, cover: _bnf109)],
      });
      covers = RecordingCoverStore(answers: {_bnf109: null});
      final container = makeContainer();

      await checkOf(container).checkStale();
      await flush();

      final op = shelf.series.firstWhere((s) => s.id == 'op');
      expect(op.next!.status, ReleaseStatus.released);
      expect(op.next!.coverUrl, isNull);
    });

    test('a network failure stops the pass and writes nothing', () async {
      bnf.failure = BookFailure.network;
      final container = makeContainer();

      await checkOf(container).checkStale();
      await flush();

      expect(bnf.asked, hasLength(1));
      expect(shelf.series.every((s) => s.next == null), isTrue);
      expect(container.read(releaseCheckProvider), const AsyncData<void>(null));
    });

    test(
      'a series is checked once per session, even if its write fails',
      () async {
        shelf = RecordingBookshelfRepository(
          series: [_series('op', 'One Piece')],
          volumes: [_volume('op', 108)],
          failure: ShelfFailure.denied,
        );
        final container = makeContainer();

        await checkOf(container).checkStale();
        await flush();
        await checkOf(container).checkStale();

        expect(bnf.asked, [('One Piece', 109)]);
        // Un refus en silence : personne n'a rien demandé.
        expect(
          container.read(releaseCheckProvider),
          const AsyncData<void>(null),
        );
      },
    );

    test('writes nothing over what changed during the search', () async {
      final gate = Completer<void>();
      bnf.gate = gate.future;
      final container = makeContainer();

      final pass = checkOf(container).checkStale();
      await flush();
      // L'utilisateur saisit une date pendant la recherche.
      final entered = NextVolumeInfo(
        number: 109,
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2027, month: 2),
        source: ReleaseSource.user,
        checkedAt: _now,
      );
      await shelf.setNextVolume('u1', 'op', entered);
      await flush();
      gate.complete();
      await pass;
      await flush();

      expect(shelf.series.firstWhere((s) => s.id == 'op').next, entered);
      // L'autre série, inchangée, est bien écrite.
      expect(shelf.series.firstWhere((s) => s.id == 'bl').next, isNotNull);
    });

    test('waiting for Google: a date entered meanwhile stays', () async {
      final gate = Completer<void>();
      google = RecordingGoogleBooksCatalog({
        ('Blue Lock', 36): [
          const BookMetadata(
            title: 'Blue Lock - Tome 36',
            authors: [],
            publishedDate: '2026-12-15',
          ),
        ],
      })..gate = gate.future;
      final container = makeContainer();

      final pass = checkOf(container).checkStale();
      await flush();
      final entered = NextVolumeInfo(
        number: 36,
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2027, month: 1),
        source: ReleaseSource.user,
        checkedAt: _now,
      );
      await shelf.setNextVolume('u1', 'bl', entered);
      await flush();
      gate.complete();
      await pass;
      await flush();

      expect(google.asked, [('Blue Lock', 36)]);
      expect(shelf.series.firstWhere((s) => s.id == 'bl').next, entered);
    });

    test(
      'waiting for Google: another account signed in, nothing written',
      () async {
        final gate = Completer<void>();
        google.gate = gate.future;
        final container = makeContainer(
          session: currentUidProvider.overrideWith(
            (ref) => ref.watch(_uidProvider),
          ),
        );

        final pass = checkOf(container).checkStale();
        await flush();
        await flush();
        expect(google.asked, [('Blue Lock', 36)]);
        container.read(_uidProvider.notifier).set('u2');
        gate.complete();
        await pass;
        await flush();

        // One Piece, écrit avant le changement de compte, reste ; rien après.
        expect(shelf.series.firstWhere((s) => s.id == 'bl').next, isNull);
      },
    );

    test('another account signed in meanwhile: nothing written', () async {
      final gate = Completer<void>();
      bnf.gate = gate.future;
      final container = makeContainer(
        session: currentUidProvider.overrideWith(
          (ref) => ref.watch(_uidProvider),
        ),
      );

      final pass = checkOf(container).checkStale();
      await flush();
      container.read(_uidProvider.notifier).set('u2');
      gate.complete();
      await pass;
      await flush();

      expect(shelf.series.every((s) => s.next == null), isTrue);
    });

    test('one pass at a time', () async {
      final gate = Completer<void>();
      bnf.gate = gate.future;
      final container = makeContainer();

      final first = checkOf(container).checkStale();
      await flush();
      await checkOf(container).checkStale();
      gate.complete();
      await first;

      expect(bnf.asked, hasLength(2));
    });

    test('a volume bought moves the next number: it is searched at once, '
        'and its own write starts nothing more', () async {
      final container = makeContainer();
      await checkOf(container).checkStale();
      await flush();
      expect(bnf.asked, hasLength(2));

      await shelf.saveScannedVolume('u1', _volume('op', 109));
      await flush();
      await flush();

      expect(bnf.asked.where((q) => q == ('One Piece', 110)), hasLength(1));
      expect(bnf.asked, hasLength(3));
      expect(shelf.series.firstWhere((s) => s.id == 'op').next!.number, 110);
    });

    test(
      'a change during a running pass yields exactly one more pass',
      () async {
        final gate = Completer<void>();
        bnf.gate = gate.future;
        final container = makeContainer();

        final pass = checkOf(container).checkStale();
        await flush();
        await flush();
        await shelf.saveScannedVolume('u1', _volume('op', 109));
        await flush();
        gate.complete();
        await pass;
        await flush();
        await flush();

        expect(bnf.asked.where((q) => q == ('One Piece', 110)), hasLength(1));
        expect(bnf.asked, hasLength(3));
      },
    );

    test('offline: a moved number writes nothing and does not loop', () async {
      bnf.failure = BookFailure.network;
      final container = makeContainer();
      await checkOf(container).checkStale();
      await flush();
      expect(bnf.asked, hasLength(1));

      await shelf.saveScannedVolume('u1', _volume('op', 109));
      await flush();
      await flush();

      expect(bnf.asked, hasLength(2));
      expect(shelf.series.every((s) => s.next == null), isTrue);
    });

    test('signed out, nothing is asked', () async {
      final container = makeContainer(uid: null);

      await checkOf(container).checkStale();

      expect(bnf.asked, isEmpty);
    });

    /// One Piece renommée : son nom ne dit rien aux catalogues, l'ancien si.
    Series renamed() => const Series(
      id: 'op',
      name: 'Mon One Piece',
      keys: ['one piece', 'mon one piece'],
      complete: false,
    );

    test('a renamed series is searched under its former name', () async {
      shelf = RecordingBookshelfRepository(
        series: [renamed()],
        volumes: [_volume('op', 108)],
      );
      bnf = RecordingBnfCatalog({
        ('one piece', 109): [_record('One Piece', 109, date: '2026-12-03')],
      });
      final container = makeContainer();

      await checkOf(container).checkStale();
      await flush();

      expect(bnf.asked, [('Mon One Piece', 109), ('one piece', 109)]);
      expect(
        shelf.series.single.next?.date,
        const ReleaseDate(year: 2026, month: 12, day: 3),
      );
    });

    test('Google too is asked under the former name', () async {
      shelf = RecordingBookshelfRepository(
        series: [renamed()],
        volumes: [_volume('op', 108)],
      );
      bnf = RecordingBnfCatalog();
      google = RecordingGoogleBooksCatalog({
        ('one piece', 109): [_record('One Piece', 109, date: '2026-12-20')],
      });
      final container = makeContainer();

      await checkOf(container).checkStale();
      await flush();

      expect(google.asked, [('Mon One Piece', 109), ('one piece', 109)]);
      expect(shelf.series.single.next?.source, ReleaseSource.googleBooks);
      expect(
        shelf.series.single.next?.date,
        const ReleaseDate(year: 2026, month: 12, day: 20),
      );
    });

    test('a series never renamed: one request per catalogue', () async {
      // Le tome 109 n'est décrit nulle part : rien sous un autre nom.
      shelf = RecordingBookshelfRepository(
        series: [_series('op', 'One Piece')],
        volumes: [_volume('op', 108)],
      );
      bnf = RecordingBnfCatalog();
      final container = makeContainer();

      await checkOf(container).checkStale();

      expect(bnf.asked, [('One Piece', 109)]);
      expect(google.asked, [('One Piece', 109)]);
    });

    test('the BnF failing under the former name stops the pass', () async {
      final known = NextVolumeInfo(
        number: 109,
        status: ReleaseStatus.unknown,
        source: ReleaseSource.bnf,
        checkedAt: DateTime(2026, 11),
      );
      shelf = RecordingBookshelfRepository(
        series: [
          Series(
            id: 'op',
            name: 'Mon One Piece',
            keys: const ['one piece', 'mon one piece'],
            complete: false,
            next: known,
          ),
          // Vérifiée après One Piece : elle vient ensuite dans la passe.
          _series(
            'bl',
            'Blue Lock',
            next: NextVolumeInfo(
              number: 36,
              status: ReleaseStatus.unknown,
              source: ReleaseSource.bnf,
              checkedAt: DateTime(2026, 11, 2),
            ),
          ),
        ],
        volumes: [_volume('op', 108), _volume('bl', 35)],
      );
      bnf = RecordingBnfCatalog()
        ..failuresByName = {'one piece': BookFailure.network};
      final container = makeContainer();

      await checkOf(container).checkStale();
      await flush();

      expect(bnf.asked, [('Mon One Piece', 109), ('one piece', 109)]);
      expect(shelf.series.first.next, known);
    });

    test('Google over quota under the former name: nothing undated written, '
        'Google not asked again in the pass', () async {
      shelf = RecordingBookshelfRepository(
        series: [renamed(), _series('bl', 'Blue Lock')],
        volumes: [_volume('op', 108), _volume('bl', 35)],
      );
      bnf = RecordingBnfCatalog();
      google = RecordingGoogleBooksCatalog()
        ..failuresByName = {'one piece': BookFailure.quotaExceeded};
      final container = makeContainer();

      await checkOf(container).checkStale();
      await flush();

      expect(google.asked, [('Mon One Piece', 109), ('one piece', 109)]);
      expect(shelf.series.firstWhere((s) => s.id == 'op').next, isNull);
    });
  });

  group('editions', () {
    test(
      'a named edition is searched with its name, at the BnF only',
      () async {
        shelf = RecordingBookshelfRepository(
          series: [
            Series(
              id: 'ads',
              name: 'Atelier des Sorcières : Edition Grimoire',
              keys: const [
                'l atelier des sorciers',
                'atelier des sorcieres edition grimoire',
              ],
              complete: false,
              edition: SeriesEdition(
                name: 'grimoire',
                isbn: 'i',
                since: DateTime(2026, 11),
              ),
            ),
          ],
          volumes: [_volume('ads', 6)],
        );
        final standard = _record("L'Atelier des Sorciers", 7, date: '2020');
        const grimoire = BookMetadata(
          title: "L'Atelier des Sorciers",
          authors: [],
          seriesTitle: "L'Atelier des Sorciers",
          seriesNumber: 7,
          publishedDate: '2026-12-10',
          edition: 'grimoire',
        );
        bnf = RecordingBnfCatalog({
          ('atelier des sorcieres grimoire', 7): [standard],
          ('l atelier des sorciers grimoire', 7): [standard, grimoire],
        });
        final container = makeContainer();

        await checkOf(container).checkStale();
        await flush();

        expect(bnf.asked, [
          ('atelier des sorcieres grimoire', 7),
          ('l atelier des sorciers grimoire', 7),
        ]);
        expect(google.asked, isEmpty);
        expect(
          shelf.series.single.next?.date,
          const ReleaseDate(year: 2026, month: 12, day: 10),
        );
      },
    );
  });

  group('checkSeries', () {
    test('checks one series now, due or not', () async {
      shelf = RecordingBookshelfRepository(
        series: [
          _series(
            'op',
            'One Piece',
            next: NextVolumeInfo(
              number: 109,
              status: ReleaseStatus.unknown,
              source: ReleaseSource.bnf,
              checkedAt: DateTime(2026, 11, 10),
            ),
          ),
        ],
        volumes: [_volume('op', 108)],
      );
      final container = makeContainer();
      await container.read(releaseCheckProvider.future);
      final states = <AsyncValue<void>>[];
      container.listen(releaseCheckProvider, (_, next) => states.add(next));

      await checkOf(container).checkSeries('op');
      await flush();

      expect(bnf.asked, [('One Piece', 109)]);
      expect(shelf.series.single.next!.status, ReleaseStatus.announced);
      expect(states, [isA<AsyncLoading<void>>(), const AsyncData<void>(null)]);
    });

    test('a renamed series is checked under its former name', () async {
      shelf = RecordingBookshelfRepository(
        series: [
          const Series(
            id: 'op',
            name: 'Mon One Piece',
            keys: ['one piece', 'mon one piece'],
            complete: false,
          ),
        ],
        volumes: [_volume('op', 108)],
      );
      bnf = RecordingBnfCatalog({
        ('one piece', 109): [_record('One Piece', 109, date: '2026-12-03')],
      });
      final container = makeContainer();
      await container.read(releaseCheckProvider.future);

      await checkOf(container).checkSeries('op');
      await flush();

      expect(bnf.asked, [('Mon One Piece', 109), ('one piece', 109)]);
      expect(shelf.series.single.next!.status, ReleaseStatus.announced);
    });

    test('a cover not checked keeps the one more check due', () async {
      final known = NextVolumeInfo(
        number: 109,
        status: ReleaseStatus.released,
        source: ReleaseSource.bnf,
        checkedAt: DateTime(2026, 12),
      );
      shelf = RecordingBookshelfRepository(
        series: [_series('op', 'One Piece', next: known)],
        volumes: [_volume('op', 108)],
      );
      bnf = RecordingBnfCatalog({
        ('One Piece', 109): [_record('One Piece', 109, cover: _bnf109)],
      });
      covers = RecordingCoverStore(answers: {_bnf109: null});
      final container = makeContainer(
        now: nextCoversSince.add(const Duration(hours: 9)),
      );
      await container.read(releaseCheckProvider.future);

      await checkOf(container).checkSeries('op');
      await flush();

      expect(shelf.series.single.next, known);
      expect(container.read(releaseCheckProvider), const AsyncData<void>(null));
    });

    test('keeps the cover found, even when nothing else changed', () async {
      final entered = NextVolumeInfo(
        number: 109,
        status: ReleaseStatus.announced,
        date: const ReleaseDate(year: 2026, month: 12),
        source: ReleaseSource.user,
        checkedAt: DateTime(2026, 11, 10),
      );
      shelf = RecordingBookshelfRepository(
        series: [_series('op', 'One Piece', next: entered)],
        volumes: [_volume('op', 108)],
      );
      // Une notice sans date : la date saisie reste.
      bnf = RecordingBnfCatalog({
        ('One Piece', 109): [_record('One Piece', 109, cover: _bnf109)],
      });
      covers = RecordingCoverStore(answers: {_bnf109: true});
      final container = makeContainer();
      await container.read(releaseCheckProvider.future);

      await checkOf(container).checkSeries('op');
      await flush();

      final next = shelf.series.single.next!;
      expect(next.source, ReleaseSource.user);
      expect(next.date, const ReleaseDate(year: 2026, month: 12));
      expect(next.coverUrl, _bnf109);
    });

    test('another account signed in meanwhile: nothing published', () async {
      final gate = Completer<void>();
      bnf.gate = gate.future;
      final container = makeContainer(
        session: currentUidProvider.overrideWith(
          (ref) => ref.watch(_uidProvider),
        ),
      );
      await container.read(releaseCheckProvider.future);

      final check = checkOf(container).checkSeries('op');
      await flush();
      container.read(_uidProvider.notifier).set('u2');
      gate.complete();
      await check;
      await flush();

      expect(shelf.series.every((s) => s.next == null), isTrue);
      expect(container.read(releaseCheckProvider).hasError, isFalse);
    });

    test('a Google failure is not published: the BnF answered', () async {
      google.failure = BookFailure.network;
      final container = makeContainer();
      await container.read(releaseCheckProvider.future);

      await checkOf(container).checkSeries('bl');
      await flush();

      expect(google.asked, [('Blue Lock', 36)]);
      expect(
        shelf.series.firstWhere((s) => s.id == 'bl').next!.status,
        ReleaseStatus.unknown,
      );
      expect(container.read(releaseCheckProvider), const AsyncData<void>(null));
    });

    test(
      'waiting for Google: another account signed in, nothing published',
      () async {
        final gate = Completer<void>();
        google.gate = gate.future;
        final container = makeContainer(
          session: currentUidProvider.overrideWith(
            (ref) => ref.watch(_uidProvider),
          ),
        );
        await container.read(releaseCheckProvider.future);

        final check = checkOf(container).checkSeries('bl');
        await flush();
        expect(google.asked, [('Blue Lock', 36)]);
        container.read(_uidProvider.notifier).set('u2');
        gate.complete();
        await check;
        await flush();

        expect(shelf.series.firstWhere((s) => s.id == 'bl').next, isNull);
        expect(container.read(releaseCheckProvider).hasError, isFalse);
      },
    );

    test('publishes a catalog failure', () async {
      bnf.failure = BookFailure.network;
      final container = makeContainer();
      await container.read(releaseCheckProvider.future);

      await checkOf(container).checkSeries('op');

      expect(container.read(releaseCheckProvider).error, BookFailure.network);
    });

    test('publishes a refused write', () async {
      shelf = RecordingBookshelfRepository(
        series: [_series('op', 'One Piece')],
        volumes: [_volume('op', 108)],
        failure: ShelfFailure.denied,
      );
      final container = makeContainer();
      await container.read(releaseCheckProvider.future);

      await checkOf(container).checkSeries('op');
      await flush();

      expect(container.read(releaseCheckProvider).error, ShelfFailure.denied);
    });

    test('an unknown or closed series asks nothing', () async {
      shelf = RecordingBookshelfRepository(
        series: [
          const Series(
            id: 'done',
            name: 'Done',
            keys: ['done'],
            complete: true,
          ),
        ],
      );
      final container = makeContainer();
      await container.read(releaseCheckProvider.future);

      await checkOf(container).checkSeries('done');
      await checkOf(container).checkSeries('nope');

      expect(bnf.asked, isEmpty);
    });
  });
}

/// Compte connecté, changé par le test.
class _Uid extends Notifier<String?> {
  @override
  String? build() => 'u1';

  void set(String? uid) => state = uid;
}

final _uidProvider = NotifierProvider<_Uid, String?>(_Uid.new);
