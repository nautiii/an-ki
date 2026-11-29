import 'dart:io';
import 'dart:typed_data';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/core/providers/http_client_provider.dart';
import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

const _bnf =
    'https://catalogue.bnf.fr/couverture?appName=NE&idArk=ark:/12148/cb1&couverture=1';
const _anilist = 'https://s4.anilist.co/file/cover/bx1.jpg';

/// Une image JPEG de [width] × [height] px, de pixels variés (lourde).
Uint8List jpeg(int width, int height) {
  final image = img.Image(width: width, height: height);
  for (final pixel in image) {
    pixel
      ..r = (pixel.x * 7 + pixel.y * 3) % 256
      ..g = (pixel.x * pixel.y) % 256
      ..b = (pixel.y * 11) % 256;
  }
  return img.encodeJpg(image, quality: 95);
}

http.Response image(Uint8List bytes) =>
    http.Response.bytes(bytes, 200, headers: {'content-type': 'image/jpeg'});

void main() {
  late Directory folder;
  late List<http.BaseRequest> requests;
  var now = DateTime(2026, 11, 29, 10);

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('covers_test');
    requests = [];
    now = DateTime(2026, 11, 29, 10);
  });
  tearDown(() => folder.delete(recursive: true));

  CoverStore storeAnswering(
    http.Response Function(http.Request request) answer, {
    int maxBytes = 100 * 1024 * 1024,
    Future<Directory> Function()? directory,
  }) => CoverStore(
    httpClient: MockClient((request) async {
      requests.add(request);
      return answer(request);
    }),
    clock: () => now,
    directory: directory ?? () async => folder,
    maxBytes: maxBytes,
  );

  List<File> kept() => folder.listSync().whereType<File>().toList();

  group('load', () {
    test('downloads once, then reads the copy on the phone', () async {
      final small = jpeg(40, 60);
      final store = storeAnswering((_) => image(small));

      expect(await store.load(_anilist), small);
      expect(kept(), hasLength(1));

      // Une autre session (nouvelle instance) lit le disque, sans réseau.
      final again = storeAnswering((_) => throw StateError('no network'));
      expect(await again.load(_anilist), small);
      expect(requests, hasLength(1));
    });

    test('a heavy cover is kept reduced to 480 px wide', () async {
      final big = jpeg(600, 900);
      expect(big.length, greaterThan(100 * 1024));
      final store = storeAnswering((_) => image(big));

      final loaded = await store.load(_bnf);

      final decoded = img.decodeImage(loaded!)!;
      expect(decoded.width, CoverStore.coverWidth);
      expect(decoded.height, 720);
      expect(loaded.length, lessThan(big.length));
      expect(kept().single.lengthSync(), loaded.length);
    });

    test(
      'an answer that is no image is not asked again this session',
      () async {
        final store = storeAnswering(
          (_) => http.Response(
            '<html>',
            500,
            headers: {'content-type': 'text/html'},
          ),
        );

        expect(await store.load(_bnf), isNull);
        expect(await store.load(_bnf), isNull);
        expect(await store.fetch(_bnf), isFalse);
        expect(requests, hasLength(1));
        expect(kept(), isEmpty);
      },
    );

    test('a 200 that is not an image type is no image', () async {
      final store = storeAnswering(
        (_) => http.Response('{}', 200, headers: {'content-type': 'text/json'}),
      );

      expect(await store.load(_anilist), isNull);
    });

    test('a passing refusal (503, 429) is asked again', () async {
      var status = 503;
      final small = jpeg(40, 60);
      final store = storeAnswering(
        (_) => status == 200
            ? image(small)
            : http.Response('', status, headers: {'content-type': 'text/html'}),
      );

      expect(await store.fetch(_bnf), isNull);
      status = 429;
      expect(await store.exists(_bnf), isNull);
      status = 200;
      expect(await store.fetch(_bnf), isTrue);
    });

    test('a heavy answer that does not decode is no image', () async {
      final broken = Uint8List.fromList([
        0xFF, 0xD8, 0xFF, 0xE0, //
        for (var i = 0; i < 200 * 1024; i++) i % 251,
      ]);
      final store = storeAnswering((_) => image(broken));

      expect(await store.fetch(_bnf), isFalse);
      expect(await store.load(_bnf), isNull);
      expect(requests, hasLength(1));
    });

    test('an address that is not a web one is never asked', () async {
      final store = storeAnswering((_) => image(jpeg(40, 60)));

      expect(await store.load('not a url'), isNull);
      expect(await store.fetch('file:///cover.jpg'), isFalse);
      expect(await store.exists('/relative.jpg'), isFalse);
      expect(requests, isEmpty);
    });

    test('fetch says when the network failed', () async {
      final store = storeAnswering((_) => throw http.ClientException('off'));

      expect(await store.fetch(_bnf), isNull);
    });

    test('a network failure is asked again next time', () async {
      var fail = true;
      final small = jpeg(40, 60);
      final store = storeAnswering((_) {
        if (fail) throw http.ClientException('offline');
        return image(small);
      });

      expect(await store.load(_anilist), isNull);
      fail = false;
      expect(await store.load(_anilist), small);
      expect(requests, hasLength(2));
    });

    test('the same address asked twice at once leaves once', () async {
      final store = storeAnswering((_) => image(jpeg(40, 60)));

      final both = await Future.wait([
        store.load(_anilist),
        store.load(_anilist),
      ]);

      expect(both[0], both[1]);
      expect(requests, hasLength(1));
    });

    test('without a folder, images are downloaded and not kept', () async {
      final small = jpeg(40, 60);
      final store = storeAnswering(
        (_) => image(small),
        directory: () async => throw const FileSystemException('none'),
      );

      expect(await store.load(_anilist), small);
      expect(await store.load(_anilist), small);
      expect(requests, hasLength(2));
    });

    test('past the limit, the least recently seen images leave', () async {
      final small = jpeg(40, 60);
      final store = storeAnswering(
        (_) => image(small),
        maxBytes: small.length * 3,
      );

      for (final name in ['1', '2', '3']) {
        await store.load('https://a/$name.jpg');
      }
      // Revue plus tard (l'horloge passe la date d'écriture) : la plus
      // récente.
      now = DateTime(2030);
      await store.load('https://a/1.jpg');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      // Une quatrième dépasse la limite : on revient aux trois quarts.
      await store.load('https://a/4.jpg');
      // La première, relue du disque, n'est pas redemandée.
      expect(requests.map((r) => r.url.path), [
        '/1.jpg',
        '/2.jpg',
        '/3.jpg',
        '/4.jpg',
      ]);

      requests.clear();
      final next = storeAnswering((_) => image(small));
      for (final name in ['1', '2', '3', '4']) {
        await next.load('https://a/$name.jpg');
      }
      expect(requests.map((r) => r.url.path), ['/2.jpg', '/3.jpg']);
    });
  });

  group('exists', () {
    test('asks the head only: true for an image, false otherwise', () async {
      final store = storeAnswering(
        (request) => request.url.path.contains('none')
            ? http.Response('', 500, headers: {'content-type': 'text/html'})
            : http.Response('', 200, headers: {'content-type': 'image/jpeg'}),
      );

      expect(await store.exists(_bnf), isTrue);
      expect(await store.exists('https://catalogue.bnf.fr/none'), isFalse);
      expect(requests.map((r) => r.method), ['HEAD', 'HEAD']);
    });

    test('a network failure is unknown', () async {
      final store = storeAnswering((_) => throw http.ClientException('off'));

      expect(await store.exists(_bnf), isNull);
    });
  });

  test('the BnF is asked one request at a time', () async {
    var running = 0;
    var most = 0;
    final store = CoverStore(
      httpClient: MockClient((request) async {
        running++;
        most = running > most ? running : most;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        running--;
        return http.Response('', 200, headers: {'content-type': 'image/jpeg'});
      }),
      clock: () => now,
      directory: () async => folder,
    );

    await Future.wait([
      store.exists('https://catalogue.bnf.fr/a'),
      store.exists('https://catalogue.bnf.fr/b'),
      store.exists('https://catalogue.bnf.fr/c'),
    ]);

    expect(most, 1);
  });

  test('reduceCover keeps small images and refuses what is no image', () {
    final small = jpeg(300, 450);
    expect(reduceCover(small), same(small));
    expect(reduceCover(Uint8List.fromList([1, 2, 3])), isNull);
  });

  test('the provider builds the store on the shared client and clock', () {
    final container = ProviderContainer.test(
      overrides: [
        httpClientProvider.overrideWithValue(
          MockClient((_) async {
            return http.Response('', 404);
          }),
        ),
        clockProvider.overrideWithValue(() => now),
      ],
    );

    expect(container.read(coverStoreProvider), isA<CoverStore>());
  });
}
