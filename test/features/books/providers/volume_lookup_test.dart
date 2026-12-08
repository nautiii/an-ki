import 'package:an_ki/features/books/data/bnf_catalog.dart';
import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:an_ki/features/books/data/google_books_catalog.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/providers/volume_lookup.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

const _isbn = '9782344059562';

/// Catalogue qui répond [metadata] ou lève [failure].
class _Bnf extends Fake implements BnfCatalog {
  _Bnf({this.metadata, this.failure});

  final BookMetadata? metadata;
  final BookFailure? failure;

  @override
  Future<BookMetadata?> fetchByIsbn(String isbn) async {
    if (failure case final error?) throw error;
    return metadata;
  }
}

class _Google extends Fake implements GoogleBooksCatalog {
  _Google({this.metadata, this.failure});

  final BookMetadata? metadata;
  final BookFailure? failure;

  @override
  Future<BookMetadata?> fetchByIsbn(String isbn) async {
    if (failure case final error?) throw error;
    return metadata;
  }
}

const _bnfCover = 'https://catalogue.bnf.fr/couverture?idArk=ark:/12148/cb1';
const _decitreCover =
    'https://products-images.di-static.com/image/x/$_isbn-475x500-1.jpg';

const _bnfRecord = BookMetadata(
  title: 'One Piece',
  authors: ['Eiichirō Oda'],
  seriesTitle: 'One Piece',
  seriesNumber: 108,
);
const _googleRecord = BookMetadata(
  title: 'One Piece - Tome 108',
  authors: [],
  imageUrl: 'https://img/108.jpg',
);

void main() {
  VolumeLookup lookupWith({
    required BnfCatalog bnf,
    required GoogleBooksCatalog google,
    CoverStore? covers,
  }) {
    final container = ProviderContainer.test(
      overrides: [
        bnfCatalogProvider.overrideWithValue(bnf),
        googleBooksCatalogProvider.overrideWithValue(google),
        coverStoreProvider.overrideWithValue(covers ?? RecordingCoverStore()),
      ],
    );
    return container.read(volumeLookupProvider);
  }

  test('merges both catalogues, the BnF first', () async {
    final found = await lookupWith(
      bnf: _Bnf(metadata: _bnfRecord),
      google: _Google(metadata: _googleRecord),
      covers: RecordingCoverStore(answers: {_googleRecord.imageUrl!: true}),
    ).lookUp(_isbn);

    expect(found?.isbn, _isbn);
    expect(found?.metadata.imageUrl, 'https://img/108.jpg');
    expect(found?.guess?.number, 108);
  });

  test('one source failing is ignored when the other knows the book', () async {
    final fromGoogle = await lookupWith(
      bnf: _Bnf(failure: BookFailure.unavailable),
      google: _Google(metadata: _googleRecord),
    ).lookUp(_isbn);
    final fromBnf = await lookupWith(
      bnf: _Bnf(metadata: _bnfRecord),
      google: _Google(failure: BookFailure.quotaExceeded),
    ).lookUp(_isbn);

    expect(fromGoogle?.metadata.title, 'One Piece - Tome 108');
    expect(fromBnf?.guess?.seriesName, 'One Piece');
  });

  group('cover', () {
    const withCover = BookMetadata(
      title: 'One Piece',
      authors: [],
      seriesTitle: 'One Piece',
      seriesNumber: 108,
      catalogCoverUrl: _bnfCover,
    );

    test('the BnF cover, downloaded at once, wins over Google', () async {
      final covers = RecordingCoverStore(answer: true);

      final found = await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(metadata: _googleRecord),
        covers: covers,
      ).lookUp(_isbn);

      expect(found?.metadata.imageUrl, _bnfCover);
      expect(found?.settled, isTrue);
      expect(covers.fetched, [_bnfCover]);
      // Une recherche de fond : derrière les images que l'écran attend.
      expect(covers.urgent, isEmpty);
    });

    test('a scan the screen waits for: its covers pass first', () async {
      final covers = RecordingCoverStore(answers: {_decitreCover: true});

      await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(metadata: _googleRecord),
        covers: covers,
      ).lookUp(_isbn, urgent: true);

      expect(covers.urgent, [_bnfCover, _decitreCover]);
    });

    test("without a BnF cover, Decitre's wins over Google's", () async {
      // Tokyo Ghoul 6 : une notice BnF sans couverture, une vignette Google
      // absente ou floue ; Decitre a la couverture française.
      final covers = RecordingCoverStore(answers: {_decitreCover: true});

      final found = await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(metadata: _googleRecord),
        covers: covers,
      ).lookUp(_isbn);

      expect(found?.metadata.imageUrl, _decitreCover);
      expect(found?.settled, isTrue);
      expect(covers.fetched, [_bnfCover, _decitreCover]);
    });

    test('without a BnF record, Decitre still gives the cover', () async {
      // Gachiakuta 15 : aucune notice à la BnF, Google sans couverture.
      final covers = RecordingCoverStore(answers: {_decitreCover: true});

      final found = await lookupWith(
        bnf: _Bnf(),
        google: _Google(
          metadata: const BookMetadata(
            title: 'Gachiakuta Tome 15',
            authors: [],
          ),
        ),
        covers: covers,
      ).lookUp(_isbn);

      expect(found?.metadata.imageUrl, _decitreCover);
      expect(found?.settled, isTrue);
      expect(covers.fetched, [_decitreCover]);
    });

    test('without a BnF nor a Decitre cover, Google keeps its own, '
        'downloaded', () async {
      final covers = RecordingCoverStore(
        answers: {_googleRecord.imageUrl!: true},
      );

      final found = await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(metadata: _googleRecord),
        covers: covers,
      ).lookUp(_isbn);

      expect(found?.metadata.imageUrl, _googleRecord.imageUrl);
      expect(found?.settled, isTrue);
      expect(covers.fetched, [
        _bnfCover,
        _decitreCover,
        _googleRecord.imageUrl,
      ]);
    });

    test('no cover served at all: none, never an address to download '
        'later', () async {
      final found = await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(metadata: _googleRecord),
        covers: RecordingCoverStore(),
      ).lookUp(_isbn);

      expect(found?.metadata.imageUrl, isNull);
      expect(found?.settled, isTrue);
    });

    test('a BnF cover not checked does not hold back Decitre', () async {
      final found = await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(metadata: _googleRecord),
        covers: RecordingCoverStore(
          answer: null,
          answers: {_decitreCover: true},
        ),
      ).lookUp(_isbn);

      expect(found?.metadata.imageUrl, _decitreCover);
      expect(found?.settled, isTrue);
    });

    test('a cover not checked or a catalogue failing: not settled', () async {
      final unchecked = await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(metadata: _googleRecord),
        covers: RecordingCoverStore(answer: null),
      ).lookUp(_isbn);
      final googleDown = await lookupWith(
        bnf: _Bnf(metadata: _bnfRecord),
        google: _Google(failure: BookFailure.quotaExceeded),
      ).lookUp(_isbn);
      // La BnF refuse une rafale : Google seul identifie le livre, mais sa
      // notice et sa couverture restent à demander.
      final bnfDown = await lookupWith(
        bnf: _Bnf(failure: BookFailure.unavailable),
        google: _Google(metadata: _googleRecord),
      ).lookUp(_isbn);

      expect(unchecked?.metadata.imageUrl, isNull);
      expect(unchecked?.settled, isFalse);
      expect(googleDown?.settled, isFalse);
      expect(bnfDown?.metadata.title, 'One Piece - Tome 108');
      expect(bnfDown?.settled, isFalse);
    });

    test('no BnF candidate: Decitre, then Google', () async {
      final covers = RecordingCoverStore(
        answers: {_googleRecord.imageUrl!: true},
      );

      final found = await lookupWith(
        bnf: _Bnf(metadata: _bnfRecord),
        google: _Google(metadata: _googleRecord),
        covers: covers,
      ).lookUp(_isbn);

      expect(found?.metadata.imageUrl, _googleRecord.imageUrl);
      expect(found?.settled, isTrue);
      expect(covers.fetched, [_decitreCover, _googleRecord.imageUrl]);
    });
  });

  test('unknown to both: null', () async {
    expect(
      await lookupWith(bnf: _Bnf(), google: _Google()).lookUp(_isbn),
      isNull,
    );
  });

  test('a failure without an answer is raised, the network first', () async {
    Future<Object?> failureOf(BookFailure? bnf, BookFailure? google) async {
      try {
        await lookupWith(
          bnf: _Bnf(failure: bnf),
          google: _Google(failure: google),
        ).lookUp(_isbn);
        return null;
      } on BookFailure catch (failure) {
        return failure;
      }
    }

    // Inconnu de l'une, l'autre injoignable : pas « introuvable ».
    expect(
      await failureOf(null, BookFailure.quotaExceeded),
      BookFailure.quotaExceeded,
    );
    expect(await failureOf(BookFailure.network, null), BookFailure.network);
    expect(
      await failureOf(BookFailure.unavailable, BookFailure.network),
      BookFailure.network,
    );
    expect(
      await failureOf(BookFailure.unavailable, BookFailure.quotaExceeded),
      BookFailure.quotaExceeded,
    );
    expect(
      await failureOf(BookFailure.unavailable, BookFailure.unavailable),
      BookFailure.unavailable,
    );
  });

  group('findByNumber', () {
    const keys = {'one piece'};
    const glenat = BookMetadata(
      title: 'One Piece - Tome 3',
      authors: [],
      publisher: 'Glénat',
      isbn: '9782723488525',
    );
    const kana = BookMetadata(
      title: 'One Piece - Tome 3',
      authors: [],
      publisher: 'Kana',
    );

    test('the BnF record, the usual publisher first, without Google', () async {
      final bnf = RecordingBnfCatalog({
        ('One Piece', 3): [kana, glenat],
      });
      final google = RecordingGoogleBooksCatalog();

      final found = await lookupWith(
        bnf: bnf,
        google: google,
      ).findByNumber(['One Piece'], keys, 3, publisher: 'Glénat');

      expect(found, (record: glenat, settled: true));
      expect(google.asked, isEmpty);
    });

    test('nothing at the BnF: Google, validated by the series rule', () async {
      final google = RecordingGoogleBooksCatalog({
        ('One Piece', 3): [
          const BookMetadata(title: 'One Piece - Tome 4', authors: []),
          kana,
        ],
      });

      final found = await lookupWith(
        bnf: RecordingBnfCatalog(),
        google: google,
      ).findByNumber(['One Piece'], keys, 3);

      expect(found, (record: kana, settled: true));
    });

    test('the records of another edition are set aside', () async {
      const grimoire = BookMetadata(
        title: 'One Piece - Tome 3',
        authors: [],
        publisher: 'Glénat',
        isbn: '9782344000001',
        edition: 'grimoire',
      );
      final bnf = RecordingBnfCatalog({
        ('One Piece', 3): [glenat, grimoire],
      });
      final google = RecordingGoogleBooksCatalog({
        ('One Piece', 3): [kana],
      });
      final named = SeriesEdition(
        name: 'grimoire',
        isbn: 'i',
        since: DateTime(2026),
      );

      final found = await lookupWith(
        bnf: bnf,
        google: google,
      ).findByNumber(['One Piece'], keys, 3, edition: named);
      expect(found, (record: grimoire, settled: true));

      final standard = await lookupWith(bnf: bnf, google: google).findByNumber(
        ['One Piece'],
        keys,
        3,
        edition: SeriesEdition(isbn: 'i', since: DateTime(2026)),
      );
      expect(standard, (record: glenat, settled: true));
    });

    test('a named edition missing from the BnF: settled without Google, '
        'which names no edition', () async {
      final google = RecordingGoogleBooksCatalog({
        ('One Piece', 3): [kana],
      });

      final found =
          await lookupWith(
            bnf: RecordingBnfCatalog({
              ('One Piece', 3): [glenat],
            }),
            google: google,
          ).findByNumber(
            ['One Piece'],
            keys,
            3,
            edition: SeriesEdition(
              name: 'grimoire',
              isbn: 'i',
              since: DateTime(2026),
            ),
          );

      expect(found, (record: null, settled: true));
      expect(google.asked, isEmpty);
    });

    test('nothing under the name: its former names, BnF then Google', () async {
      final bnf = RecordingBnfCatalog({
        ('one piece', 3): [glenat],
      });

      final found = await lookupWith(
        bnf: bnf,
        google: RecordingGoogleBooksCatalog(),
      ).findByNumber(['Mon One Piece', 'one piece'], keys, 3);

      expect(found, (record: glenat, settled: true));
      expect(bnf.asked, [('Mon One Piece', 3), ('one piece', 3)]);

      final google = RecordingGoogleBooksCatalog({
        ('one piece', 3): [kana],
      });
      final fromGoogle = await lookupWith(
        bnf: RecordingBnfCatalog(),
        google: google,
      ).findByNumber(['Mon One Piece', 'one piece'], keys, 3);

      expect(fromGoogle, (record: kana, settled: true));
      expect(google.asked, [('Mon One Piece', 3), ('one piece', 3)]);
    });

    test('Google failing under a former name: not settled', () async {
      final google = RecordingGoogleBooksCatalog()
        ..failuresByName = {'one piece': BookFailure.quotaExceeded};

      final found = await lookupWith(
        bnf: RecordingBnfCatalog(),
        google: google,
      ).findByNumber(['Mon One Piece', 'one piece'], keys, 3);

      // Le tome reste à chercher : Google n'a pas tout dit.
      expect(found, (record: null, settled: false));
    });

    test('the BnF failing under a former name is raised', () async {
      final bnf = RecordingBnfCatalog()
        ..failuresByName = {'one piece': BookFailure.network};

      await expectLater(
        lookupWith(
          bnf: bnf,
          google: RecordingGoogleBooksCatalog(),
        ).findByNumber(['Mon One Piece', 'one piece'], keys, 3),
        throwsA(BookFailure.network),
      );
      expect(bnf.asked, [('Mon One Piece', 3), ('one piece', 3)]);
    });

    test('a thumbnail is kept only once on the phone', () async {
      const thumbnail = 'https://img/3.jpg';
      const withThumbnail = BookMetadata(
        title: 'One Piece - Tome 3',
        authors: [],
        imageUrl: thumbnail,
      );
      Future<BookMetadata?> foundWith(bool? served) async => (await lookupWith(
        bnf: RecordingBnfCatalog(),
        google: RecordingGoogleBooksCatalog({
          ('One Piece', 3): [withThumbnail],
        }),
        covers: RecordingCoverStore(answers: {thumbnail: served}),
      ).findByNumber(['One Piece'], keys, 3)).record;

      expect((await foundWith(true))?.imageUrl, thumbnail);
      expect((await foundWith(false))?.imageUrl, isNull);
      // Réseau en échec : la notice reste, sans image (le rattrapage, par
      // ISBN, la cherchera).
      final offline = await foundWith(null);
      expect(offline?.title, 'One Piece - Tome 3');
      expect(offline?.imageUrl, isNull);
    });

    test('known nowhere: settled without a record', () async {
      final found = await lookupWith(
        bnf: RecordingBnfCatalog(),
        google: RecordingGoogleBooksCatalog(),
      ).findByNumber(['One Piece'], keys, 3);

      expect(found, (record: null, settled: true));
    });

    test('Google failing or not asked: not settled', () async {
      final down = RecordingGoogleBooksCatalog()
        ..failure = BookFailure.quotaExceeded;
      final unused = RecordingGoogleBooksCatalog();

      expect(
        await lookupWith(
          bnf: RecordingBnfCatalog(),
          google: down,
        ).findByNumber(['One Piece'], keys, 3),
        (record: null, settled: false),
      );
      expect(
        await lookupWith(
          bnf: RecordingBnfCatalog(),
          google: unused,
        ).findByNumber(['One Piece'], keys, 3, askGoogle: false),
        (record: null, settled: false),
      );
      expect(unused.asked, isEmpty);
    });

    test('a BnF failure is raised', () async {
      final bnf = RecordingBnfCatalog()..failure = BookFailure.network;

      await expectLater(
        lookupWith(
          bnf: bnf,
          google: RecordingGoogleBooksCatalog(),
        ).findByNumber(['One Piece'], keys, 3),
        throwsA(BookFailure.network),
      );
    });
  });
}
