import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/series_artwork.dart';
import 'package:an_ki/features/books/domain/series_key.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 11, 14);

Series _series(String name, {SeriesArtwork? artwork, List<String>? keys}) =>
    Series(
      id: name,
      name: name,
      keys: keys ?? [seriesKey(name)],
      complete: false,
      artwork: artwork,
    );

SeriesArtwork _artwork(
  String forName,
  String? url, {
  DateTime? checkedAt,
  int? lastVolume,
  bool endChecked = true,
}) => SeriesArtwork(
  url: url,
  forName: forName,
  checkedAt: checkedAt ?? _now,
  lastVolume: lastVolume,
  endChecked: endChecked,
);

ArtworkCandidate _candidate(
  List<String> titles, [
  String? url = 'https://a',
  int? lastVolume,
  bool countsVolumes = true,
]) => ArtworkCandidate(
  titles: titles,
  imageUrl: url,
  lastVolume: lastVolume,
  countsVolumes: countsVolumes,
);

void main() {
  group('artworkUrlOf', () {
    test('is the url found for the current name', () {
      expect(
        artworkUrlOf(
          _series('One Piece', artwork: _artwork('One Piece', 'https://a')),
        ),
        'https://a',
      );
    });

    test('stays after a rename: renaming is cosmetic', () {
      expect(
        artworkUrlOf(
          _series('One Piece', artwork: _artwork('Old', 'https://a')),
        ),
        'https://a',
      );
    });

    test('is null before any lookup, or when empty', () {
      expect(artworkUrlOf(_series('One Piece')), isNull);
      expect(
        artworkUrlOf(_series('One Piece', artwork: _artwork('One Piece', ''))),
        isNull,
      );
    });
  });

  group('needsArtworkLookup', () {
    test('a series never looked up is due', () {
      expect(needsArtworkLookup(_series('One Piece'), _now), isTrue);
    });

    test('a found artwork of a finished work is never asked again', () {
      final series = _series(
        'Tokyo Ghoul',
        artwork: _artwork(
          'Tokyo Ghoul',
          'https://a',
          checkedAt: DateTime(2020),
          lastVolume: 14,
        ),
      );

      expect(needsArtworkLookup(series, _now), isFalse);
    });

    test('a found artwork is asked again once for the end of the work, then '
        'monthly while it runs', () {
      SeriesArtwork found(Duration age, {bool endChecked = true}) => _artwork(
        'One Piece',
        'https://a',
        checkedAt: _now.subtract(age),
        endChecked: endChecked,
      );

      expect(
        needsArtworkLookup(
          _series(
            'One Piece',
            artwork: found(Duration.zero, endChecked: false),
          ),
          _now,
        ),
        isTrue,
      );
      expect(
        needsArtworkLookup(
          _series('One Piece', artwork: found(const Duration(days: 29))),
          _now,
        ),
        isFalse,
      );
      expect(
        needsArtworkLookup(
          _series('One Piece', artwork: found(artworkRetryInterval)),
          _now,
        ),
        isTrue,
      );
    });

    test('a rename keeps a found image, asks again for a missing one', () {
      final found = _series(
        'One Piece',
        artwork: _artwork('One Pièce', 'https://a'),
      );
      final missing = _series(
        'One Piece',
        artwork: _artwork('One Pièce', null),
      );

      expect(needsArtworkLookup(found, _now), isFalse);
      expect(needsArtworkLookup(missing, _now), isTrue);
    });

    test('nothing found is asked again after the retry interval', () {
      SeriesArtwork missing(Duration age) =>
          _artwork('Blacksad', null, checkedAt: _now.subtract(age));

      expect(
        needsArtworkLookup(
          _series('Blacksad', artwork: missing(const Duration(days: 29))),
          _now,
        ),
        isFalse,
      );
      expect(
        needsArtworkLookup(
          _series('Blacksad', artwork: missing(artworkRetryInterval)),
          _now,
        ),
        isTrue,
      );
    });

    test('a name without letters or digits is never looked up', () {
      expect(needsArtworkLookup(_series(' ?! '), _now), isFalse);
    });
  });

  test('seriesToIllustrate puts the series never looked up first', () {
    final asked = _series(
      'Asked',
      artwork: _artwork('Asked', 'https://a', endChecked: false),
    );
    final fresh = _series('Fresh');

    expect(seriesToIllustrate([asked, fresh], _now), [fresh, asked]);
    expect(seriesToIllustrate([asked, fresh], _now, limit: 1), [fresh]);
  });

  test('seriesToIllustrate keeps the due series in order, up to the limit', () {
    final due = [for (var i = 0; i < 5; i++) _series('S$i')];
    final done = _series('Done', artwork: _artwork('Done', 'https://a'));

    expect(seriesToIllustrate([due[0], done, ...due.skip(1)], _now, limit: 3), [
      due[0],
      due[1],
      due[2],
    ]);
  });

  group('lastVolumeOf', () {
    test('the finished work whose whole title names the series', () {
      expect(
        lastVolumeOf(_series('Tokyo Ghoul'), [
          _candidate(['Tokyo Ghoul:re'], 'https://re', 16),
          _candidate(['Tokyo Ghoul', '東京喰種'], 'https://tg', 14),
        ]),
        14,
      );
    });

    test('none from a short title, nor for a running work', () {
      expect(
        lastVolumeOf(_series('Chiruran'), [
          _candidate(['Chiruran: Shinsengumi Requiem'], 'https://c', 20),
        ]),
        isNull,
      );
      expect(
        lastVolumeOf(_series('One Piece'), [
          _candidate(['ONE PIECE'], 'https://op'),
        ]),
        isNull,
      );
    });

    test('a novel or a one-shot of the same title is skipped', () {
      // « Toradora! » : le roman terminé passe avant le manga en cours.
      expect(
        lastVolumeOf(_series('Toradora!'), [
          _candidate(['Toradora!'], 'https://novel', 10, false),
          _candidate(['Toradora!'], 'https://manga'),
        ]),
        isNull,
      );
      expect(
        lastVolumeOf(_series('Tokyo Ghoul'), [
          _candidate(['Tokyo Ghoul'], 'https://oneshot', 1, false),
          _candidate(['Tokyo Ghoul'], 'https://tg', 14),
        ]),
        14,
      );
    });

    test('the first work whose title matches decides', () {
      // La première œuvre qui désigne la série est en cours : pas de fin.
      expect(
        lastVolumeOf(_series('Dragon Ball'), [
          _candidate(['Dragon Ball'], 'https://db'),
          _candidate(['DRAGON BALL'], 'https://db2', 42),
        ]),
        isNull,
      );
    });
  });

  group('matchArtwork', () {
    test('takes the first candidate whose title has the series key', () {
      final url = matchArtwork(_series('One Piece'), [
        _candidate(['One Piece Party'], 'https://party'),
        _candidate(['ONE PIECE', 'One Piece'], 'https://op'),
      ]);

      expect(url, 'https://op');
    });

    test('a synonym matches (a French title)', () {
      final url = matchArtwork(_series("L'Attaque des Titans"), [
        _candidate([
          'Shingeki no Kyojin',
          'Attack on Titan',
          "L'Attaque des Titans",
        ]),
      ]);

      expect(url, 'https://a');
    });

    test('a former name of the series matches', () {
      final series = _series(
        'Les Titans',
        keys: [seriesKey('Les Titans'), seriesKey('Shingeki no Kyojin')],
      );

      expect(
        matchArtwork(series, [
          _candidate(['Shingeki no Kyojin']),
        ]),
        'https://a',
      );
    });

    test('the × of a Japanese title matches an x', () {
      expect(
        matchArtwork(_series('Spy x Family'), [
          _candidate(['SPY×FAMILY']),
        ]),
        'https://a',
      );
    });

    test('a final X is part of the name', () {
      expect(
        matchArtwork(_series('Malcolm'), [
          _candidate(['Malcolm X']),
        ]),
        isNull,
      );
    });

    test('another work, or a candidate without image, gives nothing', () {
      expect(
        matchArtwork(_series('Dragon Ball'), [
          _candidate(['Dragon Ball Super']),
          _candidate(['Dragon Ball'], null),
          _candidate(['Dragon Ball'], ''),
        ]),
        isNull,
      );
      expect(matchArtwork(_series('Tintin'), const []), isNull);
    });

    test('the title before its subtitle matches (« Chiruran: … »)', () {
      final url = matchArtwork(_series('Chiruran'), [
        _candidate(['Otome Chiruran: Taishou'], 'https://otome'),
        _candidate(['Chiruran: X'], null),
        _candidate([
          'Chiruran: Shinsengumi Requiem',
          'The Shinsengumi',
        ], 'https://chiruran'),
      ]);

      expect(url, 'https://chiruran');
      expect(
        matchArtwork(_series('Chiruran'), [
          _candidate(['Otome Chiruran: Taishou']),
          _candidate([':Chiruran gaiden']),
        ]),
        isNull,
      );
    });

    test('a compact name matches before the colon too', () {
      expect(
        matchArtwork(_series('Spy x Family'), [
          _candidate(['SPY×FAMILY: Family Portrait']),
        ]),
        'https://a',
      );
    });

    test('a short title shared by several works gives nothing', () {
      expect(
        matchArtwork(_series('Dragon Quest'), [
          _candidate(['Dragon Quest: Dai no Daibouken'], 'https://dai'),
          _candidate(['Dragon Quest: Emblem of Roto'], 'https://roto'),
        ]),
        isNull,
      );
    });

    test('a whole title wins over a shortened one further up', () {
      final url = matchArtwork(_series('Naruto'), [
        _candidate(['Naruto: Shippuden'], 'https://shippuden'),
        _candidate(['NARUTO'], 'https://naruto'),
      ]);

      expect(url, 'https://naruto');
    });
  });

  test('candidates compare by value', () {
    expect(_candidate(['A']), _candidate(['A']));
    expect(_candidate(['A']).hashCode, _candidate(['A']).hashCode);
    expect(_candidate(['A']), isNot(_candidate(['B'])));
  });
}
