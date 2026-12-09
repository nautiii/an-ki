import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show debugNetworkImageHttpClientProvider;

/// Runs [body] with an [HttpClient] that answers every request with a tiny
/// transparent PNG, so widgets using `Image.network` / `NetworkImage` can be
/// pumped without real network access. Another [statusCode] makes every
/// image fail to load.
///
/// Un `http.Client()` de `package:http` créé dans [body] reçoit la même
/// réponse ; un test de catalogue remplace plutôt `httpClientProvider` par un
/// `MockClient`.
Future<T> mockNetworkImages<T>(
  Future<T> Function() body, {
  int statusCode = HttpStatus.ok,
}) async {
  final client = _FakeHttpClient(statusCode);
  if (statusCode == HttpStatus.ok) {
    return HttpOverrides.runZoned(body, createHttpClient: (_) => client);
  }
  // NetworkImage garde le client créé pour sa première image : la réponse
  // en échec passe par son crochet de débogage, le temps de [body].
  debugNetworkImageHttpClientProvider = () => client;
  try {
    return await HttpOverrides.runZoned(body, createHttpClient: (_) => client);
  } finally {
    debugNetworkImageHttpClientProvider = null;
  }
}

// 1x1 transparent PNG.
final Uint8List transparentPng = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, //
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, //
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82, //
]);

class _FakeHttpClient implements HttpClient {
  _FakeHttpClient(this._statusCode);

  final int _statusCode;

  @override
  bool autoUncompress = true;
  @override
  Duration? connectionTimeout;
  @override
  Duration idleTimeout = const Duration(seconds: 15);
  @override
  int? maxConnectionsPerHost;
  @override
  String? userAgent;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _FakeHttpClientRequest(_statusCode);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeHttpClientRequest(_statusCode);

  @override
  void close({bool force = false}) {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientRequest implements HttpClientRequest {
  _FakeHttpClientRequest(this._statusCode);

  final int _statusCode;

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  // Champs que l'`IOClient` de `package:http` règle avant d'envoyer.
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  int contentLength = -1;
  @override
  bool persistentConnection = true;

  // `IOClient` envoie le corps par `pipe`, qui appelle `addStream` puis `close`.
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();

  @override
  void abort([Object? exception, StackTrace? stackTrace]) {}

  @override
  Future<HttpClientResponse> close() async =>
      _FakeHttpClientResponse(_statusCode);

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientResponse implements HttpClientResponse {
  _FakeHttpClientResponse(this.statusCode);

  @override
  final int statusCode;
  @override
  int get contentLength => transparentPng.length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  // Lus par l'`IOClient` de `package:http` pour bâtir sa réponse.
  @override
  final HttpHeaders headers = _FakeHttpHeaders();
  @override
  bool get isRedirect => false;
  @override
  List<RedirectInfo> get redirects => const [];
  @override
  bool get persistentConnection => false;
  @override
  String get reasonPhrase => '';

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable(<List<int>>[transparentPng]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  noSuchMethod(Invocation invocation) {}
}
