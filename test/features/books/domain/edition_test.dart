import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/edition.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/shelf.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 8, 9);

SeriesEdition _edition(String? name, {String isbn = 'i6', DateTime? since}) =>
    SeriesEdition(name: name, isbn: isbn, since: since ?? DateTime(2026, 12));

Series _series({
  String name = "L'Atelier des Sorciers",
  List<String> keys = const ['l atelier des sorciers'],
  SeriesEdition? edition,
  NextVolumeInfo? next,
}) => Series(
  id: 'ad',
  name: name,
  keys: keys,
  complete: false,
  edition: edition,
  next: next,
);

Volume _volume(int number, {String? isbn, DateTime? addedAt}) => Volume(
  id: 'v$number${isbn ?? ''}',
  seriesId: 'ad',
  number: number,
  isbn: isbn,
  title: '',
  authors: const [],
  lookup: LookupState.found,
  addedAt: addedAt ?? DateTime(2026),
);

ShelfEntry _entry(List<Volume> volumes, {SeriesEdition? edition}) =>
    shelfOf([_series(edition: edition)], volumes).entries.single;

BookMetadata _record({String? edition}) => BookMetadata(
  title: "L'atelier des sorciers",
  authors: const [],
  edition: edition,
);

void main() {
  group('editionNameOf', () {
    test('names the edition, whatever its spelling', () {
      expect(editionNameOf('Éd. grimoire'), 'grimoire');
      expect(editionNameOf('Ed. Grimoire'), 'grimoire');
      expect(editionNameOf('Édition grimoire'), 'grimoire');
      expect(editionNameOf('Edition Hokage'), 'hokage');
      expect(
        editionNameOf('Éd. collector grand format'),
        'collector grand format',
      );
      expect(editionNameOf('Éd. reliée'), 'reliee');
    });

    test('a statement that names no edition of its own: null', () {
      expect(editionNameOf('Nouvelle édition française'), isNull);
      expect(editionNameOf('2e éd. revue et corrigée'), isNull);
      expect(editionNameOf('Nouv. éd.'), isNull);
      expect(editionNameOf('Édition originale'), isNull);
      expect(editionNameOf('[Nouvelle édition]'), isNull);
      expect(editionNameOf('Nouvelle présentation'), isNull);
      expect(editionNameOf('Nouvelle traduction'), isNull);
      expect(editionNameOf('Version intégrale'), isNull);
      expect(editionNameOf(''), isNull);
    });
  });

  test('isEditionStatement: only a text that speaks of an edition', () {
    expect(isEditionStatement('Édition grimoire'), isTrue);
    expect(isEditionStatement('éd. collector'), isTrue);
    expect(isEditionStatement('3 aventures de...'), isFalse);
    expect(isEditionStatement('Shonen'), isFalse);
  });

  group('editionSourceOf and needsEditionCheck', () {
    test('the highest volume with an ISBN, the latest added first', () {
      final entry = _entry([
        _volume(5, isbn: 'i5'),
        _volume(6, isbn: 'i6a', addedAt: DateTime(2026)),
        _volume(6, isbn: 'i6b', addedAt: DateTime(2026, 2)),
        _volume(7),
      ]);

      expect(editionSourceOf(entry), 'i6b');
    });

    test('no volume with an ISBN: nothing to read', () {
      final entry = _entry([_volume(1), _volume(2)]);

      expect(editionSourceOf(entry), isNull);
      expect(needsEditionCheck(entry), isFalse);
    });

    test('read again only for another volume', () {
      final volumes = [_volume(6, isbn: 'i6')];

      expect(needsEditionCheck(_entry(volumes)), isTrue);
      expect(
        needsEditionCheck(_entry(volumes, edition: _edition(null))),
        isFalse,
      );
      expect(
        needsEditionCheck(
          _entry(volumes, edition: _edition('grimoire', isbn: 'i5')),
        ),
        isTrue,
      );
    });

    test('editionsToCheck keeps the due ones, so many at most', () {
      final due = _entry([_volume(1, isbn: 'i1')]);
      final read = _entry([_volume(6, isbn: 'i6')], edition: _edition(null));

      expect(editionsToCheck([due, read, due]), [due, due]);
      expect(editionsToCheck([due, due, due], limit: 2), hasLength(2));
    });
  });

  group('editionRead', () {
    test('the record names it, read now', () {
      expect(
        editionRead(_series(), 'i6', _record(edition: 'grimoire'), _now),
        SeriesEdition(name: 'grimoire', isbn: 'i6', since: _now),
      );
    });

    test('the same name keeps its date, another one starts now', () {
      final before = _edition('grimoire', isbn: 'i5');

      expect(
        editionRead(
          _series(edition: before),
          'i6',
          _record(edition: 'grimoire'),
          _now,
        ),
        SeriesEdition(name: 'grimoire', isbn: 'i6', since: before.since),
      );
      expect(
        editionRead(_series(edition: before), 'i6', _record(), _now),
        SeriesEdition(isbn: 'i6', since: _now),
      );
    });

    test('no record: the edition before stays, else it is unknown', () {
      final before = _edition('grimoire', isbn: 'i5');

      expect(
        editionRead(_series(edition: before), 'i7', null, _now),
        SeriesEdition(name: 'grimoire', isbn: 'i7', since: before.since),
      );
      // Jamais « la courante » faute de notice : le dépôt légal tarde.
      final unknown = editionRead(_series(), 'i7', null, _now);
      expect(unknown, SeriesEdition(isbn: 'i7', since: _now, unknown: true));
      expect(
        editionRead(_series(edition: unknown), 'i8', null, _now),
        SeriesEdition(isbn: 'i8', since: _now, unknown: true),
      );
    });

    test('an unknown edition then read starts now', () {
      final unknown = SeriesEdition(
        isbn: 'i7',
        since: DateTime(2026, 11),
        unknown: true,
      );

      expect(
        editionRead(_series(edition: unknown), 'i8', _record(), _now),
        SeriesEdition(isbn: 'i8', since: _now),
      );
    });
  });

  test('sameEdition: the same named edition, none for the standard one', () {
    final grimoire = _edition('grimoire');
    final standard = _edition(null);

    expect(sameEdition(grimoire, _record(edition: 'grimoire')), isTrue);
    expect(sameEdition(grimoire, _record()), isFalse);
    expect(sameEdition(standard, _record()), isTrue);
    expect(sameEdition(standard, _record(edition: 'hokage')), isFalse);
    // Pas encore lue, ou inconnue : tout compte, comme avant.
    expect(sameEdition(null, _record(edition: 'hokage')), isTrue);
    expect(
      sameEdition(
        SeriesEdition(isbn: 'i', since: _now, unknown: true),
        _record(edition: 'hokage'),
      ),
      isTrue,
    );
  });

  group('predatesEdition', () {
    NextVolumeInfo info(
      DateTime checkedAt, {
      ReleaseSource source = ReleaseSource.bnf,
    }) => NextVolumeInfo(
      number: 7,
      status: ReleaseStatus.released,
      source: source,
      checkedAt: checkedAt,
    );

    test('what a catalogue said before the series took its edition', () {
      final series = _series(edition: _edition('grimoire', since: _now));

      expect(predatesEdition(series, info(DateTime(2026, 12))), isTrue);
      expect(predatesEdition(series, info(_now)), isFalse);
      // Une date saisie par l'utilisateur vaut pour toute édition.
      expect(
        predatesEdition(
          series,
          info(DateTime(2026, 12), source: ReleaseSource.user),
        ),
        isFalse,
      );
    });

    test('never for the standard edition, nor before any reading', () {
      expect(
        predatesEdition(
          _series(edition: _edition(null, since: _now)),
          info(DateTime(2026)),
        ),
        isFalse,
      );
      expect(predatesEdition(_series(), info(DateTime(2026))), isFalse);
    });
  });

  group('catalogQueriesOf', () {
    test('every name followed by the edition it lacks', () {
      final series = _series(
        name: 'Atelier des Sorcières : Edition Grimoire',
        keys: const [
          'l atelier des sorciers',
          'atelier des sorcieres edition grimoire',
        ],
        edition: _edition('grimoire'),
      );

      // « Edition » part : la BnF écrit « Éd. » et veut tous les mots.
      expect(catalogQueriesOf(series), [
        'atelier des sorcieres grimoire',
        'l atelier des sorciers grimoire',
      ]);
    });

    test('a multi-word edition already in the name is not repeated', () {
      expect(
        catalogQueriesOf(
          _series(
            name: 'Dragon Ball Collector Grand Format',
            keys: const ['dragon ball collector grand format'],
            edition: _edition('collector grand format'),
          ),
        ),
        ['dragon ball collector grand format'],
      );
    });

    test('the standard edition, or none read: the names alone', () {
      expect(catalogQueriesOf(_series(edition: _edition(null))), [
        "L'Atelier des Sorciers",
      ]);
      expect(catalogQueriesOf(_series()), ["L'Atelier des Sorciers"]);
      expect(
        catalogQueriesOf(
          _series(
            edition: SeriesEdition(isbn: 'i', since: _now, unknown: true),
          ),
        ),
        ["L'Atelier des Sorciers"],
      );
    });
  });
}
