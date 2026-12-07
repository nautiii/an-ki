import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/volume_guess.dart';
import 'package:an_ki/features/books/domain/volume_identification.dart';
import 'package:flutter_test/flutter_test.dart';

const _isbn = '9782203001152';

void main() {
  test('nobody knows the book: null', () {
    expect(identifyVolume(_isbn), isNull);
  });

  test('the BnF structured series wins, with high confidence', () {
    final identified = identifyVolume(
      _isbn,
      bnf: const BookMetadata(
        title: 'One Piece',
        authors: ['Eiichirō Oda'],
        seriesTitle: 'One Piece',
        seriesNumber: 15,
      ),
      google: const BookMetadata(
        title: 'One Piece - Tome 15',
        authors: [],
        imageUrl: 'https://img/15.jpg',
      ),
    );

    expect(identified?.metadata.imageUrl, 'https://img/15.jpg');
    expect(
      identified?.guess,
      const VolumeGuess(
        seriesName: 'One Piece',
        number: 15,
        confidence: GuessConfidence.high,
      ),
    );
  });

  test('without a BnF series, Google alone may know it better', () {
    // La BnF donne le titre du tome, Google celui de la série : la fusion
    // perd « Tome 11 ».
    final identified = identifyVolume(
      _isbn,
      bnf: const BookMetadata(title: 'Le secret de la Licorne', authors: []),
      google: const BookMetadata(
        title: 'Les Aventures de Tintin',
        subtitle: 'Tome 11 : Le secret de la Licorne',
        authors: [],
      ),
    );

    expect(identified?.metadata.title, 'Le secret de la Licorne');
    expect(identified?.guess?.seriesName, 'Les Aventures de Tintin');
    expect(identified?.guess?.number, 11);
  });

  test('a publisher collection without number lets Google number it', () {
    // Gachiakuta 17, notice d'éditeur sans 200 $h : « Pika shônen » seul.
    final identified = identifyVolume(
      '9791043308635',
      bnf: const BookMetadata(
        title: 'Gachiakuta',
        authors: ['Kei Urana'],
        seriesTitle: 'Pika Shônen',
      ),
      google: const BookMetadata(
        title: 'Gachiakuta Tome 17',
        authors: ['Kei Urana'],
        publishedDate: '2026-08-26',
      ),
    );

    expect(identified?.metadata.publishedDate, '2026-08-26');
    expect(
      identified?.guess,
      const VolumeGuess(
        seriesName: 'Gachiakuta',
        number: 17,
        confidence: GuessConfidence.medium,
      ),
    );
  });

  test('at equal confidence, the merge keeps the BnF series', () {
    final identified = identifyVolume(
      '9782344064559',
      bnf: const BookMetadata(
        title: 'One Piece - Tome 113',
        authors: [],
        seriesTitle: 'Shonen One Piece',
      ),
      google: const BookMetadata(title: 'One Piece Vol. 113', authors: []),
    );

    expect(
      identified?.guess,
      const VolumeGuess(
        seriesName: 'One Piece',
        number: 113,
        confidence: GuessConfidence.medium,
      ),
    );
  });

  test('a novel the BnF numbers in its series: to suggest, not to file', () {
    final identified = identifyVolume(
      '9782344019948',
      bnf: const BookMetadata(
        title: 'Moments',
        authors: ['Shin Towada', 'Sui Ishida'],
        seriesTitle: 'Tokyo ghoul',
        seriesNumber: 1,
        numberedInCollection: true,
        comics: false,
      ),
      google: const BookMetadata(
        title: 'Tokyo Ghoul',
        subtitle: '[Moments]',
        authors: ['Shin Towada'],
      ),
    );

    expect(identified?.metadata.title, 'Moments');
    expect(identified?.guess?.confidence, GuessConfidence.low);
  });

  test('Google alone does not number a book the BnF says is a novel', () {
    final identified = identifyVolume(
      _isbn,
      bnf: const BookMetadata(title: 'Moments', authors: [], comics: false),
      google: const BookMetadata(title: 'Tokyo Ghoul Tome 1', authors: []),
    );

    // Sans le titre de Google, rien à deviner : « à classer ».
    expect(identified?.metadata.title, 'Moments');
    expect(identified?.guess, isNull);
  });

  test('Google alone is guessed once', () {
    final identified = identifyVolume(
      _isbn,
      google: const BookMetadata(title: 'Naruto T12', authors: []),
    );

    expect(identified?.isbn, _isbn);
    expect(identified?.guess?.seriesName, 'Naruto');
    expect(identified?.guess?.confidence, GuessConfidence.medium);
  });

  test('nothing sure: identified, unclassified', () {
    final identified = identifyVolume(
      _isbn,
      bnf: const BookMetadata(title: 'Fahrenheit 451', authors: []),
      google: const BookMetadata(title: 'Fahrenheit 451', authors: []),
    );

    expect(identified, isNotNull);
    expect(identified?.guess, isNull);
  });
}
