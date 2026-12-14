import 'dart:async';

import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/anilist_catalog.dart';
import 'package:an_ki/features/books/data/bnf_catalog.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:an_ki/features/books/data/google_books_catalog.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/domain/volume_guess.dart';
import 'package:an_ki/features/books/domain/volume_identification.dart';
import 'package:an_ki/features/books/providers/volume_lookup.dart';
import 'package:an_ki/features/books/widgets/pending_completer.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';
import '../../../support/test_harness.dart';

const _isbn = '9782344059562';

IdentifiedVolume _found(String isbn) => IdentifiedVolume(
  isbn: isbn,
  metadata: const BookMetadata(title: 'One Piece', authors: ['Eiichirō Oda']),
  guess: const VolumeGuess(
    seriesName: 'One Piece',
    number: 1,
    confidence: GuessConfidence.high,
  ),
);

final _pending = Volume(
  id: _isbn,
  isbn: _isbn,
  title: '',
  authors: const [],
  lookup: LookupState.pending,
  addedAt: DateTime(2026, 11, 9),
);

void main() {
  late RecordingBookshelfRepository repository;

  late RecordingBnfCatalog bnf;

  late RecordingAniListCatalog aniList;

  late RecordingCoverStore covers;

  Future<void> mount(
    WidgetTester tester,
    RecordingVolumeLookup lookup, {
    bool tickers = true,
    bool checkReleases = false,
    List<Volume> volumes = const [],
    GoogleBooksCatalog? google,
    ValueListenable<bool>? shown,
    Map<String, BookMetadata> byIsbn = const {},
  }) async {
    repository = RecordingBookshelfRepository(
      series: [
        const Series(
          id: 's1',
          name: 'One Piece',
          keys: ['one piece'],
          complete: false,
        ),
      ],
      volumes: [_pending, ...volumes],
    );
    bnf = RecordingBnfCatalog(const {}, byIsbn);
    aniList = RecordingAniListCatalog();
    covers = RecordingCoverStore(answer: true);
    final completer = PendingCompleter(
      checkReleases: checkReleases,
      child: const Text('Contenu'),
    );
    await tester.pumpHarness(
      TickerMode(
        enabled: tickers,
        child: shown == null
            ? completer
            : ValueListenableBuilder<bool>(
                valueListenable: shown,
                builder: (_, visible, _) =>
                    visible ? completer : const SizedBox.shrink(),
              ),
      ),
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(repository),
        volumeLookupProvider.overrideWithValue(lookup),
        bnfCatalogProvider.overrideWithValue(bnf),
        aniListCatalogProvider.overrideWithValue(aniList),
        coverStoreProvider.overrideWithValue(covers),
        googleBooksCatalogProvider.overrideWithValue(
          google ?? RecordingGoogleBooksCatalog(),
        ),
        currentUidProvider.overrideWithValue('fake-uid'),
      ],
    );
    await tester.pumpAndSettle();
  }

  Future<void> resume(WidgetTester tester) async {
    // Les transitions légales, une à une : l'app part en arrière-plan puis
    // revient.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('mounting completes the pending volumes, once', (tester) async {
    final lookup = RecordingVolumeLookup(found: _found);

    await mount(tester, lookup);

    expect(find.text('Contenu'), findsOneWidget);
    expect(lookup.lookedUp, [_isbn]);
    expect(repository.volumes.single.lookup, LookupState.found);
  });

  testWidgets('an app resume runs another pass', (tester) async {
    // Hors ligne au départ : le tome reste en attente, la reprise le retente.
    final lookup = RecordingVolumeLookup(failure: BookFailure.network);
    await mount(tester, lookup);
    expect(lookup.lookedUp, [_isbn]);

    await resume(tester);

    expect(lookup.lookedUp, [_isbn, _isbn]);
  });

  testWidgets('a hidden tab does not run a pass on resume', (tester) async {
    final lookup = RecordingVolumeLookup(failure: BookFailure.network);
    await mount(tester, lookup, tickers: false);
    final before = lookup.lookedUp.length;

    await resume(tester);

    expect(lookup.lookedUp, hasLength(before));
  });

  testWidgets('a network failure leaves the volume pending', (tester) async {
    final lookup = RecordingVolumeLookup(failure: BookFailure.network);

    await mount(tester, lookup);

    expect(repository.volumes.single.lookup, LookupState.pending);
  });

  testWidgets('only the shelf checks the release dates', (tester) async {
    final lookup = RecordingVolumeLookup(failure: BookFailure.network);

    await mount(tester, lookup);
    expect(bnf.asked, isEmpty);
    expect(aniList.asked, isEmpty);
  });

  testWidgets('the shelf looks up the series artwork on opening, once', (
    tester,
  ) async {
    final lookup = RecordingVolumeLookup(failure: BookFailure.network);
    await mount(tester, lookup, checkReleases: true);
    expect(aniList.asked, ['One Piece']);

    await resume(tester);

    // Rien trouvé, mais cherché : la reprise ne la redemande pas.
    expect(aniList.asked, ['One Piece']);
    expect(repository.series.single.artwork?.forName, 'One Piece');
  });

  testWidgets('an incomplete volume is asked again on opening, once', (
    tester,
  ) async {
    final lookup = RecordingVolumeLookup(
      found: (isbn) => IdentifiedVolume(
        isbn: isbn,
        metadata: const BookMetadata(
          title: 'Droit devant !!',
          authors: [],
          imageUrl: 'https://catalogue.bnf.fr/couverture?idArk=ark:/12148/cb1',
          publishedDate: '2013-05-02',
        ),
      ),
    );
    await mount(
      tester,
      lookup,
      checkReleases: true,
      volumes: [
        Volume(
          id: 'v1',
          isbn: '9782723492607',
          seriesId: 's1',
          number: 15,
          title: 'Droit devant !!',
          authors: const [],
          publishedDate: '2013',
          lookup: LookupState.found,
          addedAt: DateTime(2026, 11, 8),
        ),
      ],
    );
    expect(lookup.lookedUp, contains('9782723492607'));
    final refreshed = repository.completedVolumes.single;
    expect(refreshed.imageUrl, contains('couverture'));
    expect(refreshed.publishedDate, '2013-05-02');
    expect(refreshed.seriesId, 's1');
    expect(refreshed.coverCheckedAt, isNotNull);

    // Puis les couvertures de l'étagère se préparent : celle que le
    // rattrapage vient d'écrire.
    expect(covers.fetched, [refreshed.imageUrl]);

    lookup.lookedUp.clear();
    await resume(tester);

    expect(lookup.lookedUp, isNot(contains('9782723492607')));
  });

  testWidgets('only the shelf prepares the covers', (tester) async {
    final lookup = RecordingVolumeLookup(found: _found);

    await mount(
      tester,
      lookup,
      volumes: [
        Volume(
          id: 'v1',
          isbn: '9782723492607',
          seriesId: 's1',
          number: 15,
          title: 'Droit devant !!',
          authors: const [],
          imageUrl: 'https://c/15.jpg',
          lookup: LookupState.found,
          addedAt: DateTime(2026, 11, 8),
        ),
      ],
    );

    expect(covers.fetched, isEmpty);
  });

  testWidgets('another page does not ask the incomplete volumes again', (
    tester,
  ) async {
    final lookup = RecordingVolumeLookup(found: _found);

    await mount(
      tester,
      lookup,
      volumes: [
        Volume(
          id: 'v1',
          isbn: '9782723492607',
          seriesId: 's1',
          number: 15,
          title: 'Droit devant !!',
          authors: const [],
          publishedDate: '2013',
          lookup: LookupState.found,
          addedAt: DateTime(2026, 11, 8),
        ),
      ],
    );

    expect(lookup.lookedUp, [_isbn]);
    expect(repository.completedVolumes, isEmpty);
  });

  testWidgets('leaving the shelf during a pass ends it quietly', (
    tester,
  ) async {
    final lookup = _HeldLookup();
    final shown = ValueNotifier(true);
    addTearDown(shown.dispose);
    await mount(tester, lookup, checkReleases: true, shown: shown);
    expect(lookup.lookedUp, [_isbn]);

    // La déconnexion démonte l'onglet : l'éditeur est libéré pendant que la
    // recherche attend encore sa réponse.
    shown.value = false;
    await tester.pumpAndSettle();
    lookup.answer.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(repository.volumes.first.lookup, LookupState.pending);
  });

  testWidgets('the shelf checks the release dates on opening and resume', (
    tester,
  ) async {
    final lookup = RecordingVolumeLookup(failure: BookFailure.network);
    await mount(tester, lookup, checkReleases: true);
    // Une série sans tome : son prochain est le 1.
    expect(bnf.asked, [('One Piece', 1)]);

    await resume(tester);

    // Vérifiée une fois par session : la reprise ne la redemande pas.
    expect(bnf.asked, [('One Piece', 1)]);
  });

  testWidgets('the shelf reads the series edition before its releases', (
    tester,
  ) async {
    const isbn = '9782344000001';
    final lookup = RecordingVolumeLookup(failure: BookFailure.network);
    await mount(
      tester,
      lookup,
      checkReleases: true,
      volumes: [
        Volume(
          id: isbn,
          seriesId: 's1',
          number: 1,
          isbn: isbn,
          title: 'One Piece - Tome 1',
          authors: const [],
          lookup: LookupState.found,
          addedAt: DateTime(2026, 11, 9),
        ),
      ],
      byIsbn: {
        isbn: const BookMetadata(
          title: 'One Piece',
          authors: [],
          edition: 'grimoire',
        ),
      },
    );

    expect(bnf.askedIsbns, [isbn]);
    expect(repository.series.single.edition?.name, 'grimoire');
    // La vérification des sorties cherche déjà dans cette édition.
    expect(bnf.asked, [('one piece grimoire', 2)]);
  });
}

/// Recherche qui attend [answer] avant de répondre : une passe reste en
/// cours tant que le test ne la libère pas.
class _HeldLookup extends RecordingVolumeLookup {
  _HeldLookup() : super(found: _found);

  final answer = Completer<void>();

  @override
  Future<IdentifiedVolume?> lookUp(String isbn, {bool urgent = false}) async {
    lookedUp.add(isbn);
    await answer.future;
    return found?.call(isbn);
  }
}
