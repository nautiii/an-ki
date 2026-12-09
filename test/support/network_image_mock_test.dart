import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'network_image_mock.dart';

void main() {
  // `package:http` (IOClient) règle des champs de la requête et lit la
  // réponse : le faux client doit lui rendre le code d'état, sans exception.
  test('answers package:http requests with the mocked status', () async {
    await mockNetworkImages(() async {
      final client = http.Client();
      addTearDown(client.close);
      final response = await client.get(Uri.parse('https://example.test/a'));
      expect(response.statusCode, HttpStatus.ok);
      expect(response.bodyBytes, transparentPng);
    });
  });

  test('passes a failing status code through to package:http', () async {
    await mockNetworkImages(() async {
      final client = http.Client();
      addTearDown(client.close);
      final response = await client.post(
        Uri.parse('https://example.test/a'),
        body: 'x',
      );
      expect(response.statusCode, HttpStatus.notFound);
    }, statusCode: HttpStatus.notFound);
  });
}
