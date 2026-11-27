import 'dart:async';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/data/google_books_catalog.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/providers/volume_cover.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

final _now = DateTime(2026, 11, 14, 9);

Volume _volume(String id, String isbn, {int day = 1, String? imageUrl}) =>
    Volume(
      id: id,
      isbn: isbn,
      title: 'One Piece',
      authors: const [],
      imageUrl: imageUrl,
      lookup: LookupState.found,
      addedAt: DateTime(2026, 11, day),
    );

class _Google extends Fake implements GoogleBooksCatalog {
  final answers = <String, BookMetadata>{};
  final asked = <String>[];
  BookFailure? failure;
  Future<void>? gate;

  @override
  Future<BookMetadata?> fetchByIsbn(String isbn) async {
    asked.add(isbn);
    if (gate case final gate?) await gate;
    if (failure case final failure?) throw failure;
    return answers[isbn];
  }
}

void main() {
  late RecordingBookshelfRepository shelf;
  late _Google google;

  ProviderContainer makeContainer() {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(shelf),
        googleBooksCatalogProvider.overrideWithValue(google),
        currentUidProvider.overrideWithValue('u1'),
        clockProvider.overrideWithValue(() => _now),
      ],
    );
    container.listen(volumeCoverLookupProvider, (_, _) {});
    return container;
  }

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  setUp(() {
    shelf = RecordingBookshelfRepository(
      volumes: [
        _volume('a', '9782344059562', day: 2),
        _volume('b', '9782723492607'),
      ],
    );
    google = _Google();
  });

  test('writes the image Google Books gives', () async {
    google.answers['9782344059562'] = const BookMetadata(
      title: 'One Piece',
      authors: [],
      imageUrl: 'https://a/1.jpg',
    );
    final container = makeContainer();

    await container
        .read(volumeCoverLookupProvider.notifier)
        .illustrateMissing();
    await flush();

    expect(google.asked, ['9782344059562', '9782723492607']);
    expect(shelf.covers.first, ('a', 'https://a/1.jpg', _now));
  });

  test('writes only the check date when Google Books has no image', () async {
    google.answers['9782344059562'] = const BookMetadata(
      title: 'One Piece',
      authors: [],
      imageUrl: '',
    );
    final container = makeContainer();

    await container
        .read(volumeCoverLookupProvider.notifier)
        .illustrateMissing();
    await flush();

    expect(shelf.covers, [('a', null, _now), ('b', null, _now)]);
  });

  test('a network failure stops the pass and writes nothing', () async {
    google.failure = BookFailure.network;
    final container = makeContainer();
    final lookup = container.read(volumeCoverLookupProvider.notifier);

    await lookup.illustrateMissing();
    await flush();

    expect(google.asked, ['9782344059562']);
    expect(shelf.covers, isEmpty);

    // Retenté à la passe suivante.
    google.failure = null;
    await lookup.illustrateMissing();
    expect(google.asked, hasLength(3));
  });

  test('a volume removed during the lookup is not written', () async {
    final gate = Completer<void>();
    google.gate = gate.future;
    final container = makeContainer();

    final pass = container
        .read(volumeCoverLookupProvider.notifier)
        .illustrateMissing();
    await flush();
    await shelf.deleteVolumes('u1', ['a']);
    await flush();
    gate.complete();
    await pass;
    await flush();

    expect(shelf.covers.map((c) => c.$1), ['b']);
  });

  test('a second pass in the session asks nothing again', () async {
    final container = makeContainer();
    final lookup = container.read(volumeCoverLookupProvider.notifier);

    await lookup.illustrateMissing();
    await lookup.illustrateMissing();

    expect(google.asked, hasLength(2));
  });
}
