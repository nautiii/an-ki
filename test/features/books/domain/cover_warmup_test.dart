import 'package:an_ki/features/books/domain/cover_warmup.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/shelf.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:flutter_test/flutter_test.dart';

Series _series(String id, String name, {NextVolumeInfo? next}) => Series(
  id: id,
  name: name,
  keys: [name.toLowerCase()],
  complete: false,
  next: next,
);

Volume _volume(String id, {String? seriesId, int? number, String? image}) =>
    Volume(
      id: id,
      seriesId: seriesId,
      number: number,
      title: id,
      authors: const [],
      imageUrl: image,
      lookup: LookupState.found,
      addedAt: DateTime(2026, 12),
    );

void main() {
  test('series images first, A to Z, then next volumes, then the volumes, '
      'highest first, then the volumes to sort', () {
    final shelf = shelfOf(
      [
        _series(
          'z',
          'Zetman',
          next: NextVolumeInfo(
            number: 3,
            status: ReleaseStatus.released,
            source: ReleaseSource.bnf,
            checkedAt: DateTime(2026, 12),
            coverUrl: 'https://c/z3.jpg',
          ),
        ),
        _series('a', 'Akira'),
      ],
      [
        _volume('z1', seriesId: 'z', number: 1, image: 'https://c/z1.jpg'),
        _volume('z2', seriesId: 'z', number: 2, image: 'https://c/z2.jpg'),
        _volume('a1', seriesId: 'a', number: 1, image: 'https://c/a1.jpg'),
        _volume('a2', seriesId: 'a', number: 2),
        _volume('loose', image: 'https://c/loose.jpg'),
      ],
    );

    expect(coversToWarm(shelf), [
      // L'image d'Akira est la couverture de son tome 1 : une seule fois.
      'https://c/a1.jpg',
      'https://c/z2.jpg',
      'https://c/z3.jpg',
      'https://c/z1.jpg',
      'https://c/loose.jpg',
    ]);
  });

  test('an empty shelf has nothing to prepare', () {
    expect(coversToWarm(shelfOf(const [], const [])), isEmpty);
  });
}
