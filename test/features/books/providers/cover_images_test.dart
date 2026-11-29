import 'dart:io';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:an_ki/features/books/providers/cover_images.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../../support/network_image_mock.dart';

void main() {
  test('covers load through the phone cache', () async {
    final folder = await Directory.systemTemp.createTemp('covers_provider');
    addTearDown(() => folder.delete(recursive: true));
    final store = CoverStore(
      httpClient: MockClient(
        (_) async => http.Response.bytes(
          transparentPng,
          200,
          headers: {'content-type': 'image/png'},
        ),
      ),
      clock: DateTime.now,
      directory: () async => folder,
    );
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        coverStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(DateTime.now),
      ],
    );

    final load = container.read(coverLoaderProvider);

    expect(await load('https://img/a.png'), transparentPng);
  });
}
