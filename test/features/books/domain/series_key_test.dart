import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/series_key.dart';
import 'package:flutter_test/flutter_test.dart';

Series _series(String name, List<String> keys) =>
    Series(id: 's', name: name, keys: keys, complete: false);

void main() {
  group('formerNamesOf', () {
    test('the keys other than the name, the latest first', () {
      final series = _series('Atelier des Sorcières : Edition Grimoire', [
        'l atelier des sorciers',
        'atelier sorciers',
        'atelier des sorcieres edition grimoire',
      ]);

      expect(formerNamesOf(series), [
        'atelier sorciers',
        'l atelier des sorciers',
      ]);
      expect(catalogNamesOf(series), [
        'Atelier des Sorcières : Edition Grimoire',
        'atelier sorciers',
        'l atelier des sorciers',
      ]);
    });

    test('so many at most, no blank and no repeat', () {
      final series = _series('One Piece', [
        'a',
        'b',
        'c',
        '  ',
        'c',
        'one piece',
      ]);

      expect(formerNamesOf(series), ['c', 'b']);
      expect(formerNamesOf(series, limit: 5), ['c', 'b', 'a']);
    });

    test('a series never renamed has none', () {
      expect(formerNamesOf(_series('One Piece', ['one piece'])), isEmpty);
      expect(formerNamesOf(_series('One Piece', [])), isEmpty);
    });
  });

  group('seriesKey', () {
    test('ignores case, accents and spacing', () {
      expect(seriesKey('  Astérix '), 'asterix');
      expect(seriesKey('ONE   PIECE'), 'one piece');
      expect(seriesKey('One piece'), seriesKey('One Piece'));
    });

    test('treats hyphens and punctuation as spaces', () {
      expect(seriesKey('One-Piece'), seriesKey('One Piece'));
      expect(
        seriesKey("L'Attaque des Titans"),
        seriesKey('l attaque des titans'),
      );
      expect(seriesKey('Dr. Stone'), 'dr stone');
      expect(seriesKey('Tokyo Ghoul:re'), 'tokyo ghoul re');
      expect(seriesKey('Lone Wolf & Cub'), 'lone wolf cub');
      expect(seriesKey('Soul Eater Not!'), 'soul eater not');
    });

    test('reads a decomposed accent like the precomposed letter', () {
      expect(seriesKey('Pokémon'), 'pokemon');
      expect(seriesKey('Pokémon'), 'pokemon');
      expect(seriesKey('Pokémon'), seriesKey('Pokémon'));
    });

    test('keeps digits', () {
      expect(seriesKey('20th Century Boys'), '20th century boys');
    });

    test('keeps edition words: they are other series', () {
      expect(
        seriesKey('Dragon Ball Perfect Edition'),
        isNot(seriesKey('Dragon Ball')),
      );
      expect(seriesKey('Berserk Deluxe'), isNot(seriesKey('Berserk')));
      expect(seriesKey('Gaston - Intégrale'), 'gaston integrale');
    });

    test('is empty for a name without letters or digits', () {
      expect(seriesKey(''), '');
      expect(seriesKey(' - '), '');
    });

    test('is idempotent', () {
      final key = seriesKey("L'Attaque des Titans — Édition");
      expect(seriesKey(key), key);
    });
  });
}
