import 'package:an_ki/features/books/data/bnf_catalog.dart';
import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:an_ki/features/books/data/google_books_catalog.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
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

/// Cache des couvertures qui répond, à chaque vérification, ce que [answers]
/// dit de l'adresse, sinon [answer].
class _Covers extends Fake implements CoverStore {
  _Covers([this.answer = false, this.answers = const {}]);

  final bool? answer;
  final Map<String, bool?> answers;
  final fetched = <String>[];
  final checked = <String>[];

  bool? _answerFor(String url) =>
      answers.containsKey(url) ? answers[url] : answer;

  @override
  Future<bool?> fetch(String url) async {
    fetched.add(url);
    return _answerFor(url);
  }

  @override
  Future<bool?> exists(String url) async {
    checked.add(url);
    return _answerFor(url);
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
        coverStoreProvider.overrideWithValue(covers ?? _Covers()),
      ],
    );
    return container.read(volumeLookupProvider);
  }

  test('merges both catalogues, the BnF first', () async {
    final found = await lookupWith(
      bnf: _Bnf(metadata: _bnfRecord),
      google: _Google(metadata: _googleRecord),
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
      final covers = _Covers(true);

      final found = await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(metadata: _googleRecord),
        covers: covers,
      ).lookUp(_isbn);

      expect(found?.metadata.imageUrl, _bnfCover);
      expect(found?.settled, isTrue);
      expect(covers.fetched, [_bnfCover]);
      expect(covers.checked, isEmpty);
    });

    test("without a BnF cover, Decitre's wins over Google's", () async {
      // Tokyo Ghoul 6 : une notice BnF sans couverture, une vignette Google
      // absente ou floue ; Decitre a la couverture française.
      final covers = _Covers(false, {_decitreCover: true});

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
      final covers = _Covers(false, {_decitreCover: true});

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

    test('without a BnF nor a Decitre cover, Google keeps its own', () async {
      final found = await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(metadata: _googleRecord),
        covers: _Covers(),
      ).lookUp(_isbn);

      expect(found?.metadata.imageUrl, 'https://img/108.jpg');
      expect(found?.settled, isTrue);
    });

    test('a catch-up only checks the covers, in order', () async {
      final bnfFound = _Covers(true);
      final decitreFound = _Covers(false, {_decitreCover: true});

      final fromBnf = await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(),
        covers: bnfFound,
      ).lookUp(_isbn, download: false);
      final fromDecitre = await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(),
        covers: decitreFound,
      ).lookUp(_isbn, download: false);

      expect(fromBnf?.metadata.imageUrl, _bnfCover);
      expect(bnfFound.checked, [_bnfCover]);
      expect(bnfFound.fetched, isEmpty);
      expect(fromDecitre?.metadata.imageUrl, _decitreCover);
      expect(decitreFound.checked, [_bnfCover, _decitreCover]);
      expect(decitreFound.fetched, isEmpty);
    });

    test('a BnF cover not checked does not hold back Decitre', () async {
      final found = await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(metadata: _googleRecord),
        covers: _Covers(null, {_decitreCover: true}),
      ).lookUp(_isbn);

      expect(found?.metadata.imageUrl, _decitreCover);
      expect(found?.settled, isTrue);
    });

    test('a cover not checked or a catalogue failing: not settled', () async {
      final unchecked = await lookupWith(
        bnf: _Bnf(metadata: withCover),
        google: _Google(metadata: _googleRecord),
        covers: _Covers(null),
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

      expect(unchecked?.metadata.imageUrl, 'https://img/108.jpg');
      expect(unchecked?.settled, isFalse);
      expect(googleDown?.settled, isFalse);
      expect(bnfDown?.metadata.title, 'One Piece - Tome 108');
      expect(bnfDown?.settled, isFalse);
    });

    test('no BnF candidate: only Decitre is asked', () async {
      final covers = _Covers();

      final found = await lookupWith(
        bnf: _Bnf(metadata: _bnfRecord),
        google: _Google(metadata: _googleRecord),
        covers: covers,
      ).lookUp(_isbn);

      expect(found?.metadata.imageUrl, 'https://img/108.jpg');
      expect(found?.settled, isTrue);
      expect(covers.fetched, [_decitreCover]);
      expect(covers.checked, isEmpty);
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
      ).findByNumber('One Piece', keys, 3, publisher: 'Glénat');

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
      ).findByNumber('One Piece', keys, 3);

      expect(found, (record: kana, settled: true));
    });

    test('known nowhere: settled without a record', () async {
      final found = await lookupWith(
        bnf: RecordingBnfCatalog(),
        google: RecordingGoogleBooksCatalog(),
      ).findByNumber('One Piece', keys, 3);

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
        ).findByNumber('One Piece', keys, 3),
        (record: null, settled: false),
      );
      expect(
        await lookupWith(
          bnf: RecordingBnfCatalog(),
          google: unused,
        ).findByNumber('One Piece', keys, 3, askGoogle: false),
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
        ).findByNumber('One Piece', keys, 3),
        throwsA(BookFailure.network),
      );
    });
  });
}
