import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/transport/buffered_request.dart';
import 'package:ridge/api/transport/reading.dart';

final _uri = Uri.parse('https://example.test/a');
const _soon = Duration(seconds: 5);

void main() {
  setUp(() => readPauses = usualReadPauses);

  test('A read that breaks off is asked once more', () async {
    var asked = 0;
    final client = MockClient((_) async {
      if (++asked == 1) throw http.ClientException('Connection closed');
      return http.Response('fine', 200);
    });
    final reply = await sendBufferedRequest(
      client,
      'GET',
      _uri,
      timeout: _soon,
      configure: (request) => request.headers['Accept'] = 'text/plain',
    );
    expect((reply.body, asked), ('fine', 2));
  });

  test('After four attempts it gives up', () async {
    var asked = 0;
    final client = MockClient((_) async {
      asked++;
      throw http.ClientException('No network');
    });
    await expectLater(
      sendBufferedRequest(client, 'GET', _uri, timeout: _soon),
      throwsA(isA<http.ClientException>()),
    );
    expect(asked, 4);
  });

  test('Several dead connections in a row do not make it fail', () async {
    var asked = 0;
    final client = MockClient((_) async {
      if (++asked < 4) throw http.ClientException('Connection closed');
      return http.Response('fine', 200);
    });
    final reply = await sendBufferedRequest(
      client,
      'GET',
      _uri,
      timeout: _soon,
    );
    expect((reply.body, asked), ('fine', 4));
  });

  test('It is not asked again after its deadline', () async {
    var asked = 0;
    final client = MockClient((_) async {
      asked++;
      throw http.ClientException('No network');
    });
    await expectLater(
      sendBufferedRequest(
        client,
        'GET',
        _uri,
        timeout: const Duration(milliseconds: 100),
      ),
      throwsA(isA<TimeoutException>()),
    );
    final before = asked;
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(asked, before);
  });

  test('Losing the connection is noticed, and getting it back too', () async {
    var online = false;
    final noticed = <bool>[];
    void note() => noticed.add(Connection.instance.lost);
    Connection.instance.addListener(note);
    addTearDown(() => Connection.instance.removeListener(note));
    final client = MockClient(
      (_) async => online
          ? http.Response('fine', 200)
          : throw http.ClientException('No network'),
    );
    Future<void> ask() =>
        sendBufferedRequest(client, 'GET', _uri, timeout: _soon);

    await expectLater(ask(), throwsA(isA<http.ClientException>()));
    expect(noticed, [true]);
    online = true;
    await ask();
    await ask();
    expect(noticed, [true, false]);
  });

  test('A change is sent once, whatever happens', () async {
    var asked = 0;
    final client = MockClient((_) async {
      asked++;
      throw http.ClientException('Connection closed');
    });
    await expectLater(
      sendBufferedRequest(client, 'POST', _uri, timeout: _soon),
      throwsA(isA<http.ClientException>()),
    );
    expect(asked, 1);
  });

  test('An answer of the server is not asked again', () async {
    var asked = 0;
    final client = MockClient((_) async {
      asked++;
      return http.Response('busy', 503);
    });
    final reply = await sendBufferedRequest(
      client,
      'GET',
      _uri,
      timeout: _soon,
    );
    expect((reply.statusCode, asked), (503, 1));
  });

  test('one service that is gone does not look like coming back online', () {
    fakeAsync((time) {
      final noticed = <bool>[];
      void note() => noticed.add(Connection.instance.lost);
      Connection.instance.addListener(note);

      void ask({required bool answers}) {
        readAgain(
          () async => answers ? 1 : throw http.ClientException('No way'),
          stopped: () => false,
        ).then<void>((_) {}, onError: (_) {});
        time.elapse(const Duration(milliseconds: 100));
      }

      for (var i = 0; i < 20; i++) {
        ask(answers: false);
        ask(answers: true);
      }
      expect(noticed, [true, false, true]);

      time.elapse(const Duration(seconds: 10));
      ask(answers: true);
      expect(noticed, [true, false, true, false]);
      Connection.instance.removeListener(note);
    });
  });
}
