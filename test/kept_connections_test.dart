import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/transport/buffered_request.dart';
import 'package:ridge/api/transport/reading.dart';

/// A server on this computer that says which connection a request came over.
class _Server {
  _Server._(this._socket) {
    _socket.listen((connection) {
      final number = ++connections;
      open.add(number);
      final came = StringBuffer();
      connection.listen(
        (bytes) {
          came.write(utf8.decode(bytes));
          final head = '$came'.split('\r\n\r\n');
          if (head.length < 2) return;
          final length = RegExp(
            r'content-length: (\d+)',
            caseSensitive: false,
          ).firstMatch(head.first);
          if (head[1].length < int.parse(length?[1] ?? '0')) return;

          came.clear();
          asked.add((head.first.split(' ').first, number));
          if (dead.contains(number)) return connection.destroy();
          final body = answer;
          connection.write(
            'HTTP/1.1 200 OK\r\ncontent-length: ${body.length}\r\n\r\n$body',
          );
        },
        onDone: () {
          open.remove(number);
          connection.destroy();
        },
        onError: (_) => open.remove(number),
      );
    });
  }

  static Future<_Server> start() async =>
      _Server._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));

  final ServerSocket _socket;
  int connections = 0;
  final open = <int>{};

  /// What was asked, and over which connection.
  final asked = <(String, int)>[];

  /// Connections that break off as soon as somebody uses them.
  final dead = <int>{};
  String answer = 'fine';

  Uri get address => Uri.parse('http://127.0.0.1:${_socket.port}/a');

  Future<void> stop() => _socket.close();

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }
}

/// Leads every address to one server.
class _AllTo extends HttpOverrides {
  _AllTo(this.server);

  final _Server server;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (_, _, _) =>
            Socket.startConnect('127.0.0.1', server.address.port);
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late _Server server;
  late http.Client client;

  setUp(() async {
    HttpOverrides.global = null;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    server = await _Server.start();
    client = keptBetweenTaps();
  });
  tearDown(() async {
    client.close();
    await server.stop();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  Future<String> ask(String method) async => (await sendBufferedRequest(
    client,
    method,
    server.address,
    timeout: const Duration(seconds: 5),
  )).body;

  test('Reads share a connection, and what is sent once has its own', () async {
    await ask('GET');
    await ask('GET');
    await ask('POST');
    await ask('GET');
    expect(server.asked, [('GET', 1), ('GET', 1), ('POST', 2), ('GET', 1)]);
  });

  test('Other services share one kind, for a moment', () async {
    client.close();
    client = keptBriefly();
    await ask('GET');
    await ask('POST');
    expect(server.asked, [('GET', 1), ('POST', 1)]);
  });

  test('A pause closes what was kept, and a return opens it again', () async {
    await ask('GET');
    expect(server.open, {1});
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await ask('GET');
    expect(server.connections, 1, reason: 'a glance at the notifications');

    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await server.until(() => server.open.isEmpty);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await ask('GET');
    await ask('GET');
    expect(server.asked.last, ('GET', 2));
    expect(server.connections, 2);
  });

  test('A read on a dead connection is asked again on a new one', () async {
    // Three at once leave three connections behind.
    await Future.wait([ask('GET'), ask('GET'), ask('GET')]);
    expect(server.connections, 3);
    server.dead.addAll([1, 2, 3]);
    expect(await ask('GET'), 'fine');
    expect(server.asked.length, 5, reason: 'one attempt in vain, no more');
    expect(server.asked.last.$2, 4);
  });

  test('A change never goes over a kept connection, nor twice', () async {
    await ask('GET');
    server.dead.addAll([1, 2]);
    await expectLater(ask('POST'), throwsA(isA<http.ClientException>()));
    expect(server.asked, [('GET', 1), ('POST', 2)]);
  });

  test('Closing the client closes everything it kept', () async {
    await ask('GET');
    await ask('POST');
    expect(server.open, {1, 2});
    client.close();
    await server.until(() => server.open.isEmpty);
    await expectLater(ask('GET'), throwsA(isA<http.ClientException>()));
    expect(server.connections, 2);
  });

  test('What the graph of Amathuba is asked counts as a read', () async {
    HttpOverrides.global = _AllTo(server);
    server.answer = '{"data":{}}';
    FlutterSecureStorage.setMockInitialValues({
      'amathuba.mobile.oauth.v1': jsonEncode({
        'access': 'own-access',
        'refresh': 'own-refresh',
        'expires': '2099-01-01T00:00:00Z',
      }),
    });
    final amathuba = AmathubaClient();
    await amathuba.restore();
    Future<void> question() =>
        amathuba.graphql('query A { a }', const {}, operationName: 'A');

    await question();
    await question();
    server.dead.add(1);
    await question();
    expect(server.asked, [('POST', 1), ('POST', 1), ('POST', 1), ('POST', 2)]);
  });
}
