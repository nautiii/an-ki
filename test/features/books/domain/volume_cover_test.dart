import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/domain/volume_cover.dart';
import 'package:flutter_test/flutter_test.dart';

Volume _volume(
  String id, {
  String? isbn = '9782344059562',
  String? imageUrl,
  LookupState lookup = LookupState.found,
  DateTime? coverCheckedAt,
  int day = 1,
}) => Volume(
  id: id,
  isbn: isbn,
  title: 'One Piece',
  authors: const [],
  imageUrl: imageUrl,
  lookup: lookup,
  addedAt: DateTime(2026, 11, day),
  coverCheckedAt: coverCheckedAt,
);

void main() {
  test('keeps found volumes with an ISBN, no image and no check', () {
    final due = _volume('a');

    expect(
      volumesToIllustrate([
        due,
        _volume('with-image', imageUrl: 'https://a/1.jpg'),
        _volume('no-isbn', isbn: null),
        _volume('bad-isbn', isbn: '123'),
        _volume('pending', lookup: LookupState.pending),
        _volume('not-found', lookup: LookupState.notFound),
        _volume('checked', coverCheckedAt: DateTime(2026)),
      ]),
      [due],
    );
  });

  test('an empty image address counts as no image', () {
    expect(volumesToIllustrate([_volume('a', imageUrl: '')]), hasLength(1));
  });

  test('the most recently added come first, up to the limit', () {
    final volumes = [
      for (var day = 1; day <= 12; day++) _volume('v$day', day: day),
    ];

    expect(volumesToIllustrate(volumes).map((v) => v.id), [
      for (var day = 12; day > 2; day--) 'v$day',
    ]);
    expect(volumesToIllustrate(volumes, limit: 2).map((v) => v.id), [
      'v12',
      'v11',
    ]);
    expect(volumeCoversPerOpening, 10);
  });
}
