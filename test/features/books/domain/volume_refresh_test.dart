import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/domain/volume_refresh.dart';
import 'package:flutter_test/flutter_test.dart';

final _added = DateTime(2026, 12, 1, 9);

Volume _volume({
  String id = '9791043306358',
  String? isbn = '9791043306358',
  LookupState lookup = LookupState.found,
  String? imageUrl = 'https://img/a.jpg',
  String? publishedDate = '2026-05-20',
  String? seriesId = 's',
  int? number = 16,
  DateTime? addedAt,
  DateTime? checkedAt,
}) => Volume(
  id: id,
  isbn: isbn,
  seriesId: seriesId,
  number: number,
  title: 'Gachiakuta',
  authors: const [],
  imageUrl: imageUrl,
  publishedDate: publishedDate,
  lookup: lookup,
  addedAt: addedAt ?? _added,
  coverCheckedAt: checkedAt,
);

void main() {
  group('isIncomplete', () {
    test('a found volume with cover, day and place is complete', () {
      expect(isIncomplete(_volume()), isFalse);
    });

    test('a missing cover, day, series or number makes it incomplete', () {
      expect(isIncomplete(_volume(imageUrl: null)), isTrue);
      expect(isIncomplete(_volume(imageUrl: '')), isTrue);
      expect(isIncomplete(_volume(publishedDate: '2026')), isTrue);
      expect(isIncomplete(_volume(publishedDate: '2026-05')), isTrue);
      expect(isIncomplete(_volume(seriesId: null)), isTrue);
      expect(isIncomplete(_volume(number: null)), isTrue);
    });

    test('unknown to the catalogues: incomplete; being looked up: not', () {
      expect(isIncomplete(_volume(lookup: LookupState.notFound)), isTrue);
      expect(isIncomplete(_volume(lookup: LookupState.pending)), isFalse);
    });
  });

  group('needsRefresh', () {
    final incomplete = _volume(publishedDate: '2026');

    test('never asked to the end: due at once', () {
      expect(needsRefresh(incomplete, _added), isTrue);
    });

    test('asked at the scan: due at 6 hours, 2, 7 and 30 days, then never', () {
      final checked = _volume(publishedDate: '2026', checkedAt: _added);
      DateTime day(int n) => _added.add(Duration(days: n));
      final hours = _added.add(const Duration(hours: 6));

      expect(
        needsRefresh(checked, hours.subtract(const Duration(minutes: 1))),
        isFalse,
      );
      expect(needsRefresh(checked, hours), isTrue);
      final after6h = _volume(publishedDate: '2026', checkedAt: hours);
      expect(needsRefresh(after6h, day(1)), isFalse);
      expect(needsRefresh(after6h, day(2)), isTrue);
      final after2 = _volume(publishedDate: '2026', checkedAt: day(2));
      expect(needsRefresh(after2, day(6)), isFalse);
      expect(needsRefresh(after2, day(7)), isTrue);
      final after7 = _volume(publishedDate: '2026', checkedAt: day(7));
      expect(needsRefresh(after7, day(29)), isFalse);
      expect(needsRefresh(after7, day(30)), isTrue);
      final after30 = _volume(publishedDate: '2026', checkedAt: day(30));
      expect(needsRefresh(after30, day(400)), isFalse);
    });

    test('a long absence asks once, not once per missed age', () {
      final checked = _volume(publishedDate: '2026', checkedAt: _added);
      final late = _added.add(const Duration(days: 90));
      expect(needsRefresh(checked, late), isTrue);
      final now = _volume(publishedDate: '2026', checkedAt: late);
      expect(needsRefresh(now, late.add(const Duration(days: 1))), isFalse);
    });

    test('a coverless volume checked before the Decitre covers: once', () {
      // Tokyo Ghoul 6 : vérifié le jour de la livraison par la version
      // d'avant (BnF sans couverture, Google sans vignette).
      final old = _volume(
        imageUrl: null,
        addedAt: DateTime(2026, 6),
        checkedAt: DateTime(2026, 12, 7, 10),
      );
      expect(needsRefresh(old, DateTime(2026, 12, 8, 9)), isTrue);
      final rechecked = _volume(
        imageUrl: null,
        addedAt: DateTime(2026, 6),
        checkedAt: DateTime(2026, 12, 8, 9),
      );
      expect(needsRefresh(rechecked, DateTime(2026, 12, 9)), isFalse);
    });

    test('a volume with a cover is not asked again for that', () {
      final covered = _volume(
        addedAt: DateTime(2026, 6),
        checkedAt: DateTime(2026, 6, 2),
      );
      expect(needsRefresh(covered, DateTime(2026, 12, 9)), isFalse);
    });

    test('before that day, a coverless volume just checked waits', () {
      // Vérifié par la nouvelle version la veille : pas en boucle à chaque
      // passe, une fois le jour venu.
      final checked = _volume(
        imageUrl: null,
        addedAt: DateTime(2026, 6),
        checkedAt: DateTime(2026, 12, 7, 10),
      );
      expect(needsRefresh(checked, DateTime(2026, 12, 7, 22)), isFalse);
      expect(needsRefresh(checked, coverSourcesSince), isTrue);
    });

    test('complete, without ISBN, or not a book ISBN: never', () {
      expect(needsRefresh(_volume(), _added), isFalse);
      expect(
        needsRefresh(_volume(isbn: null, publishedDate: '2026'), _added),
        isFalse,
      );
      expect(
        needsRefresh(
          _volume(isbn: '3700091033822', publishedDate: '2026'),
          _added,
        ),
        isFalse,
      );
    });
  });

  group('seriesVolumesToRefresh', () {
    final now = _added.add(const Duration(days: 1));

    test('its incomplete book volumes, ages ignored', () {
      final volumes = [
        _volume(id: 'a', imageUrl: null, checkedAt: _added),
        _volume(id: 'b', checkedAt: _added),
        _volume(id: 'c', imageUrl: null, seriesId: 'other'),
        _volume(id: 'd', imageUrl: null, isbn: null),
        _volume(id: 'e', imageUrl: null, isbn: '3700091033822'),
        _volume(id: 'f', imageUrl: null, lookup: LookupState.pending),
      ];

      expect(seriesVolumesToRefresh(volumes, 's', now).map((v) => v.id), ['a']);
    });

    test('coverless first, then the least recently checked', () {
      final volumes = [
        // Date à l'année seulement : incomplets pour de bon.
        for (var i = 0; i < 3; i++)
          _volume(
            id: 'year$i',
            publishedDate: '2026',
            addedAt: _added.add(Duration(hours: i)),
          ),
        _volume(id: 'old', imageUrl: null, checkedAt: _added),
        _volume(
          id: 'older',
          imageUrl: null,
          checkedAt: _added.subtract(const Duration(days: 3)),
        ),
      ];

      expect(
        seriesVolumesToRefresh(volumes, 's', now, limit: 3).map((v) => v.id),
        ['older', 'old', 'year2'],
      );
    });

    test('a volume checked minutes ago is left for the next pull', () {
      final volumes = [
        _volume(
          id: 'just',
          imageUrl: null,
          checkedAt: now.subtract(const Duration(minutes: 1)),
        ),
        _volume(
          id: 'before',
          imageUrl: null,
          checkedAt: now.subtract(recentCheck),
        ),
      ];

      expect(seriesVolumesToRefresh(volumes, 's', now).map((v) => v.id), [
        'before',
      ]);
    });
  });

  test('volumesToRefresh: the latest added first, up to the limit', () {
    final volumes = [
      for (var i = 0; i < 4; i++)
        _volume(
          id: 'v$i',
          publishedDate: '2026',
          addedAt: _added.add(Duration(hours: i)),
        ),
      _volume(id: 'done'),
    ];

    expect(volumesToRefresh(volumes, _added, limit: 3).map((v) => v.id), [
      'v3',
      'v2',
      'v1',
    ]);
  });

  group('refreshedVolume', () {
    final checked = DateTime(2026, 12, 3);

    test('fills what was missing, keeps what was there', () {
      final known = _volume(imageUrl: null, publishedDate: '2026');
      final found = _volume(
        imageUrl: 'https://bnf/cover',
        seriesId: 'other',
        number: 3,
      );

      final refreshed = refreshedVolume(known, found, checkedAt: checked);

      expect(refreshed.imageUrl, 'https://bnf/cover');
      expect(refreshed.publishedDate, '2026-05-20');
      expect(refreshed.coverCheckedAt, checked);
      // La place vient de la recherche, qui garde un classement fait.
      expect(refreshed.seriesId, 'other');
      expect(refreshed.number, 3);
      expect(refreshed.addedAt, known.addedAt);
    });

    test('an existing cover and a precise date are kept', () {
      final known = _volume();
      final found = _volume(imageUrl: 'https://other', publishedDate: '2026');

      final refreshed = refreshedVolume(known, found, checkedAt: checked);

      expect(refreshed.imageUrl, 'https://img/a.jpg');
      expect(refreshed.publishedDate, '2026-05-20');
    });

    test('without a check date, none is invented', () {
      final known = _volume(imageUrl: null);
      final found = _volume(imageUrl: 'https://bnf/cover');

      final refreshed = refreshedVolume(known, found, checkedAt: null);

      expect(refreshed.imageUrl, 'https://bnf/cover');
      expect(refreshed.coverCheckedAt, isNull);
    });
  });

  test('morePreciseDate keeps the finer date of the same year', () {
    expect(morePreciseDate('2026', '2026-05-20'), '2026-05-20');
    expect(morePreciseDate('2026-05-20', '2026'), '2026-05-20');
    expect(morePreciseDate('2025', '2026-01-08'), '2025');
    expect(morePreciseDate(null, '2026'), '2026');
    expect(morePreciseDate('  ', '2026'), '2026');
    expect(morePreciseDate('2026', null), '2026');
  });
}
