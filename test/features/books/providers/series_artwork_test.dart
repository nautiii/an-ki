import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/anilist_catalog.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/series_artwork.dart';
import 'package:an_ki/features/books/domain/shelf_failure.dart';
import 'package:an_ki/features/books/providers/series_artwork.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

final _now = DateTime(2026, 11, 14, 9);

Series _series(String id, String name, {SeriesArtwork? artwork}) => Series(
  id: id,
  name: name,
  keys: [name.toLowerCase()],
  complete: false,
  artwork: artwork,
);

const _onePiece = ArtworkCandidate(
  titles: ['ONE PIECE', 'One Piece'],
  imageUrl: 'https://a/op.jpg',
);

void main() {
  late RecordingBookshelfRepository shelf;
  late RecordingAniListCatalog aniList;
  late RecordingCoverStore covers;

  ProviderContainer makeContainer({String? uid = 'u1', Override? session}) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(shelf),
        aniListCatalogProvider.overrideWithValue(aniList),
        coverStoreProvider.overrideWithValue(covers),
        session ?? currentUidProvider.overrideWithValue(uid),
        clockProvider.overrideWithValue(() => _now),
      ],
    );
    container.listen(seriesArtworkLookupProvider, (_, _) {});
    return container;
  }

  SeriesArtworkLookup lookupOf(ProviderContainer container) =>
      container.read(seriesArtworkLookupProvider.notifier);

  /// Laisse partir les écritures non attendues.
  Future<void> flush() => Future<void>.delayed(Duration.zero);

  SeriesArtwork? artworkOf(String id) =>
      shelf.series.singleWhere((s) => s.id == id).artwork;

  setUp(() {
    shelf = RecordingBookshelfRepository(
      series: [_series('op', 'One Piece'), _series('bs', 'Blacksad')],
    );
    aniList = RecordingAniListCatalog({
      'One Piece': [_onePiece],
    });
    covers = RecordingCoverStore(answer: true);
  });

  test('stores the matching artwork, or the miss, for each series', () async {
    final container = makeContainer();

    await lookupOf(container).illustrateMissing();
    await flush();

    expect(aniList.asked, ['One Piece', 'Blacksad']);
    expect(
      artworkOf('op'),
      SeriesArtwork(
        url: 'https://a/op.jpg',
        forName: 'One Piece',
        checkedAt: _now,
        endChecked: true,
      ),
    );
    expect(
      artworkOf('bs'),
      SeriesArtwork(forName: 'Blacksad', checkedAt: _now, endChecked: true),
    );
  });

  test('the image is on the phone before its address is written', () async {
    final container = makeContainer();

    await lookupOf(container).illustrateMissing();
    await flush();

    expect(covers.fetched, ['https://a/op.jpg']);
    expect(covers.kept, {'https://a/op.jpg'});
  });

  test('an address that serves no image is a miss', () async {
    covers = RecordingCoverStore();
    final container = makeContainer();

    await lookupOf(container).illustrateMissing();
    await flush();

    expect(
      artworkOf('op'),
      SeriesArtwork(forName: 'One Piece', checkedAt: _now, endChecked: true),
    );
  });

  test('the image not downloaded (network): nothing written, the pass '
      'stops and the next one asks again', () async {
    covers = RecordingCoverStore(answer: null);
    final container = makeContainer();

    await lookupOf(container).illustrateMissing();
    await flush();

    expect(aniList.asked, ['One Piece']);
    expect(artworkOf('op'), isNull);

    covers = RecordingCoverStore(answer: true);
    final next = makeContainer();
    await lookupOf(next).illustrateMissing();
    await flush();
    expect(artworkOf('op')?.url, 'https://a/op.jpg');
  });

  test('a series already illustrated is not asked again', () async {
    shelf = RecordingBookshelfRepository(
      series: [
        _series(
          'op',
          'One Piece',
          artwork: SeriesArtwork(
            url: 'https://a/op.jpg',
            forName: 'One Piece',
            checkedAt: DateTime(2026),
            lastVolume: 100,
            endChecked: true,
          ),
        ),
      ],
    );
    final container = makeContainer();

    await lookupOf(container).illustrateMissing();

    expect(aniList.asked, isEmpty);
  });

  test('a finished work keeps its last volume', () async {
    shelf = RecordingBookshelfRepository(
      series: [_series('tg', 'Tokyo Ghoul')],
    );
    aniList = RecordingAniListCatalog({
      'Tokyo Ghoul': [
        const ArtworkCandidate(
          titles: ['Tokyo Ghoul:re'],
          imageUrl: 'https://a/re.jpg',
          lastVolume: 16,
          countsVolumes: true,
        ),
        const ArtworkCandidate(
          titles: ['Tokyo Ghoul'],
          imageUrl: 'https://a/tg.jpg',
          lastVolume: 14,
          countsVolumes: true,
        ),
      ],
    });
    final container = makeContainer();

    await lookupOf(container).illustrateMissing();
    await flush();

    expect(artworkOf('tg')?.url, 'https://a/tg.jpg');
    expect(artworkOf('tg')?.lastVolume, 14);
    expect(artworkOf('tg')?.endChecked, isTrue);
  });

  test('an image found before is asked once for the end of the work: '
      'kept as it is, not downloaded again', () async {
    final before = SeriesArtwork(
      url: 'https://a/old.jpg',
      forName: 'Tokyo Ghoul',
      checkedAt: DateTime(2026),
    );
    shelf = RecordingBookshelfRepository(
      series: [_series('tg', 'Tokyo Ghoul', artwork: before)],
    );
    aniList = RecordingAniListCatalog({
      'Tokyo Ghoul': [
        const ArtworkCandidate(
          titles: ['Tokyo Ghoul'],
          imageUrl: 'https://a/old.jpg',
          lastVolume: 14,
          countsVolumes: true,
        ),
      ],
    });
    final container = makeContainer();

    await lookupOf(container).illustrateMissing();
    await flush();

    expect(covers.fetched, isEmpty);
    expect(
      artworkOf('tg'),
      SeriesArtwork(
        url: 'https://a/old.jpg',
        forName: 'Tokyo Ghoul',
        checkedAt: _now,
        lastVolume: 14,
        endChecked: true,
      ),
    );
  });

  test('asked again, AniList matching nothing now: the image stays', () async {
    shelf = RecordingBookshelfRepository(
      series: [
        _series(
          'bs',
          'Blacksad',
          artwork: SeriesArtwork(
            url: 'https://a/bs.jpg',
            forName: 'Blacksad',
            checkedAt: DateTime(2026),
          ),
        ),
      ],
    );
    final container = makeContainer();

    await lookupOf(container).illustrateMissing();
    await flush();

    expect(aniList.asked, ['Blacksad']);
    expect(artworkOf('bs')?.url, 'https://a/bs.jpg');
    expect(artworkOf('bs')?.endChecked, isTrue);
  });

  test('a second pass in the session asks nothing again', () async {
    // Écriture refusée : la série reste sans image, mais n'est pas redemandée.
    shelf = RecordingBookshelfRepository(
      series: [_series('op', 'One Piece'), _series('bs', 'Blacksad')],
      failure: ShelfFailure.denied,
    );
    final container = makeContainer();

    await lookupOf(container).illustrateMissing();
    await flush();
    await lookupOf(container).illustrateMissing();

    expect(aniList.asked, ['One Piece', 'Blacksad']);
  });

  test('the first catalog failure stops the pass', () async {
    aniList.failure = BookFailure.network;
    final container = makeContainer();

    await lookupOf(container).illustrateMissing();
    await flush();

    expect(aniList.asked, ['One Piece']);
    expect(artworkOf('op'), isNull);

    // Hors ligne, rien n'est marqué : la passe suivante la redemande.
    aniList.failure = null;
    await lookupOf(container).illustrateMissing();
    expect(aniList.asked, ['One Piece', 'One Piece', 'Blacksad']);
  });

  test('only one pass runs at a time', () async {
    final gate = Completer<void>();
    aniList.gate = gate.future;
    final container = makeContainer();

    final first = lookupOf(container).illustrateMissing();
    await lookupOf(container).illustrateMissing();
    gate.complete();
    await first;

    expect(aniList.asked, ['One Piece', 'Blacksad']);
  });

  test('a series renamed during the lookup is not written', () async {
    final gate = Completer<void>();
    aniList.gate = gate.future;
    shelf = RecordingBookshelfRepository(series: [_series('op', 'One Piece')]);
    final container = makeContainer();

    final pass = lookupOf(container).illustrateMissing();
    await flush();
    await shelf.renameSeries('u1', 'op', name: 'One Pièce', key: 'one piece');
    await flush();
    gate.complete();
    await pass;
    await flush();

    expect(artworkOf('op'), isNull);

    // Le nouveau nom est cherché à la passe suivante.
    await lookupOf(container).illustrateMissing();
    expect(aniList.asked, ['One Piece', 'One Pièce']);
  });

  test(
    'an image found before stays, even when AniList serves another',
    () async {
      shelf = RecordingBookshelfRepository(
        series: [
          _series(
            'op',
            'One Piece',
            artwork: SeriesArtwork(
              url: 'https://a/old.jpg',
              forName: 'One Piece',
              checkedAt: DateTime(2026),
            ),
          ),
        ],
      );
      final container = makeContainer();

      await lookupOf(container).illustrateMissing();
      await flush();

      expect(covers.fetched, isEmpty);
      expect(artworkOf('op')?.url, 'https://a/old.jpg');
      expect(artworkOf('op')?.endChecked, isTrue);
    },
  );

  test('keys merged in during the lookup that change only the end of the '
      'work: written at the next pass', () async {
    const ghoul = ArtworkCandidate(
      titles: ['Tokyo Ghoul'],
      imageUrl: 'https://a/tg.jpg',
      lastVolume: 14,
      countsVolumes: true,
    );
    final gate = Completer<void>();
    aniList = RecordingAniListCatalog({
      'Ghoul': [
        const ArtworkCandidate(
          titles: ['Ghoul', 'Tokyo Ghoul: Days'],
          imageUrl: 'https://a/tg.jpg',
        ),
        ghoul,
      ],
    })..gate = gate.future;
    shelf = RecordingBookshelfRepository(series: [_series('g', 'Ghoul')]);
    final container = makeContainer();

    final pass = lookupOf(container).illustrateMissing();
    await flush();
    // La même image, mais la fusion fait de « Tokyo Ghoul » un titre de la
    // série : sa fin n'est plus celle de la recherche.
    await shelf.mergeSeries(
      'u1',
      sourceId: 'tg',
      targetId: 'g',
      keys: ['tokyo ghoul'],
    );
    await flush();
    gate.complete();
    await pass;
    await flush();

    expect(artworkOf('g'), isNull);
  });

  test('keys merged in during the lookup: written at the next pass', () async {
    const titans = ArtworkCandidate(
      titles: ['Shingeki no Kyojin'],
      imageUrl: 'https://a/snk.jpg',
    );
    final gate = Completer<void>();
    aniList = RecordingAniListCatalog({
      'Titans': [titans],
    })..gate = gate.future;
    shelf = RecordingBookshelfRepository(series: [_series('t', 'Titans')]);
    final container = makeContainer();

    final pass = lookupOf(container).illustrateMissing();
    await flush();
    // Une fusion apporte le titre japonais : l'œuvre trouvée devient la
    // bonne, mais pas avec les clés de la recherche.
    await shelf.mergeSeries(
      'u1',
      sourceId: 'snk',
      targetId: 't',
      keys: ['shingeki no kyojin'],
    );
    await flush();
    gate.complete();
    await pass;
    await flush();

    expect(artworkOf('t'), isNull);

    await lookupOf(container).illustrateMissing();
    await flush();
    expect(artworkOf('t')?.url, 'https://a/snk.jpg');
  });

  test(
    'a series renamed after a pass is asked again by its new name',
    () async {
      final container = makeContainer();
      await lookupOf(container).illustrateMissing();
      await flush();

      await shelf.renameSeries(
        'u1',
        'bs',
        name: 'Blacksad 2',
        key: 'blacksad 2',
      );
      await flush();
      await lookupOf(container).illustrateMissing();

      // Le nouveau nom, puis l'ancien (sa clé) : rien ne correspond.
      expect(aniList.asked, [
        'One Piece',
        'Blacksad',
        'Blacksad 2',
        'blacksad',
      ]);
    },
  );

  test('a series renamed after its image was found keeps it', () async {
    final container = makeContainer();
    await lookupOf(container).illustrateMissing();
    await flush();

    await shelf.renameSeries(
      'u1',
      'op',
      name: 'One Piece (Glénat)',
      key: 'one piece glenat',
    );
    await flush();
    await lookupOf(container).illustrateMissing();
    await flush();

    expect(aniList.asked, ['One Piece', 'Blacksad']);
    expect(artworkOf('op')?.url, _onePiece.imageUrl);
  });

  test('AniList failing under a former name: nothing written, the pass '
      'stops', () async {
    aniList = RecordingAniListCatalog()
      ..failuresByName = {'one piece': BookFailure.network};
    shelf = RecordingBookshelfRepository(
      series: [
        const Series(
          id: 'op',
          name: 'Mon One Piece',
          keys: ['one piece', 'mon one piece'],
          complete: false,
        ),
        _series('bs', 'Blacksad'),
      ],
    );
    final container = makeContainer();

    await lookupOf(container).illustrateMissing();
    await flush();

    expect(aniList.asked, ['Mon One Piece', 'one piece']);
    expect(artworkOf('op'), isNull);
    expect(artworkOf('bs'), isNull);
  });

  test('a name AniList does not know: its former names are asked', () async {
    // « Atelier des Sorcières : Edition Grimoire » : AniList ne le connaît
    // pas, mais l'ancien nom de la série, si.
    aniList = RecordingAniListCatalog({
      'one piece': [_onePiece],
    });
    shelf = RecordingBookshelfRepository(
      series: [
        const Series(
          id: 'op',
          name: 'Mon One Piece',
          keys: ['one piece', 'mon one piece'],
          complete: false,
        ),
      ],
    );
    final container = makeContainer();

    await lookupOf(container).illustrateMissing();
    await flush();

    expect(aniList.asked, ['Mon One Piece', 'one piece']);
    expect(artworkOf('op')?.url, _onePiece.imageUrl);
    expect(artworkOf('op')?.forName, 'Mon One Piece');
  });

  test('another account signed in meanwhile: nothing written', () async {
    final gate = Completer<void>();
    aniList.gate = gate.future;
    final container = makeContainer(
      session: currentUidProvider.overrideWith(
        (ref) => ref.watch(_uidProvider),
      ),
    );

    final pass = lookupOf(container).illustrateMissing();
    await flush();
    expect(aniList.asked, ['One Piece']);
    container.read(_uidProvider.notifier).set('u2');
    gate.complete();
    await pass;
    await flush();

    expect(aniList.asked, ['One Piece']);
    expect(shelf.series.map((s) => s.artwork), [isNull, isNull]);
  });

  test('signed out, nothing is asked', () async {
    final container = makeContainer(uid: null);

    await lookupOf(container).illustrateMissing();

    expect(aniList.asked, isEmpty);
  });
}

class _Uid extends Notifier<String?> {
  @override
  String? build() => 'u1';

  void set(String? uid) => state = uid;
}

final _uidProvider = NotifierProvider<_Uid, String?>(_Uid.new);
