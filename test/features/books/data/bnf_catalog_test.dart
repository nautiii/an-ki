import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:an_ki/core/providers/http_client_provider.dart';
import 'package:an_ki/features/books/data/bnf_catalog.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/volume_backfill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _xmlHeaders = {'content-type': 'text/xml;charset=UTF-8'};

/// Réponse réelle de la BnF, enregistrée le 8 novembre 2026.
String fixture(String name) =>
    File('test/features/books/data/fixtures/$name').readAsStringSync();

/// Réponse SRU à plusieurs notices, chacune faite des champs UNIMARC donnés.
String sruWithRecords(List<String> recordsFields, {String diagnostics = ''}) {
  final records = recordsFields
      .map(
        (fields) =>
            '<srw:record><srw:recordData>'
            '<mxc:record xmlns:mxc="info:lc/xmlns/marcxchange-v2" format="UNIMARC">'
            '$fields</mxc:record></srw:recordData></srw:record>',
      )
      .join();
  return '<?xml version="1.0" encoding="UTF-8"?>'
      '<srw:searchRetrieveResponse xmlns:srw="http://www.loc.gov/zing/srw/" '
      'xmlns:diag="http://www.loc.gov/zing/srw/diagnostic/">'
      '<srw:records>$records</srw:records>$diagnostics'
      '</srw:searchRetrieveResponse>';
}

/// Réponse SRU à une notice faite de [fields] (le XML des champs UNIMARC).
String sruWith(String fields) =>
    '''
<?xml version="1.0" encoding="UTF-8"?>
<srw:searchRetrieveResponse xmlns:srw="http://www.loc.gov/zing/srw/">
<srw:version>1.2</srw:version>
<srw:numberOfRecords>1</srw:numberOfRecords>
<srw:records><srw:record><srw:recordSchema>marcxchange</srw:recordSchema>
<srw:recordData>
<mxc:record xmlns:mxc="info:lc/xmlns/marcxchange-v2" format="UNIMARC" type="Bibliographic">
$fields
</mxc:record>
</srw:recordData></srw:record></srw:records>
</srw:searchRetrieveResponse>''';

/// Champ UNIMARC `tag` (indicateur 2 = [ind2]) et ses sous-champs.
String field(String tag, Map<String, String> subfields, {String ind2 = ' '}) =>
    '<mxc:datafield tag="$tag" ind1=" " ind2="$ind2">'
    '${subfields.entries.map((e) => '<mxc:subfield code="${e.key}">${e.value}</mxc:subfield>').join()}'
    '</mxc:datafield>';

BnfCatalog catalogReturning(
  http.Response Function(http.Request request) handler,
) => BnfCatalog(httpClient: MockClient((request) async => handler(request)));

http.Response xml(String body) =>
    http.Response(body, 200, headers: _xmlHeaders);

BnfCatalog catalogAnswering(String body) => catalogReturning((_) => xml(body));

const _isbn = '9782723492607';

void main() {
  group('request', () {
    test('asks the SRU endpoint for a few unimarcxchange records', () async {
      late Uri sent;
      final catalog = catalogReturning((request) {
        sent = request.url;
        return xml(fixture('bnf_no_record.xml'));
      });

      await catalog.fetchByIsbn(_isbn);

      expect(sent.scheme, 'https');
      expect(sent.host, 'catalogue.bnf.fr');
      expect(sent.path, '/api/SRU');
      expect(sent.queryParameters, {
        'version': '1.2',
        'operation': 'searchRetrieve',
        'query': 'bib.isbn all "$_isbn"',
        'recordSchema': 'unimarcxchange',
        'maximumRecords': '5',
      });
    });

    test(
      'does not call the network for something that is not an ISBN-13',
      () async {
        var calls = 0;
        final catalog = catalogReturning((_) {
          calls++;
          return xml(fixture('bnf_no_record.xml'));
        });

        for (final text in [
          '',
          '123',
          '0451524934',
          '" or bib.title all "x',
          'https://x',
        ]) {
          expect(await catalog.fetchByIsbn(text), isNull, reason: text);
        }
        expect(calls, 0);
      },
    );
  });

  group('real records', () {
    test('One Piece T15: series and number are structured', () async {
      final catalog = catalogAnswering(fixture('bnf_one_piece_15.xml'));

      expect(
        await catalog.fetchByIsbn(_isbn),
        const BookMetadata(
          title: 'Droit devant !!',
          authors: ['Eiichirō Oda'],
          publisher: 'Glénat',
          publishedDate: '2013',
          seriesTitle: 'One piece',
          seriesNumber: 15,
          numberedInCollection: true,
          isbn: _isbn,
          catalogCoverUrl: 'https://catalogue.bnf.fr/couverture?appName=NE&idArk=ark%3A%2F12148%2Fcb43487883n&couverture=1',
        ),
      );
    });

    test(
      'a Dargaud album: publisher and year from the 214 of publication',
      () async {
        final catalog = catalogAnswering(fixture('bnf_fees_valentines_2.xml'));

        expect(
          await catalog.fetchByIsbn('9782205076745'),
          const BookMetadata(
            title: 'Une chaussure à son pied',
            authors: ['Crip'],
            publisher: 'Dargaud',
            publishedDate: '2018',
            seriesTitle: 'Les fées Valentines',
            seriesNumber: 2,
            numberedInCollection: true,
            isbn: '9782205076745',
            catalogCoverUrl: 'https://catalogue.bnf.fr/couverture?appName=NE&idArk=ark%3A%2F12148%2Fcb455905217&couverture=1',
            comics: true,
          ),
        );
      },
    );

    // Enregistrées le 7 décembre 2026 : le roman tiré du manga, que la BnF
    // numérote dans sa propre collection « Tokyo ghoul », et un tome du
    // manga.
    test('Tokyo ghoul « Moments »: a novel, not comics', () async {
      final catalog = catalogAnswering(fixture('bnf_tokyo_ghoul_moments.xml'));

      expect(
        await catalog.fetchByIsbn('9782344019948'),
        const BookMetadata(
          title: 'Moments',
          authors: ['Shin Towada', 'Sui Ishida'],
          publisher: 'Glénat',
          publishedDate: '2017',
          seriesTitle: 'Tokyo ghoul',
          seriesNumber: 1,
          numberedInCollection: true,
          isbn: '9782344019948',
          catalogCoverUrl: 'https://catalogue.bnf.fr/couverture?appName=NE&idArk=ark%3A%2F12148%2Fcb45309324p&couverture=1',
          comics: false,
        ),
      );
    });

    test('Tokyo ghoul 6: comics', () async {
      final catalog = catalogAnswering(fixture('bnf_tokyo_ghoul_6.xml'));

      final metadata = await catalog.fetchByIsbn('9782723499361');

      expect(metadata?.title, 'Tokyo ghoul');
      expect(metadata?.seriesNumber, 6);
      expect(metadata?.comics, isTrue);
    });

    // Notices déposées par l'éditeur à la sortie, enregistrées le 29 novembre
    // 2026 : le numéro est en 200 $h, sans titre de partie, à côté d'une
    // collection d'éditeur sans numéro (« Pika shônen », « Seinen »).
    test('Gachiakuta 16: the number of the part, not the collection', () async {
      final catalog = catalogAnswering(fixture('bnf_gachiakuta_16.xml'));

      expect(
        await catalog.fetchByIsbn('9791043306358'),
        const BookMetadata(
          title: 'Gachiakuta',
          authors: ['Kei Urana', 'Hideyoshi Andou'],
          publisher: 'Pika éditions',
          publishedDate: '2026',
          seriesTitle: 'Gachiakuta',
          seriesNumber: 16,
          isbn: '9791043306358',
          catalogCoverUrl: 'https://catalogue.bnf.fr/couverture?appName=NE&idArk=ark%3A%2F12148%2Fcb48801897m&couverture=1',
        ),
      );
    });

    test('MAD 4: a « Seinen » collection is not the series', () async {
      final catalog = catalogAnswering(fixture('bnf_mad_4.xml'));

      expect(
        await catalog.fetchByIsbn('9782820355171'),
        const BookMetadata(
          title: 'MAD',
          // « $c Auteur du texte » : un auteur écrit en toutes lettres.
          authors: ['Yusuke Otori'],
          publisher: 'Crunchyroll',
          publishedDate: '2026',
          seriesTitle: 'MAD',
          seriesNumber: 4,
          isbn: '9782820355171',
          catalogCoverUrl: 'https://catalogue.bnf.fr/couverture?appName=NE&idArk=ark%3A%2F12148%2Fcb488621975&couverture=1',
        ),
      );
    });

    test('Chiruran 27: the complement stays the subtitle, the translator '
        'written out is no author', () async {
      final catalog = catalogAnswering(fixture('bnf_chiruran_27.xml'));

      expect(
        await catalog.fetchByIsbn('9782382815908'),
        const BookMetadata(
          title: 'Chiruran',
          subtitle: 'shinsen gumi requiem',
          authors: ["Shin'ya Umemura"],
          publisher: 'Mangetsu',
          publishedDate: '2026',
          seriesTitle: 'Chiruran',
          seriesNumber: 27,
          isbn: '9782382815908',
          catalogCoverUrl: 'https://catalogue.bnf.fr/couverture?appName=NE&idArk=ark%3A%2F12148%2Fcb48820487c&couverture=1',
        ),
      );
    });

    test('no record: null', () async {
      final catalog = catalogAnswering(fixture('bnf_no_record.xml'));

      expect(await catalog.fetchByIsbn('9780000000002'), isNull);
    });
  });

  group('parsing', () {
    Future<BookMetadata?> parse(String fields, {String isbn = _isbn}) =>
        catalogAnswering(sruWith(fields)).fetchByIsbn(isbn);

    test('reads the complement of the title as the subtitle', () async {
      final metadata = await parse(
        field('200', {'a': 'Naruto', 'e': 'Le rêve'}),
      );

      expect(metadata!.title, 'Naruto');
      expect(metadata.subtitle, 'Le rêve');
    });

    test('no ARK as the record id: no cover to check', () async {
      final metadata = await catalogAnswering(
        sruWith(field('200', {'a': 'Naruto'}))
            .replaceFirst('format="UNIMARC"', 'format="UNIMARC" id="x:1"'),
      ).fetchByIsbn(_isbn);

      expect(metadata!.catalogCoverUrl, isNull);
    });

    group('genre', () {
      const scheme =
          'Cadre de classement de la Bibliographie nationale française';
      String forms(String code) => field('105', {'a': '||||$code   00|a|'});
      String national(String code) => field('686', {'a': code, '2': scheme});
      Future<bool?> comicsOf(String fields) async =>
          (await parse(field('200', {'a': 'Moments'}) + fields))?.comics;

      test('the comics form or the comics class: comics', () async {
        expect(await comicsOf(forms('t') + national('805')), isTrue);
        // Un One Piece de 1997 classé en 803, mais de forme « bande
        // dessinée ».
        expect(await comicsOf(forms('t') + national('803')), isTrue);
        expect(await comicsOf(forms('z') + national('805')), isTrue);
        expect(await comicsOf(forms('t')), isTrue);
      });

      test('another form and another class: not comics', () async {
        expect(await comicsOf(forms('z') + national('803')), isFalse);
        // Un art-book (« One piece color walk »).
        expect(await comicsOf(forms('z') + national('740')), isFalse);
      });

      test('one of the two missing: unknown', () async {
        // Les notices d'éditeur : forme `z`, pas de classe.
        expect(await comicsOf(forms('z')), isNull);
        expect(await comicsOf(national('803')), isNull);
        expect(await comicsOf(''), isNull);
      });

      test('a class of another scheme does not count', () async {
        expect(
          await comicsOf(forms('z') + field('686', {'a': '803', '2': 'Dewey'})),
          isNull,
        );
      });

      test('the spaces of the coded form are positions', () async {
        // « a   t » : illustrations, puis la forme `t` en position 4.
        expect(
          await comicsOf(
            field('105', {'a': 'a   t   00|a|'}) + national('803'),
          ),
          isTrue,
        );
        expect(
          await comicsOf(field('105', {'a': '||||'}) + national('803')),
          isNull,
        );
        // Une ancienne notice qui ne code pas la forme ne dit rien.
        expect(
          await comicsOf(
            field('105', {'a': '||||||||00|a|'}) + national('803'),
          ),
          isNull,
        );
      });
    });

    test('a title is required', () async {
      expect(await parse(field('225', {'a': 'One piece', 'v': '3'})), isNull);
      expect(await parse(field('200', {'b': 'Texte imprimé'})), isNull);
    });

    test('a part title takes the series from the same field', () async {
      final metadata = await parse(
        field('200', {'a': 'Blacksad', 'h': '7', 'i': 'Alors, tout tombe'}),
      );

      expect(metadata!.title, 'Alors, tout tombe');
      expect(metadata.seriesTitle, 'Blacksad');
      expect(metadata.seriesNumber, 7);
    });

    test(
      'a part number without a part title makes the title a series',
      () async {
        final metadata = await parse(
          field('200', {'a': 'Frieren', 'h': 'Vol. 14'}) +
              field('225', {'a': 'Shonen'}),
        );

        expect(metadata!.title, 'Frieren');
        expect(metadata.seriesTitle, 'Frieren');
        expect(metadata.seriesNumber, 14);
      },
    );

    test('a part that is no number keeps the collection', () async {
      final metadata = await parse(
        field('200', {'a': 'Spy x family', 'h': 'saison 1'}) +
            field('225', {'a': 'Crunchyroll'}),
      );

      expect(metadata!.seriesTitle, 'Crunchyroll');
      expect(metadata.seriesNumber, isNull);
    });

    test('a linked series keeps its name, the part gives the number', () async {
      final metadata = await parse(
        field('200', {'a': 'Naruto', 'h': '1'}) +
            field('461', {'t': 'Naruto, Konoha shinden'}),
      );

      expect(metadata!.seriesTitle, 'Naruto, Konoha shinden');
      expect(metadata.seriesNumber, 1);
    });

    test('a numbered collection wins over the number of the part', () async {
      final metadata = await parse(
        field('200', {'a': 'Blue lock', 'h': '4'}) +
            field('225', {'a': 'Blue lock', 'v': '3'}),
      );

      expect(metadata!.seriesTitle, 'Blue lock');
      expect(metadata.seriesNumber, 3);
    });

    test('461 wins over 225 when both are numbered', () async {
      final metadata = await parse(
        field('200', {'a': 'Droit devant'}) +
            field('225', {'a': 'One piece (collection)', 'v': '99'}) +
            field('461', {'t': 'One piece', 'v': '15'}),
      );

      expect(metadata!.seriesTitle, 'One piece');
      expect(metadata.seriesNumber, 15);
    });

    test('the 200 number wins over a 461 of the same series', () async {
      // Notice réelle : Fire Punch, édition Burning, tome 4 (ISBN
      // 9782820352958), dont le 461 garde le numéro du tome 3.
      final metadata = await parse(
        field('200', {'a': 'Fire Punch', 'h': '4'}) +
            field('205', {'a': 'Burning ed.'}) +
            field('225', {'a': 'Seinen'}) +
            field('461', {'t': 'Fire punch', 'v': '3'}),
      );

      expect(metadata!.seriesTitle, 'Fire punch');
      expect(metadata.seriesNumber, 4);
    });

    test('the 200 number wins even when the 225 repeats the 461', () async {
      // Notice dupliquée : le 225 a pu être recopié avec le 461.
      final metadata = await parse(
        field('200', {'a': 'Blue lock', 'h': '4'}) +
            field('225', {'a': 'Blue lock', 'v': '3'}) +
            field('461', {'t': 'Blue lock', 'v': '3'}),
      );

      expect(metadata!.seriesNumber, 4);
      expect(metadata.numberedInCollection, isFalse);
    });

    test('a numbered collection still wins over the part next to an unnumbered 461', () async {
      final metadata = await parse(
        field('200', {'a': 'Blue lock', 'h': '4'}) +
            field('225', {'a': 'Blue lock', 'v': '3'}) +
            field('461', {'t': 'Blue lock'}),
      );

      expect(metadata!.seriesTitle, 'Blue lock');
      expect(metadata.seriesNumber, 3);
      expect(metadata.numberedInCollection, isTrue);
    });

    test('a 200 number of another title leaves the 461 number', () async {
      final metadata = await parse(
        field('200', {'a': 'Naruto, Konoha shinden', 'h': '2'}) +
            field('461', {'t': 'Naruto', 'v': '73'}),
      );

      expect(metadata!.seriesTitle, 'Naruto');
      expect(metadata.seriesNumber, 73);
    });

    test(
      'the name comes from the 461 even when only a 225 is numbered',
      () async {
        final metadata = await parse(
          field('200', {'a': 'Droit devant'}) +
              field('225', {'a': 'One Piece. Édition originale', 'v': '15'}) +
              field('461', {'t': 'One piece'}),
        );

        expect(metadata!.seriesTitle, 'One piece');
        expect(metadata.seriesNumber, 15);
      },
    );

    test('a copyright 214 is the last resort for the year', () async {
      final metadata = await parse(
        field('200', {'a': 'Titre'}) +
            field('214', {'d': 'cop. 2018'}, ind2: '4') +
            field('214', {'c': 'Impr. PPO', 'd': '2019'}, ind2: '3'),
      );

      expect(metadata!.publishedDate, '2018');
      expect(metadata.publisher, isNull);
    });

    group('edition', () {
      test('the edition statement names the edition', () async {
        // L'Atelier des Sorciers 5, édition Grimoire (notice du 2026-12-07).
        final metadata = await parse(
          field('200', {'a': "L'Atelier des Sorciers", 'h': '5'}) +
              field('205', {'a': 'Éd. grimoire'}) +
              field('225', {'a': 'Pika Seinen'}),
        );

        expect(metadata!.edition, 'grimoire');
      });

      test('without 205, an edition carried by the collection', () async {
        final metadata = await parse(
          field('200', {'a': "L'Atelier des Sorciers", 'h': '4'}) +
              field('225', {'a': '[Pika Seinen]', 'i': 'Édition grimoire'}),
        );

        expect(metadata!.edition, 'grimoire');
      });

      test('the standard edition, or a collection part title: none', () async {
        // One Piece 105 : « Nouvelle édition française », l'édition courante.
        final standard = await parse(
          field('200', {'a': 'One piece', 'h': 'Tome [105]'}) +
              field('205', {'a': 'Nouvelle édition française'}),
        );
        final part = await parse(
          field('200', {'a': 'Dragon ball'}) +
              field('225', {'a': 'Club Dorothée', 'i': '3 aventures de...'}),
        );
        final none = await parse(field('200', {'a': 'Gachiakuta', 'h': '10'}));

        expect(standard!.edition, isNull);
        expect(part!.edition, isNull);
        expect(none!.edition, isNull);
      });
    });

    test('225 is used without a 461', () async {
      final metadata = await parse(
        field('200', {'a': 'Droit devant'}) +
            field('225', {'a': 'One piece', 'v': 'T. 15'}),
      );

      expect(metadata!.seriesTitle, 'One piece');
      expect(metadata.seriesNumber, 15);
    });

    test('a publisher collection with an ISSN is not a series', () async {
      final metadata = await parse(
        field('200', {'a': 'Droit devant'}) +
            field('225', {'a': 'Shonen manga', 'x': '1761-2268', 'v': '4'}),
      );

      expect(metadata!.seriesTitle, isNull);
      expect(metadata.seriesNumber, isNull);
    });

    test('a numbered series wins over an earlier unnumbered one', () async {
      final metadata = await parse(
        field('200', {'a': 'Droit devant'}) +
            field('225', {'a': 'Grand format'}) +
            field('225', {'a': 'One piece', 'v': '15'}),
      );

      expect(metadata!.seriesTitle, 'One piece');
      expect(metadata.seriesNumber, 15);
    });

    test('a series without a usable number keeps its name', () async {
      for (final number in ['10.5', '3-4', 'hors-série', '']) {
        final metadata = await parse(
          field('200', {'a': 'Droit devant'}) +
              field('461', {'t': 'One piece', 'v': number}),
        );

        expect(metadata!.seriesTitle, 'One piece', reason: number);
        expect(metadata.seriesNumber, isNull, reason: number);
      }
    });

    test('roman numerals in the volume subfield are read', () async {
      final metadata = await parse(
        field('200', {'a': 'Le Pays des Mers'}) +
            field('461', {'t': 'Les Passagers du vent', 'v': 'II'}),
      );

      expect(metadata!.seriesNumber, 2);
    });

    test(
      'authors: 700, 701 and 702, without translators or prefacers',
      () async {
        final metadata = await parse(
          field('200', {'a': 'Titre'}) +
              field('700', {'a': 'Oda', 'b': 'Eiichirō', '4': '070'}) +
              field('701', {'a': 'Toriyama', 'b': 'Akira'}) +
              field('702', {'a': 'Rabahi', 'b': 'Djamel', '4': '730'}) +
              field('702', {'a': 'Préface', 'b': 'Une', '4': '080'}) +
              field('702', {'a': 'Crip', '4': '440'}) +
              field('702', {'a': 'Oda', 'b': 'Eiichirō', '4': '070'}),
        );

        expect(metadata!.authors, ['Eiichirō Oda', 'Akira Toriyama', 'Crip']);
      },
    );

    test('publisher and year: 214 of publication wins over printing', () async {
      final metadata = await parse(
        field('200', {'a': 'Titre'}) +
            field('214', {'c': 'Impr. PPO', 'd': '2019'}, ind2: '3') +
            field('214', {'c': 'Dargaud', 'd': 'DL 2018'}, ind2: '0'),
      );

      expect(metadata!.publisher, 'Dargaud');
      expect(metadata.publishedDate, '2018');
    });

    test('publisher and year: 210 is the fallback', () async {
      final metadata = await parse(
        field('200', {'a': 'Titre'}) +
            field('210', {'a': 'Paris', 'c': 'Dupuis', 'd': 'cop. 1998'}),
      );

      expect(metadata!.publisher, 'Dupuis');
      expect(metadata.publishedDate, '1998');
    });

    test('a record without publication data has none', () async {
      final metadata = await parse(field('200', {'a': 'Titre'}));

      expect(metadata!.publisher, isNull);
      expect(metadata.publishedDate, isNull);
      expect(metadata.authors, isEmpty);
      expect(metadata.imageUrl, isNull);
    });

    test('a year is four digits', () async {
      final metadata = await parse(
        field('200', {'a': 'Titre'}) + field('210', {'c': 'X', 'd': 's.d.'}),
      );

      expect(metadata!.publishedDate, isNull);
    });

    test('drops non-sorting control characters and extra spaces', () async {
      final metadata = await parse(
        field('200', {'a': '\u0088Le\u0089  Petit   Prince'}),
      );

      expect(metadata!.title, 'Le Petit Prince');
    });

    test('keeps the first value of a repeated subfield', () async {
      final metadata = await parse(
        '${field('200', {'a': 'Un titre'})}'
        '<mxc:datafield tag="214" ind1=" " ind2="0">'
        '<mxc:subfield code="a">Paris</mxc:subfield>'
        '<mxc:subfield code="c">Dargaud</mxc:subfield>'
        '<mxc:subfield code="c">Autre</mxc:subfield>'
        '</mxc:datafield>',
      );

      expect(metadata!.publisher, 'Dargaud');
    });

    group('ISBN of the record', () {
      test('010 in ISBN-13 with hyphens matches', () async {
        final metadata = await parse(
          field('010', {'a': '978-2-7234-9260-7'}) + field('200', {'a': 'T'}),
        );

        expect(metadata, isNotNull);
      });

      test('010 in ISBN-10 matches the ISBN-13', () async {
        final metadata = await parse(
          field('010', {'a': '2-7234-9260-5'}) + field('200', {'a': 'T'}),
        );

        expect(metadata, isNotNull);
      });

      test('073 matches too', () async {
        final metadata = await parse(
          field('073', {'a': _isbn}) + field('200', {'a': 'T'}),
        );

        expect(metadata, isNotNull);
      });

      test('the right record is found when it is not the first', () async {
        final catalog = catalogAnswering(
          sruWithRecords([
            field('010', {'a': '978-2-205-07674-5'}) +
                field('200', {'a': 'Mauvais livre'}),
            field('010', {'a': '978-2-7234-9260-7'}) +
                field('200', {'a': 'Bon livre'}),
          ]),
        );

        expect((await catalog.fetchByIsbn(_isbn))!.title, 'Bon livre');
      });

      test('only records of another ISBN: null', () async {
        final catalog = catalogAnswering(
          sruWithRecords([
            field('010', {'a': '978-2-205-07674-5'}) + field('200', {'a': 'A'}),
            field('010', {'a': '978-2-205-08533-4'}) + field('200', {'a': 'B'}),
          ]),
        );

        expect(await catalog.fetchByIsbn(_isbn), isNull);
      });

      test(
        'the erroneous ISBN printed on the book (010 \$z) matches too',
        () async {
          final metadata = await parse(
            field('010', {'a': '978-2-205-07674-5', 'z': '978-2-7234-9260-7'}) +
                field('200', {'a': 'T'}),
          );

          expect(metadata, isNotNull);
        },
      );

      test('a record of another ISBN is ignored', () async {
        final metadata = await parse(
          field('010', {'a': '978-2-205-07674-5'}) + field('200', {'a': 'T'}),
        );

        expect(metadata, isNull);
      });

      test('no ISBN in the record: accepted', () async {
        expect(await parse(field('200', {'a': 'T'})), isNotNull);
      });
    });
  });

  group('failures', () {
    Future<Object?> failureOf(BnfCatalog catalog) async {
      try {
        await catalog.fetchByIsbn(_isbn);
      } on BookFailure catch (failure) {
        return failure;
      }
      return null;
    }

    test('no network: network', () async {
      final catalog = BnfCatalog(
        httpClient: MockClient(
          (_) async => throw http.ClientException('Failed host lookup'),
        ),
      );

      expect(await failureOf(catalog), BookFailure.network);
    });

    test('a timeout: network', () async {
      final catalog = BnfCatalog(
        httpClient: MockClient((_) async => throw TimeoutException('slow')),
      );

      expect(await failureOf(catalog), BookFailure.network);
    });

    test('a TLS failure: unavailable', () async {
      final catalog = BnfCatalog(
        httpClient: MockClient(
          (_) async => throw const HandshakeException('bad certificate'),
        ),
      );

      expect(await failureOf(catalog), BookFailure.unavailable);
    });

    test('any HTTP error, 429 included: unavailable', () async {
      for (final status in [400, 404, 429, 500, 503]) {
        final catalog = catalogReturning((_) => http.Response('', status));

        expect(
          await failureOf(catalog),
          BookFailure.unavailable,
          reason: '$status',
        );
      }
    });

    test('a body that is not XML: unavailable', () async {
      expect(
        await failureOf(catalogAnswering('<html><body>oops')),
        BookFailure.unavailable,
      );
      expect(await failureOf(catalogAnswering('')), BookFailure.unavailable);
    });

    test('XML that is not an SRU response: unavailable', () async {
      expect(
        await failureOf(catalogAnswering('<html><body/></html>')),
        BookFailure.unavailable,
      );
    });

    test('decodes UTF-8 even when the response names no charset', () async {
      final catalog = catalogReturning(
        (_) => http.Response.bytes(
          utf8.encode(fixture('bnf_one_piece_15.xml')),
          200,
          headers: {'content-type': 'text/xml'},
        ),
      );

      final metadata = await catalog.fetchByIsbn(_isbn);

      expect(metadata!.publisher, 'Glénat');
      expect(metadata.authors, ['Eiichirō Oda']);
    });

    test('an SRU diagnostic next to records is not fatal', () async {
      final catalog = catalogAnswering(
        sruWithRecords(
          [
            field('200', {'a': 'Bon livre'}),
          ],
          diagnostics:
              '<srw:diagnostics><diag:diagnostic><diag:uri>x</diag:uri>'
              '</diag:diagnostic></srw:diagnostics>',
        ),
      );

      expect((await catalog.fetchByIsbn(_isbn))!.title, 'Bon livre');
    });

    test('an SRU diagnostic: unavailable', () async {
      const body = '''
<?xml version="1.0"?>
<srw:searchRetrieveResponse xmlns:srw="http://www.loc.gov/zing/srw/" xmlns:diag="http://www.loc.gov/zing/srw/diagnostic/">
<srw:version>1.2</srw:version><srw:numberOfRecords>0</srw:numberOfRecords>
<srw:diagnostics><diag:diagnostic><diag:uri>info:srw/diagnostic/1/10</diag:uri></diag:diagnostic></srw:diagnostics>
</srw:searchRetrieveResponse>''';

      expect(await failureOf(catalogAnswering(body)), BookFailure.unavailable);
    });

    test('never reports a quota failure', () async {
      final catalog = catalogReturning((_) => http.Response('', 429));

      expect(await failureOf(catalog), isNot(BookFailure.quotaExceeded));
    });
  });

  group('publication date', () {
    Future<String?> dateOf(String d) async => (await catalogAnswering(
      sruWith(field('200', {'a': 'Titre'}) + field('214', {'d': d}, ind2: '0')),
    ).fetchByIsbn(_isbn))!.publishedDate;

    test('keeps the day and month a publisher deposited', () async {
      expect(await dateOf('23/09/2026'), '2026-09-23');
      expect(await dateOf('3/9/2026'), '2026-09-03');
      expect(await dateOf('09/2026'), '2026-09');
    });

    test('an impossible day keeps the year only', () async {
      expect(await dateOf('31/02/2026'), '2026');
      expect(await dateOf('12/13/2026'), '2026');
    });
  });

  group('searchVolume', () {
    test('asks for the series name and number in titles', () async {
      late Uri sent;
      final catalog = catalogReturning((request) {
        sent = request.url;
        return xml(fixture('bnf_no_record.xml'));
      });

      expect(await catalog.searchVolume('One Piece', 113), isEmpty);
      expect(sent.host, 'catalogue.bnf.fr');
      expect(sent.path, '/api/SRU');
      expect(sent.queryParameters['query'], 'bib.title all "One Piece 113"');
      expect(sent.queryParameters['recordSchema'], 'unimarcxchange');
      expect(sent.queryParameters['maximumRecords'], '20');
    });

    test('keeps words only: no CQL quote, mask or escape', () async {
      late Uri sent;
      final catalog = catalogReturning((request) {
        sent = request.url;
        return xml(fixture('bnf_no_record.xml'));
      });

      await catalog.searchVolume(r'Kaiju n° 8 "x"* \ ?^', 17);

      expect(sent.queryParameters['query'], 'bib.title all "Kaiju n 8 x 17"');
    });

    test('a name without a word, or no volume, asks nothing', () async {
      var calls = 0;
      final catalog = catalogReturning((_) {
        calls++;
        return xml(fixture('bnf_no_record.xml'));
      });

      expect(await catalog.searchVolume(' "*" ', 3), isEmpty);
      expect(await catalog.searchVolume('One Piece', -1), isEmpty);
      expect(calls, 0);
    });

    test('a volume 0 is searched', () async {
      late Uri sent;
      final catalog = catalogReturning((request) {
        sent = request.url;
        return xml(fixture('bnf_no_record.xml'));
      });

      await catalog.searchVolume('Jujutsu Kaisen', 0);

      expect(sent.queryParameters['query'], 'bib.title all "Jujutsu Kaisen 0"');
    });

    test('reads every record of a real answer, ISBN or not', () async {
      final records = await catalogAnswering(
        fixture('bnf_search_one_piece_113.xml'),
      ).searchVolume('One Piece', 113);

      // Le coffret, l'édition originale (métadonnées de l'éditeur, datées au
      // jour), et une notice sans rapport que la recherche ramène aussi.
      expect(records, hasLength(3));
      final original = records.singleWhere(
        (r) => r.title.contains('Édition originale'),
      );
      expect(original.title, 'One Piece - Édition originale - Tome 113');
      expect(original.publishedDate, '2026-09-23');
      // L'ISBN de la notice (010 $a) : un tome trouvé par son titre le garde.
      expect(original.isbn, '9782344071120');
    });

    test('One Piece 1: the Glénat volume, not the art book', () async {
      // Réponse réelle du 15 novembre 2026 : l'art-book « color walk 1 »,
      // un coffret, un roman Hachette et deux impressions du tome 1 sont
      // tous rattachés à « One piece » n° 1.
      final records = await catalogAnswering(
        fixture('bnf_search_one_piece_1.xml'),
      ).searchVolume('One piece', 1);

      final artBook = records.singleWhere((r) => r.subtitle == 'color walk');
      expect(artBook.numberedInCollection, isFalse);
      final chosen = backfillRecordOf(
        {'one piece'},
        1,
        records,
        publisher: 'Glénat',
      );
      expect(chosen?.title, 'Romance dawn');
      expect(chosen?.isbn, '9782723488525');
      expect(chosen?.numberedInCollection, isTrue);
      // Sans éditeur connu (série ajoutée à la main) : celui que la BnF cite
      // le plus pour ce tome, pas le roman Hachette plus récent.
      expect(
        backfillRecordOf({'one piece'}, 1, records)?.isbn,
        '9782723488525',
      );
    });

    test('an unreadable answer or an HTTP error is unavailable', () async {
      Future<Object?> failure(BnfCatalog catalog) async {
        try {
          await catalog.searchVolume('One Piece', 113);
        } on BookFailure catch (e) {
          return e;
        }
        return null;
      }

      expect(
        await failure(catalogAnswering('<html/>')),
        BookFailure.unavailable,
      );
      expect(
        await failure(catalogReturning((_) => http.Response('', 503))),
        BookFailure.unavailable,
      );
      expect(
        await failure(
          catalogReturning((_) => throw http.ClientException('offline')),
        ),
        BookFailure.network,
      );
    });
  });

  test('the provider builds the catalog on the shared HTTP client', () async {
    var calls = 0;
    final container = ProviderContainer.test(
      overrides: [
        httpClientProvider.overrideWithValue(
          MockClient((_) async {
            calls++;
            return xml(fixture('bnf_no_record.xml'));
          }),
        ),
      ],
    );

    expect(await container.read(bnfCatalogProvider).fetchByIsbn(_isbn), isNull);
    expect(calls, 1);
  });
}
