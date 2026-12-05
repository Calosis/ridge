import 'dart:convert';
import 'dart:io';

import 'package:ridge/api/transport/public_http_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late PublicHttpClient client;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    client = PublicHttpClient();
  });

  tearDown(() async {
    client.close();
    await server.close(force: true);
  });

  Future<List<int>> get(String path, {int maxBytes = 1024}) => client.get(
    Uri.http('127.0.0.1:${server.port}', path),
    timeout: const Duration(seconds: 2),
    maxBytes: maxBytes,
    unavailableMessage: 'Feed unavailable',
  );

  test(
    'public feed follows redirects and returns the original UTF-8 bytes',
    () async {
      server.listen((request) async {
        if (request.uri.path == '/start') {
          await request.response.redirect(Uri(path: '/feed'));
          return;
        }
        request.response.add(utf8.encode('Résidence'));
        await request.response.close();
      });

      expect(utf8.decode(await get('/start')), 'Résidence');
    },
  );

  test('public feed rejects oversized and non-200 responses', () async {
    server.listen((request) async {
      if (request.uri.path == '/unavailable') {
        request.response.statusCode = HttpStatus.serviceUnavailable;
      }
      request.response.add(List.filled(8, 0));
      await request.response.close();
    });

    final unavailable = isA<FormatException>().having(
      (error) => error.message,
      'message',
      'Feed unavailable',
    );
    await expectLater(get('/large', maxBytes: 4), throwsA(unavailable));
    await expectLater(get('/unavailable'), throwsA(unavailable));
    expect(await get('/exact', maxBytes: 8), hasLength(8));
  });
}
