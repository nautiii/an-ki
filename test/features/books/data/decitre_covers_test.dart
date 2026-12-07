import 'package:an_ki/features/books/data/decitre_covers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("a book ISBN gives the image of Decitre's book page", () {
    expect(
      decitreCoverUrl('9791043305726'),
      'https://products-images.di-static.com/image/x/9791043305726-475x500-1.jpg',
    );
  });

  test('anything but a book ISBN-13: no address', () {
    // La valeur entre dans le chemin : rien d'autre qu'un ISBN n'y passe.
    expect(decitreCoverUrl('2723499367'), isNull);
    expect(decitreCoverUrl('3700123456789'), isNull);
    expect(decitreCoverUrl('9791043305726/../x'), isNull);
    expect(decitreCoverUrl(''), isNull);
  });
}
