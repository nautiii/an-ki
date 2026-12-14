import 'package:an_ki/features/books/domain/cover_status.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:flutter_test/flutter_test.dart';

Volume _volume({
  String? isbn = '9791043306358',
  LookupState lookup = LookupState.found,
  String? imageUrl,
  DateTime? checkedAt,
}) => Volume(
  id: 'v',
  isbn: isbn,
  seriesId: 's',
  number: 3,
  title: 'Gachiakuta',
  authors: const [],
  imageUrl: imageUrl,
  publishedDate: '2026-05-20',
  lookup: lookup,
  addedAt: DateTime(2026, 12),
  coverCheckedAt: checkedAt,
);

void main() {
  test('a volume with a cover has no placeholder', () {
    expect(coverStatusOf(_volume(imageUrl: 'https://img/a.jpg')), isNull);
  });

  test('pending, or scanned and never checked to the end: searching', () {
    expect(
      coverStatusOf(_volume(lookup: LookupState.pending)),
      CoverStatus.searching,
    );
    expect(coverStatusOf(_volume()), CoverStatus.searching);
  });

  test('checked without a cover: missing, even with a retry to come', () {
    expect(
      coverStatusOf(_volume(checkedAt: DateTime(2026, 12, 2))),
      CoverStatus.missing,
    );
  });

  test('unknown and never checked: the next pass asks again', () {
    expect(
      coverStatusOf(_volume(lookup: LookupState.notFound)),
      CoverStatus.searching,
    );
  });

  test('a code that is not a book ISBN is never asked again: missing', () {
    expect(coverStatusOf(_volume(isbn: '3017620422003')), CoverStatus.missing);
  });

  test('an empty image address counts as no cover', () {
    expect(coverStatusOf(_volume(imageUrl: '')), CoverStatus.searching);
  });

  test('without an ISBN, nothing will ask again: missing', () {
    expect(coverStatusOf(_volume(isbn: null)), CoverStatus.missing);
  });

  test('unknown to the catalogues: missing once checked', () {
    expect(
      coverStatusOf(
        _volume(lookup: LookupState.notFound, checkedAt: DateTime(2026, 12)),
      ),
      CoverStatus.missing,
    );
  });
}
