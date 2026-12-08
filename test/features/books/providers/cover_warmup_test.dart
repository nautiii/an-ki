import 'dart:async';

import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:an_ki/features/books/domain/cover_warmup.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/providers/cover_warmup.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

const _onePiece = Series(
  id: 's1',
  name: 'One Piece',
  keys: ['one piece'],
  complete: false,
);

Volume _volume(int number) => Volume(
  id: 'v$number',
  seriesId: 's1',
  number: number,
  title: 'One Piece',
  authors: const [],
  imageUrl: 'https://c/$number.jpg',
  lookup: LookupState.found,
  addedAt: DateTime(2026, 12),
);

void main() {
  late RecordingBookshelfRepository shelf;
  late RecordingCoverStore covers;

  late ProviderSubscription<void> subscription;

  ProviderContainer makeContainer({String? uid = 'u1', Override? session}) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(shelf),
        coverStoreProvider.overrideWithValue(covers),
        session ?? currentUidProvider.overrideWithValue(uid),
      ],
    );
    subscription = container.listen(coverWarmupProvider, (_, _) {});
    return container;
  }

  CoverWarmup warmupOf(ProviderContainer container) =>
      container.read(coverWarmupProvider.notifier);

  setUp(() {
    shelf = RecordingBookshelfRepository(
      series: const [_onePiece],
      volumes: [_volume(1), _volume(2), _volume(3)],
    );
    covers = RecordingCoverStore(answer: true);
  });

  test('downloads what the phone lacks, in order, nothing else', () async {
    covers = RecordingCoverStore(answer: true, kept: {'https://c/3.jpg'});
    final container = makeContainer();

    await warmupOf(container).warmCovers();

    expect(covers.fetched, ['https://c/2.jpg', 'https://c/1.jpg']);
  });

  test('at most so many downloads per opening', () async {
    shelf = RecordingBookshelfRepository(
      series: const [_onePiece],
      volumes: [
        for (var n = 1; n <= coverWarmupsPerOpening + 5; n++) _volume(n),
      ],
    );
    final container = makeContainer();

    await warmupOf(container).warmCovers();

    expect(covers.fetched, hasLength(coverWarmupsPerOpening));
  });

  test('the first network failure stops the pass', () async {
    covers = RecordingCoverStore(answer: null);
    final container = makeContainer();

    await warmupOf(container).warmCovers();

    expect(covers.fetched, ['https://c/3.jpg']);
  });

  test('an address that is no image does not stop the pass', () async {
    covers = RecordingCoverStore(
      answers: {'https://c/3.jpg': false},
      answer: true,
    );
    final container = makeContainer();

    await warmupOf(container).warmCovers();

    expect(covers.fetched, [
      'https://c/3.jpg',
      'https://c/2.jpg',
      'https://c/1.jpg',
    ]);
  });

  test('addresses known as no image are not counted', () async {
    shelf = RecordingBookshelfRepository(
      series: const [_onePiece],
      volumes: [
        for (var n = 1; n <= coverWarmupsPerOpening + 5; n++) _volume(n),
      ],
    );
    // Les cinq premières de l'ordre (les plus hauts numéros) sont mortes.
    covers.missing = {
      for (
        var n = coverWarmupsPerOpening + 1;
        n <= coverWarmupsPerOpening + 5;
        n++
      )
        'https://c/$n.jpg',
    };
    final container = makeContainer();

    await warmupOf(container).warmCovers();

    expect(covers.fetched, hasLength(coverWarmupsPerOpening));
    expect(covers.fetched, isNot(contains('https://c/25.jpg')));
    expect(covers.fetched.last, 'https://c/1.jpg');
  });

  test('another account signed in meanwhile: the pass stops', () async {
    final gate = Completer<void>();
    covers.gate = gate;
    final container = makeContainer(
      session: currentUidProvider.overrideWith(
        (ref) => ref.watch(_uidProvider),
      ),
    );

    final pass = warmupOf(container).warmCovers();
    await pumpEventQueue();
    expect(covers.fetched, hasLength(1));
    container.read(_uidProvider.notifier).set('u2');
    gate.complete();
    await pass;

    expect(covers.fetched, hasLength(1));
  });

  test('the shelf closed meanwhile: the pass stops', () async {
    final gate = Completer<void>();
    covers.gate = gate;
    final container = makeContainer();

    final pass = warmupOf(container).warmCovers();
    await pumpEventQueue();
    expect(covers.fetched, hasLength(1));
    subscription.close();
    await container.pump();
    gate.complete();
    await pass;

    expect(covers.fetched, hasLength(1));
  });

  test('one pass at a time', () async {
    final container = makeContainer();

    await (
      warmupOf(container).warmCovers(),
      warmupOf(container).warmCovers(),
    ).wait;

    expect(covers.fetched, hasLength(3));
  });

  test('signed out, nothing is asked', () async {
    final container = makeContainer(uid: null);

    await warmupOf(container).warmCovers();

    expect(covers.fetched, isEmpty);
  });
}

class _Uid extends Notifier<String?> {
  @override
  String? build() => 'u1';

  void set(String? uid) => state = uid;
}

final _uidProvider = NotifierProvider<_Uid, String?>(_Uid.new);
