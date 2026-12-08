import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bnf_catalog.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/providers/series_edition.dart';
import 'package:an_ki/features/books/providers/shelf_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

final _now = DateTime(2026, 12, 8, 9);
final _before = DateTime(2026, 11);

Series _series(String id, String name, {SeriesEdition? edition}) => Series(
  id: id,
  name: name,
  keys: [name.toLowerCase()],
  complete: false,
  edition: edition,
);

Volume _volume(String seriesId, int number, {String? isbn}) => Volume(
  id: '$seriesId-$number',
  seriesId: seriesId,
  number: number,
  isbn: isbn,
  title: 'T$number',
  authors: const [],
  lookup: LookupState.found,
  addedAt: DateTime(2026),
);

BookMetadata _record({String? edition}) => BookMetadata(
  title: "L'Atelier des Sorciers",
  authors: const [],
  edition: edition,
);

void main() {
  late RecordingBookshelfRepository shelf;
  late RecordingBnfCatalog bnf;

  ProviderContainer makeContainer({String? uid = 'u1', Override? session}) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(shelf),
        bnfCatalogProvider.overrideWithValue(bnf),
        session ?? currentUidProvider.overrideWithValue(uid),
        clockProvider.overrideWithValue(() => _now),
      ],
    );
    container.listen(seriesEditionCheckProvider, (_, _) {});
    return container;
  }

  SeriesEditionCheck checkOf(ProviderContainer container) =>
      container.read(seriesEditionCheckProvider.notifier);

  /// Laisse partir les écritures non attendues.
  Future<void> flush() => Future<void>.delayed(Duration.zero);

  SeriesEdition? editionOf(String id) =>
      shelf.series.singleWhere((s) => s.id == id).edition;

  setUp(() {
    shelf = RecordingBookshelfRepository(
      series: [_series('ads', "L'Atelier des Sorciers")],
      volumes: [
        _volume('ads', 1, isbn: 'isbn-1'),
        _volume('ads', 2, isbn: 'isbn-2'),
        _volume('ads', 3),
      ],
    );
    bnf = RecordingBnfCatalog(const {}, {
      'isbn-2': _record(edition: 'grimoire'),
    });
  });

  test('reads the record of the highest volume with an ISBN and keeps its '
      'edition', () async {
    final container = makeContainer();

    await checkOf(container).checkEditions();
    await flush();

    expect(bnf.askedIsbns, ['isbn-2']);
    expect(
      editionOf('ads'),
      SeriesEdition(name: 'grimoire', isbn: 'isbn-2', since: _now),
    );
  });

  test('a series whose edition was read on that volume is not asked '
      'again', () async {
    final read = SeriesEdition(
      name: 'grimoire',
      isbn: 'isbn-2',
      since: _before,
    );
    shelf = RecordingBookshelfRepository(
      series: [_series('ads', "L'Atelier des Sorciers", edition: read)],
      volumes: [_volume('ads', 2, isbn: 'isbn-2')],
    );
    final container = makeContainer();

    await checkOf(container).checkEditions();

    expect(bnf.askedIsbns, isEmpty);
    expect(editionOf('ads'), read);
  });

  test('a higher volume of the same edition keeps the date the edition was '
      'first read', () async {
    shelf = RecordingBookshelfRepository(
      series: [
        _series(
          'ads',
          "L'Atelier des Sorciers",
          edition: SeriesEdition(
            name: 'grimoire',
            isbn: 'isbn-1',
            since: _before,
          ),
        ),
      ],
      volumes: [
        _volume('ads', 1, isbn: 'isbn-1'),
        _volume('ads', 2, isbn: 'isbn-2'),
      ],
    );
    final container = makeContainer();

    await checkOf(container).checkEditions();
    await flush();

    expect(
      editionOf('ads'),
      SeriesEdition(name: 'grimoire', isbn: 'isbn-2', since: _before),
    );
  });

  test('without a record, the edition read before stays', () async {
    shelf = RecordingBookshelfRepository(
      series: [
        _series(
          'ads',
          "L'Atelier des Sorciers",
          edition: SeriesEdition(
            name: 'grimoire',
            isbn: 'isbn-1',
            since: _before,
          ),
        ),
      ],
      volumes: [
        _volume('ads', 1, isbn: 'isbn-1'),
        _volume('ads', 2, isbn: 'isbn-9'),
      ],
    );
    final container = makeContainer();

    await checkOf(container).checkEditions();
    await flush();

    expect(bnf.askedIsbns, ['isbn-9']);
    expect(
      editionOf('ads'),
      SeriesEdition(name: 'grimoire', isbn: 'isbn-9', since: _before),
    );
  });

  test('no record and no edition read: unknown, nothing set aside, not read '
      'again before a higher volume', () async {
    bnf = RecordingBnfCatalog();
    final container = makeContainer();

    await checkOf(container).checkEditions();
    await flush();

    expect(
      editionOf('ads'),
      SeriesEdition(isbn: 'isbn-2', since: _now, unknown: true),
    );

    final next = makeContainer();
    await checkOf(next).checkEditions();
    expect(bnf.askedIsbns, ['isbn-2']);
  });

  test(
    'a failure after a write still waits for the shelf to show it',
    () async {
      shelf = RecordingBookshelfRepository(
        series: [
          _series('ads', "L'Atelier des Sorciers"),
          _series('op', 'One Piece'),
        ],
        volumes: [
          _volume('ads', 2, isbn: 'isbn-2'),
          _volume('op', 1, isbn: 'isbn-op'),
        ],
      );
      final failing = _FailingAfter(bnf, 'isbn-op');
      final container = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          bookshelfRepositoryProvider.overrideWithValue(shelf),
          bnfCatalogProvider.overrideWithValue(failing),
          currentUidProvider.overrideWithValue('u1'),
          clockProvider.overrideWithValue(() => _now),
        ],
      );
      container.listen(seriesEditionCheckProvider, (_, _) {});

      await container.read(seriesEditionCheckProvider.notifier).checkEditions();

      // Rendue la main, l'étagère montre déjà l'édition écrite.
      final shown = container
          .read(bookSeriesProvider)
          .value!
          .singleWhere((s) => s.id == 'ads');
      expect(shown.edition?.name, 'grimoire');
    },
  );

  test('a series merged away during the reading: nothing written', () async {
    final gate = Completer<void>();
    bnf.gate = gate.future;
    final container = makeContainer();

    final pass = checkOf(container).checkEditions();
    await flush();
    await shelf.deleteSeries('u1', 'ads');
    await flush();
    gate.complete();
    await pass;
    await flush();

    expect(shelf.series, isEmpty);
  });

  test('a catalogue failure stops the pass, the next one asks again', () async {
    shelf = RecordingBookshelfRepository(
      series: [
        _series('ads', "L'Atelier des Sorciers"),
        _series('op', 'One Piece'),
      ],
      volumes: [
        _volume('ads', 2, isbn: 'isbn-2'),
        _volume('op', 1, isbn: 'isbn-op'),
      ],
    );
    bnf.failure = BookFailure.network;
    final container = makeContainer();

    await checkOf(container).checkEditions();
    await flush();

    expect(bnf.askedIsbns, hasLength(1));
    expect(shelf.series.map((s) => s.edition), [isNull, isNull]);

    bnf.failure = null;
    await checkOf(container).checkEditions();
    await flush();
    expect(shelf.series.map((s) => s.edition), everyElement(isNotNull));
  });

  test('one pass at a time', () async {
    final gate = Completer<void>();
    bnf.gate = gate.future;
    final container = makeContainer();

    final first = checkOf(container).checkEditions();
    await flush();
    await checkOf(container).checkEditions();
    gate.complete();
    await first;

    expect(bnf.askedIsbns, ['isbn-2']);
  });

  test('a volume added during the reading: nothing written on the old '
      'source', () async {
    final gate = Completer<void>();
    bnf.gate = gate.future;
    final container = makeContainer();

    final pass = checkOf(container).checkEditions();
    await flush();
    await shelf.saveScannedVolume('u1', _volume('ads', 4, isbn: 'isbn-4'));
    await flush();
    gate.complete();
    await pass;
    await flush();

    expect(editionOf('ads'), isNull);
  });

  test('another account signed in meanwhile: nothing written', () async {
    final gate = Completer<void>();
    bnf.gate = gate.future;
    final container = makeContainer(
      session: currentUidProvider.overrideWith(
        (ref) => ref.watch(_uidProvider),
      ),
    );

    final pass = checkOf(container).checkEditions();
    await flush();
    container.read(_uidProvider.notifier).set('u2');
    gate.complete();
    await pass;
    await flush();

    expect(editionOf('ads'), isNull);
  });

  test('signed out, nothing is asked', () async {
    final container = makeContainer(uid: null);

    await checkOf(container).checkEditions();

    expect(bnf.askedIsbns, isEmpty);
  });

  test('a refused write is quiet, and not read again in the session', () async {
    shelf = RecordingBookshelfRepository(
      series: [_series('ads', "L'Atelier des Sorciers")],
      volumes: [_volume('ads', 2, isbn: 'isbn-2')],
      failure: Exception('denied'),
    );
    final container = makeContainer();

    await checkOf(container).checkEditions();
    await flush();
    await checkOf(container).checkEditions();
    await flush();

    expect(bnf.askedIsbns, ['isbn-2']);
  });
}

/// Catalogue BnF qui répond comme [inner], sauf pour [failing] : en échec.
class _FailingAfter extends Fake implements BnfCatalog {
  _FailingAfter(this.inner, this.failing);

  final RecordingBnfCatalog inner;
  final String failing;

  @override
  Future<BookMetadata?> fetchByIsbn(String isbn) {
    if (isbn == failing) throw BookFailure.network;
    return inner.fetchByIsbn(isbn);
  }
}

class _Uid extends Notifier<String?> {
  @override
  String? build() => 'u1';

  void set(String? uid) => state = uid;
}

final _uidProvider = NotifierProvider<_Uid, String?>(_Uid.new);
