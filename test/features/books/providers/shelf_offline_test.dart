import 'dart:async';

import 'package:an_ki/core/services/network_status_service.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/providers/shelf_offline.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_providers.dart';

/// Dépôt dont le flux « depuis le cache » est piloté par le test.
// Fermé par chaque test (addTearDown).
class _CacheFeed extends FakeBookshelfRepository {
  // ignore: close_sinks
  final feed = StreamController<bool>.broadcast();

  @override
  Stream<bool> watchFromCache(String uid) => feed.stream;

  /// Ce que répond le serveur ; null : il ne répond jamais.
  bool? reachable = false;

  /// Erreur que lève la lecture sur le serveur, à la place de [reachable].
  Object? error;

  /// Lectures sur le serveur demandées.
  int probes = 0;

  @override
  Future<bool> reachesServer(String uid) {
    probes++;
    if (error case final error?) return Future.error(error);
    final answer = reachable;
    return answer == null ? Completer<bool>().future : Future.value(answer);
  }
}

void main() {
  const grace = ShelfOffline.grace;

  ProviderContainer makeContainer(
    BookshelfRepository repository, {
    String? uid = 'u1',
    Stream<bool>? device,
  }) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(repository),
        currentUidProvider.overrideWithValue(uid),
        networkStatusServiceProvider.overrideWithValue(
          FakeNetworkStatusService(device),
        ),
      ],
    );
    container.listen(shelfOfflineProvider, (_, _) {});
    return container;
  }

  testWidgets('is false at start', (tester) async {
    final container = makeContainer(RecordingBookshelfRepository());
    await tester.pump();

    expect(container.read(shelfOfflineProvider), isFalse);
  });

  testWidgets('stays false before the grace period of cache-only answers', (
    tester,
  ) async {
    final repository = RecordingBookshelfRepository()..offline = true;
    final container = makeContainer(repository);
    await tester.pump();

    await tester.pump(grace - const Duration(milliseconds: 100));

    expect(container.read(shelfOfflineProvider), isFalse);
    // Libère le minuteur de grâce avant la fin du test.
    container.dispose();
  });

  testWidgets('turns true after the grace period, false when back online', (
    tester,
  ) async {
    final repository = RecordingBookshelfRepository()..offline = true;
    final container = makeContainer(repository);
    await tester.pump();

    await tester.pump(grace + const Duration(milliseconds: 100));
    expect(container.read(shelfOfflineProvider), isTrue);

    repository.offline = false;
    await tester.pump();
    expect(container.read(shelfOfflineProvider), isFalse);
  });

  testWidgets('a server answer within the grace period cancels the wait', (
    tester,
  ) async {
    final repository = RecordingBookshelfRepository()..offline = true;
    final container = makeContainer(repository);
    await tester.pump();

    await tester.pump(const Duration(seconds: 1));
    repository.offline = false;
    await tester.pump(grace * 2);

    expect(container.read(shelfOfflineProvider), isFalse);
  });

  testWidgets('a failing stream is not offline', (tester) async {
    final repository = _CacheFeed();
    addTearDown(repository.feed.close);
    final container = makeContainer(repository);
    await tester.pump();

    repository.feed.add(true);
    await tester.pump(grace + const Duration(milliseconds: 100));
    expect(container.read(shelfOfflineProvider), isTrue);

    repository.feed.addError(Exception('boom'));
    await tester.pump();
    expect(container.read(shelfOfflineProvider), isFalse);
  });

  testWidgets('a failure during the grace period cancels the wait', (
    tester,
  ) async {
    final repository = _CacheFeed();
    addTearDown(repository.feed.close);
    final container = makeContainer(repository);
    await tester.pump();

    repository.feed.add(true);
    await tester.pump(const Duration(seconds: 1));
    repository.feed.addError(Exception('boom'));
    await tester.pump(grace * 2);

    expect(container.read(shelfOfflineProvider), isFalse);
  });

  testWidgets('a session change during the grace period cancels it', (
    tester,
  ) async {
    final repository = RecordingBookshelfRepository()..offline = true;
    final uid = NotifierProvider<_Uid, String?>(_Uid.new);
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(repository),
        currentUidProvider.overrideWith((ref) => ref.watch(uid)),
        networkStatusServiceProvider.overrideWithValue(
          FakeNetworkStatusService(),
        ),
      ],
    );
    container.listen(shelfOfflineProvider, (_, _) {});
    await tester.pump();

    await tester.pump(const Duration(seconds: 1));
    container.read(uid.notifier).change(null);
    await tester.pump(grace * 2);

    expect(container.read(shelfOfflineProvider), isFalse);
  });

  testWidgets('cache only while the server answers: no banner', (tester) async {
    final repository = _CacheFeed()..reachable = true;
    addTearDown(repository.feed.close);
    final container = makeContainer(repository);
    await tester.pump();

    repository.feed.add(true);
    await tester.pump(grace + const Duration(milliseconds: 100));
    expect(repository.probes, 1);
    expect(container.read(shelfOfflineProvider), isFalse);

    // Toujours sur le cache : une attente deux fois plus longue, une autre
    // lecture.
    await tester.pump(grace);
    expect(repository.probes, 1);
    await tester.pump(grace);
    expect(repository.probes, 2);
    expect(container.read(shelfOfflineProvider), isFalse);

    // Le serveur ne répond plus : hors ligne.
    repository.reachable = false;
    await tester.pump(grace * 4);
    expect(container.read(shelfOfflineProvider), isTrue);
  });

  testWidgets('probes slow down to one every two minutes', (tester) async {
    final repository = _CacheFeed()..reachable = true;
    addTearDown(repository.feed.close);
    final container = makeContainer(repository);
    await tester.pump();

    repository.feed.add(true);
    // 10 s, puis 20, 40, 80 et 120 s d'attente : 5 lectures en 4 min 30.
    for (var i = 0; i < 27; i++) {
      await tester.pump(grace);
    }
    expect(repository.probes, 5);
    expect(container.read(shelfOfflineProvider), isFalse);
    container.dispose();
  });

  testWidgets('a probe failing otherwise counts as offline', (tester) async {
    final repository = _CacheFeed()..error = StateError('boom');
    addTearDown(repository.feed.close);
    final container = makeContainer(repository);
    await tester.pump();

    repository.feed.add(true);
    await tester.pump(grace + const Duration(milliseconds: 100));

    expect(container.read(shelfOfflineProvider), isTrue);
  });

  testWidgets('a probe of the account left never sets the next one', (
    tester,
  ) async {
    final repository = _CacheFeed()..reachable = null;
    addTearDown(repository.feed.close);
    final uid = NotifierProvider<_Uid, String?>(_Uid.new);
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        bookshelfRepositoryProvider.overrideWithValue(repository),
        currentUidProvider.overrideWith((ref) => ref.watch(uid)),
        networkStatusServiceProvider.overrideWithValue(
          FakeNetworkStatusService(),
        ),
      ],
    );
    container.listen(shelfOfflineProvider, (_, _) {});
    await tester.pump();

    repository.feed.add(true);
    await tester.pump(grace + const Duration(milliseconds: 100));
    expect(repository.probes, 1);
    container.read(uid.notifier).change('u2');
    await tester.pump();
    await tester.pump(ShelfOffline.probeTimeout * 2);

    expect(container.read(shelfOfflineProvider), isFalse);
    container.dispose();
  });

  testWidgets('a server that never answers is offline after the timeout', (
    tester,
  ) async {
    final repository = _CacheFeed()..reachable = null;
    addTearDown(repository.feed.close);
    final container = makeContainer(repository);
    await tester.pump();

    repository.feed.add(true);
    await tester.pump(grace + const Duration(milliseconds: 100));
    expect(container.read(shelfOfflineProvider), isFalse);

    await tester.pump(ShelfOffline.probeTimeout);
    expect(container.read(shelfOfflineProvider), isTrue);
  });

  testWidgets('a server answer from the stream drops a pending probe', (
    tester,
  ) async {
    final repository = _CacheFeed()..reachable = null;
    addTearDown(repository.feed.close);
    final container = makeContainer(repository);
    await tester.pump();

    repository.feed.add(true);
    await tester.pump(grace + const Duration(milliseconds: 100));
    repository.feed.add(false);
    await tester.pump(ShelfOffline.probeTimeout * 2);

    expect(container.read(shelfOfflineProvider), isFalse);
  });

  testWidgets('signed out, it is false', (tester) async {
    final repository = RecordingBookshelfRepository()..offline = true;
    final container = makeContainer(repository, uid: null);
    await tester.pump();

    await tester.pump(grace * 2);

    expect(container.read(shelfOfflineProvider), isFalse);
  });

  group('with the phone network state (Android)', () {
    const settle = ShelfOffline.settle;

    /// L'état du téléphone, poussé par le test.
    late StreamController<bool> network;

    setUp(() => network = StreamController<bool>.broadcast());
    tearDown(() => network.close());

    testWidgets('offline after the settle delay, back at once online', (
      tester,
    ) async {
      final repository = _CacheFeed();
      addTearDown(repository.feed.close);
      final container = makeContainer(repository, device: network.stream);
      await tester.pump();
      network.add(true);
      await tester.pump();

      network.add(false);
      await tester.pump(settle - const Duration(milliseconds: 100));
      expect(container.read(shelfOfflineProvider), isFalse);

      await tester.pump(const Duration(milliseconds: 200));
      expect(container.read(shelfOfflineProvider), isTrue);

      network.add(true);
      await tester.pump();
      expect(container.read(shelfOfflineProvider), isFalse);
      // Jamais de lecture sur le serveur : le téléphone sait.
      expect(repository.probes, 0);
    });

    testWidgets('offline when it starts listening: the banner at once', (
      tester,
    ) async {
      final container = makeContainer(
        RecordingBookshelfRepository(),
        device: network.stream,
      );
      await tester.pump();

      network.add(false);
      await tester.pump();

      expect(container.read(shelfOfflineProvider), isTrue);
    });

    testWidgets('a short loss (Wi-Fi to mobile data) shows nothing', (
      tester,
    ) async {
      final container = makeContainer(
        RecordingBookshelfRepository(),
        device: network.stream,
      );
      await tester.pump();
      network.add(true);
      await tester.pump();

      network.add(false);
      await tester.pump(const Duration(seconds: 1));
      network.add(true);
      await tester.pump(settle * 2);

      expect(container.read(shelfOfflineProvider), isFalse);
    });

    testWidgets('ignores the shelf cache: online stays online', (tester) async {
      final repository = RecordingBookshelfRepository()..offline = true;
      final container = makeContainer(repository, device: network.stream);
      await tester.pump();

      network.add(true);
      await tester.pump(ShelfOffline.grace * 3);

      expect(container.read(shelfOfflineProvider), isFalse);
    });

    testWidgets('a failing state shows no banner', (tester) async {
      final container = makeContainer(
        RecordingBookshelfRepository(),
        device: network.stream,
      );
      await tester.pump();
      network.add(false);
      await tester.pump(settle * 2);
      expect(container.read(shelfOfflineProvider), isTrue);

      network.addError(StateError('canal'));
      await tester.pump();

      expect(container.read(shelfOfflineProvider), isFalse);
    });

    testWidgets('out of session, false without listening', (tester) async {
      final container = makeContainer(
        RecordingBookshelfRepository(),
        uid: null,
        device: network.stream,
      );
      await tester.pump();

      expect(network.hasListener, isFalse);
      expect(container.read(shelfOfflineProvider), isFalse);
    });

    testWidgets('a pending banner is dropped with the provider', (
      tester,
    ) async {
      final container = makeContainer(
        RecordingBookshelfRepository(),
        device: network.stream,
      );
      await tester.pump();
      network.add(true);
      await tester.pump();
      network.add(false);
      await tester.pump();

      container.dispose();
      await tester.pump(settle * 2);

      expect(network.hasListener, isFalse);
    });
  });
}

class _Uid extends Notifier<String?> {
  @override
  String? build() => 'u1';

  void change(String? uid) => state = uid;
}
