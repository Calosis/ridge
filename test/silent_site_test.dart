import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/api/documents/public_documents.dart';
import 'package:ridge/api/transport/public_http_client.dart';
import 'package:ridge/data/documents/ridge_document.dart';
import 'package:ridge/data/freshness.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/trouble.dart';

import 'support/paper_fixtures.dart';

/// UCT's site lets a request wait for ten seconds and more now and then, and
/// answers the next one at once. Here a server on this computer does the same
/// under UCT's name, with Ridge's own connections.
void main() {
  late HttpServer server;

  /// What reached the server: the path, and the connection it came by.
  late List<(String, int)> asked;
  late List<HttpRequest> silent;

  setUp(() async {
    PublicDocuments.forgetRobots();
    secondAsk = const Duration(milliseconds: 150);
    asked = [];
    silent = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    HttpOverrides.global = _Here(server.port);
  });

  tearDown(() async {
    HttpOverrides.global = null;
    secondAsk = usualSecondAsk;
    await server.close(force: true);
  });

  /// Answers with what [answer] says for a path and how often it was asked for.
  /// Null is silence.
  void site(_Reply? Function(String path, int time) answer) {
    final times = <String, int>{};
    server.listen((request) async {
      final path = request.uri.path;
      asked.add((path, request.connectionInfo!.remotePort));
      final reply = answer(path, times[path] = (times[path] ?? 0) + 1);
      if (reply == null) return silent.add(request);

      if (reply.after > Duration.zero) await Future<void>.delayed(reply.after);
      final response = request.response..statusCode = reply.status;
      reply.headers.forEach(response.headers.set);
      response.add(reply.body);
      await response.close().catchError((_) {});
    });
  }

  List<String> paths() => [for (final (path, _) in asked) path];

  PublicHttpClient client() {
    final client = PublicHttpClient();
    addTearDown(client.close);
    return client;
  }

  Future<PublicReply> fetch(
    String path, {
    PublicHttpClient? by,
    bool askTwice = true,
    Duration timeout = const Duration(seconds: 5),
    Duration? silence,
    int maxBytes = 5000,
  }) => (by ?? client()).fetch(
    Uri.https('uct.ac.za', path),
    allows: (host) => host == 'uct.ac.za',
    timeout: timeout,
    silence: silence,
    maxBytes: maxBytes,
    askTwice: askTwice,
  );

  Matcher late() => throwsA(isA<TimeoutException>());

  group('A page', () {
    test('that answers is asked for once', () async {
      site((_, _) => _Reply('Hours'));
      expect(utf8.decode((await fetch('/hours')).bytes), 'Hours');
      await Future<void>.delayed(secondAsk * 2);
      expect(paths(), ['/hours']);
    });

    test('that stays silent is asked again on another connection', () async {
      site((_, time) => time == 1 ? null : _Reply('Hours'));
      final reply = await fetch('/hours');
      expect(utf8.decode(reply.bytes), 'Hours');
      expect(paths(), ['/hours', '/hours']);
      expect(asked.first.$2, isNot(asked.last.$2));

      // Nobody waits for the first one any more, and the site can see that.
      final gone = Completer<void>();
      silent.single.response.done.whenComplete(gone.complete).ignore();
      silent.single.response.write('late');
      silent.single.response.close().ignore();
      await gone.future.timeout(const Duration(seconds: 2));
    });

    test('is asked for the same way by get', () async {
      site((_, time) => time == 1 ? null : _Reply('Hours'));
      final bytes = await client().get(
        Uri.https('uct.ac.za', '/hours'),
        timeout: const Duration(seconds: 5),
        unavailableMessage: 'No hours',
      );
      expect(utf8.decode(bytes), 'Hours');
      expect(paths(), hasLength(2));
    });

    test('is never asked for more than twice', () async {
      site((_, _) => null);
      await expectLater(
        fetch('/hours', timeout: const Duration(milliseconds: 900)),
        late(),
      );
      expect(paths(), ['/hours', '/hours']);
    });

    test('that begins late, but first, counts', () async {
      site(
        (_, time) => time == 1
            ? _Reply('first', after: const Duration(milliseconds: 300))
            : null,
      );
      expect(utf8.decode((await fetch('/hours')).bytes), 'first');
      expect(paths(), hasLength(2));
    });

    test(
      'is what the good answer says, and an error only if both are',
      () async {
        site(
          (_, time) => time == 1
              ? _Reply('Hours', after: const Duration(milliseconds: 500))
              : _Reply('Sorry', status: 503),
        );
        expect(utf8.decode((await fetch('/hours')).bytes), 'Hours');

        await server.close(force: true);
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        HttpOverrides.global = _Here(server.port);
        site(
          (_, time) => _Reply(
            'Sorry',
            status: 503,
            after: Duration(milliseconds: time == 1 ? 300 : 0),
          ),
        );
        expect((await fetch('/hours')).status, 503);
      },
    );

    test('is asked for once where robots.txt asks for pauses', () async {
      site((_, _) => null);
      await expectLater(
        fetch(
          '/hours',
          askTwice: false,
          timeout: const Duration(milliseconds: 500),
        ),
        late(),
      );
      expect(paths(), ['/hours']);
    });

    test('that begins may take its time', () async {
      site((_, _) => _Reply('Hours'));
      final reply = await fetch(
        '/hours',
        silence: const Duration(milliseconds: 400),
      );
      expect(reply.status, 200);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });

    test('that never begins ends before its whole time is over', () async {
      site((_, _) => null);
      final time = Stopwatch()..start();
      await expectLater(
        fetch('/hours', silence: const Duration(milliseconds: 400)),
        late(),
      );
      expect(time.elapsedMilliseconds, lessThan(3000));
    });

    test('has one extra request over all its redirects', () async {
      site(
        (path, time) => switch (path) {
          '/old' when time == 1 => null,
          '/old' => _Reply.to('/new'),
          _ => null,
        },
      );
      await expectLater(
        fetch('/old', timeout: const Duration(seconds: 1)),
        late(),
      );
      expect(paths(), ['/old', '/old', '/new']);
    });

    for (final names in [true, false]) {
      final how = names ? 'by its own word' : 'on the way';
      test('that is too big $how stops coming', () async {
        final site = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(site.close);
        HttpOverrides.global = _Here(site.port);
        final left = Completer<void>();
        void gone([Object? _]) => left.isCompleted ? null : left.complete();
        site.listen((student) async {
          student.done.then(gone, onError: gone).ignore();
          student.listen((_) {}, onDone: gone, onError: gone);
          student.write(
            'HTTP/1.1 200 OK\r\n'
            '${names ? 'content-length: 900000000' : 'connection: close'}'
            '\r\n\r\n',
          );
          while (!left.isCompleted) {
            student.add(Uint8List(2000));
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
          student.destroy();
        });
        await expectLater(fetch('/book'), throwsA(isA<TooBigException>()));
        await left.future.timeout(const Duration(seconds: 2));
      });
    }

    test('about an outage is not a success', () async {
      const page =
          '<!DOCTYPE html>\n<html><head><meta charset="utf-8">\n'
          '<title>503 | University of Cape Town</title></head></html>';
      site((_, _) => _Reply(page));
      expect((await fetch('/hours')).status, 503);
      for (final title in ['500 years of maps', 'Room 503', 'Hours']) {
        await server.close(force: true);
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        HttpOverrides.global = _Here(server.port);
        site((_, _) => _Reply('<title>$title</title>'));
        expect((await fetch('/hours')).status, 200, reason: title);
      }
    });
  });

  group('A file', () {
    const file = '/sites/default/files/media/documents/1-claremont.pdf';
    final media = Uri.https('uct.ac.za', '/media/819597');
    final rules = _Reply.text('User-agent: *\nDisallow: /search');

    Future<RidgeDocument> read() {
      final documents = PublicDocuments();
      addTearDown(documents.close);
      return documents.read(media);
    }

    test('comes when the site is silent after the redirect', () async {
      site(
        (path, time) => switch (path) {
          '/robots.txt' => rules,
          '/media/819597' => _Reply.to(file),
          _ when time == 1 => null,
          _ => _Reply.bytes(pdfFile()),
        },
      );
      final document = await read();
      expect(document.kind, DocumentKind.pdf);
      expect(document.name, '1-claremont.pdf');
      expect(paths(), ['/robots.txt', '/media/819597', file, file]);
    });

    test('comes when the redirect or the rules are late', () async {
      site(
        (path, time) => switch (path) {
          _ when path != file && time == 1 => null,
          '/robots.txt' => rules,
          '/media/819597' => _Reply.to(file),
          _ => _Reply.bytes(pdfFile()),
        },
      );
      expect((await read()).kind, DocumentKind.pdf);
      expect(paths(), hasLength(5));
    });

    for (final (what, page) in [
      ('its outage page', '<title>503 | University of Cape Town</title>'),
      ('a page of its guard', '<title>One moment</title>'),
    ]) {
      test('can be tried again when the site sends $what', () async {
        site(
          (path, _) =>
              path == '/robots.txt' ? rules : _Reply('<html>$page</html>'),
        );
        await expectLater(read(), throwsA(Trouble.noAnswer));
      });

      test('is not read by rules that are $what', () async {
        site((_, _) => _Reply('<html>$page</html>'));
        await expectLater(read(), throwsA(Trouble.noAnswer));
        expect(paths(), ['/robots.txt']);
      });
    }

    test('that has become a page opens as one', () async {
      site(
        (path, _) => switch (path) {
          '/robots.txt' => rules,
          '/media/819597' => _Reply.to('/students/jammie'),
          _ => _Reply('<html><title>Jammie</title></html>'),
        },
      );
      await expectLater(read(), throwsA(isA<NotADocument>()));
    });
  });

  test('Pages of one screen do not wait for each other', () async {
    site((path, _) => path == '/slow' ? null : _Reply('Rowing'));
    final live = LiveData(storage: LiveStorage.memory());
    addTearDown(live.dispose);
    LiveFeed<String> feed(String path) => live.feed(
      LiveSource<String>(
        id: 'test.$path',
        page: OfficialPage.campusMaps,
        address: 'https://uct.ac.za/$path',
        parse: _text,
        goodFor: GoodFor.weeks,
        timeout: const Duration(milliseconds: 1500),
      ),
    );
    final slow = feed('slow').open();
    await feed('sport').open();
    expect(feed('sport').value.valueOrNull, 'Rowing');
    expect(feed('slow').value, isA<LiveWaiting<String>>());
    await slow;
    expect(feed('slow').value, isA<LiveMissing<String>>());
  });
}

String _text(LiveReply reply) => utf8.decode(reply.bytes);

class _Reply {
  _Reply(String text, {this.status = 200, this.after = Duration.zero})
    : headers = const {'content-type': 'text/html; charset=utf-8'},
      body = utf8.encode(text);

  /// As UCT's site moves people on: with a page that says so.
  _Reply.to(String place)
    : status = 301,
      after = Duration.zero,
      headers = {'location': place, 'content-type': 'text/html'},
      body = utf8.encode('<html>${'Redirecting ' * 90}</html>');

  _Reply.text(String text)
    : status = 200,
      after = Duration.zero,
      headers = const {'content-type': 'text/plain; charset=utf-8'},
      body = utf8.encode(text);

  _Reply.bytes(this.body)
    : status = 200,
      after = Duration.zero,
      headers = const {'content-type': 'application/pdf'};

  final int status;
  final Duration after;
  final Map<String, String> headers;
  final List<int> body;
}

/// Leads every connection to the server on this computer.
class _Here extends HttpOverrides {
  _Here(this.port);

  final int port;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (_, _, _) =>
            Socket.startConnect(InternetAddress.loopbackIPv4, port);
}
