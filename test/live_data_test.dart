import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/data/freshness.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/live/live_storage.dart' show SavedReply;
import 'package:ridge/data/portal/student_models.dart' show uctTime;

/// A made-up page with the structure of a uct.ac.za page.
String page(String body) =>
    '''
<!DOCTYPE html><html><head><title>Hours</title><script>var a = "09:00";</script></head>
<body><nav><a href="/home">Home</a></nav>
<div class="region region-content"><article class="node node--view-mode-full full">
<div class="node__content">$body</div></article></div>
<footer>Footer 00:00</footer></body></html>''';

String hours(String opens) =>
    page('<h2>Reading room</h2><p>Opens at $opens</p>');

/// Reads the one line these tests care about.
String parseOpening(LiveReply reply) {
  final text = plain(uctPage(reply.html()));
  final match = RegExp(r'Opens at (\S+)').firstMatch(text);
  if (match == null) throw const FormatException('No opening time');
  return match[1]!;
}

Uint8List _onlyOpening(Uint8List page) {
  final text = utf8.decode(page);
  final at = text.indexOf('Opens at');
  if (at < 0) throw const FormatException('No opening time');
  return utf8.encode(
    '<div class="region-content"><p>${text.substring(at, at + 14)}</p></div>',
  );
}

const source = LiveSource<String>(
  goodFor: GoodFor.weeks,
  id: 'test.hours',
  page: OfficialPage.campusMaps,
  address: 'https://www.uct.ac.za/hours',
  parse: parseOpening,
);

void main() {
  var now = DateTime.utc(2026, 3, 2, 8);
  late LiveStorage storage;
  late List<http.BaseRequest> asked;
  final open = <LiveData>[];

  setUp(() {
    now = DateTime.utc(2026, 3, 2, 8);
    storage = LiveStorage.memory();
    asked = [];
  });
  tearDown(() {
    for (final data in open) {
      data.dispose();
    }
    open.clear();
  });

  LiveData live(FutureOr<http.Response> Function(http.Request) answer) {
    final data = LiveData(
      storage: storage,
      now: () => now,
      client: MockClient((request) async {
        asked.add(request);
        return answer(request);
      }),
    );
    open.add(data);
    return data;
  }

  http.Response html(String text, {Map<String, String> headers = const {}}) =>
      http.Response.bytes(utf8.encode(text), 200, headers: headers);

  Matcher copy(String value, {LiveProblem? problem, bool checking = false}) =>
      isA<LiveCopy<String>>()
          .having((c) => c.value, 'value', value)
          .having((c) => c.problem, 'problem', problem)
          .having((c) => c.checking, 'checking', checking);

  Matcher missing(LiveProblem problem) =>
      isA<LiveMissing<String>>().having((m) => m.problem, 'problem', problem);

  test(
    'a page is read, shown and not asked for again while it is current',
    () async {
      final feed = live((_) => html(hours('08:15'))).feed(source);
      final seen = <LiveState<String>>[];
      feed.addListener(() => seen.add(feed.value));

      expect(feed.value, isA<LiveWaiting<String>>());
      await feed.open();
      expect(feed.value, copy('08:15'));
      expect(seen, [isA<LiveWaiting<String>>(), copy('08:15')]);

      now = now.add(const Duration(hours: 5));
      await feed.open();
      expect(asked, hasLength(1));

      now = now.add(const Duration(hours: 2));
      await feed.open();
      expect(asked, hasLength(2));
    },
  );

  test('a student acts on a copy of the last day only', () async {
    final feed = live((_) => html(hours('08:15'))).feed(source);
    await feed.open();
    final copy = feed.value as LiveCopy<String>;

    // Pages compare with ClockScope.now, which is campus time.
    final campus = uctTime(now);
    expect(copy.goodFor, GoodFor.weeks, reason: 'it may be shown for longer');
    expect(copy.isCurrent(campus.add(const Duration(days: 1))), isTrue);
    expect(
      copy.isCurrent(campus.add(const Duration(days: 1, minutes: 1))),
      isFalse,
    );
    expect(copy.saysItsAge(campus.add(const Duration(days: 28))), isFalse);
    expect(
      copy.saysItsAge(campus.add(const Duration(days: 28, minutes: 1))),
      isTrue,
    );
  });

  test(
    'requests are anonymous and say nothing about Ridge or the student',
    () async {
      await live((_) => html(hours('08:15'))).feed(source).open();

      final headers = asked.single.headers;
      expect(
        headers.keys.map((k) => k.toLowerCase()),
        isNot(contains('cookie')),
      );
      expect(headers['User-Agent'], contains('CampusReader'));
      expect('$headers'.toLowerCase(), isNot(contains('ridge')));
    },
  );

  test(
    '"not modified" makes the copy current without downloading it',
    () async {
      final data = live(
        (request) => request.headers['If-None-Match'] == '"7"'
            ? http.Response('', 304)
            : html(
                hours('08:15'),
                headers: {
                  'etag': '"7"',
                  'last-modified': 'Mon, 02 Mar 2026 06:00:00 GMT',
                },
              ),
      );
      final feed = data.feed(source);
      await feed.open();
      now = now.add(const Duration(days: 1));
      await feed.open();

      expect(
        asked.last.headers['If-Modified-Since'],
        'Mon, 02 Mar 2026 06:00:00 GMT',
      );
      expect(feed.value, copy('08:15'));
      expect((feed.value as LiveCopy).checkedAt, now);

      // And the phone remembers the new time, not only this feed.
      final saved = await storage.read(source.id);
      expect(saved!.checkedAt, now);
      expect(saved.bytes, isNotEmpty);
    },
  );

  test(
    'a changed, empty or implausible page never replaces a good copy',
    () async {
      var body = hours('08:15');
      const picky = LiveSource<String>(
        goodFor: GoodFor.weeks,
        id: 'test.picky',
        page: OfficialPage.campusMaps,
        address: 'https://www.uct.ac.za/hours',
        parse: parseOpening,
        plausible: _isTime,
      );
      final feed = live((_) => html(body)).feed(picky);
      await feed.open();

      for (final broken in [
        page('<p>We have a new website</p>'),
        '',
        '<html><body>Access denied</body></html>',
        hours('soon'),
      ]) {
        body = broken;
        now = now.add(const Duration(days: 1));
        await feed.open();
        expect(feed.value, copy('08:15', problem: LiveProblem.changed));
        expect(
          (feed.value as LiveCopy).isCurrent(uctTime(now)),
          isFalse,
          reason: 'the page says something else by now',
        );
      }
      expect(
        parseOpening(
          LiveReply(
            address: picky.uri,
            checkedAt: now,
            bytes: (await storage.read(picky.id))!.bytes,
          ),
        ),
        '08:15',
      );

      body = hours('09:00');
      await feed.refresh();
      expect(feed.value, copy('09:00'));
    },
  );

  test('without a copy, each kind of failure is told apart', () async {
    Future<LiveState<String>> after(
      FutureOr<http.Response> Function(http.Request) answer, {
      LiveSource<String> from = source,
    }) async {
      storage = LiveStorage.memory();
      final feed = live(answer).feed(from);
      await feed.open();
      return feed.value;
    }

    expect(
      await after((_) => throw http.ClientException('No route to host')),
      missing(LiveProblem.offline),
    );
    expect(
      await after((_) => http.Response('Busy', 503)),
      missing(LiveProblem.down),
    );
    expect(
      await after((_) => http.Response('Denied', 403)),
      missing(LiveProblem.down),
    );
    expect(
      await after((_) => http.Response('Gone', 404)),
      missing(LiveProblem.changed),
    );
    expect(
      await after((_) => html('<p>Hello</p>')),
      missing(LiveProblem.changed),
    );
    expect(
      await after(
        (_) => html(hours('08:15') + 'x' * 5000),
        from: const LiveSource(
          goodFor: GoodFor.weeks,
          id: 'test.small',
          page: OfficialPage.campusMaps,
          parse: parseOpening,
          maxBytes: 4000,
        ),
      ),
      missing(LiveProblem.changed),
    );
    expect(
      await after(
        (_) => Completer<http.Response>().future,
        from: const LiveSource(
          goodFor: GoodFor.weeks,
          id: 'test.slow',
          page: OfficialPage.campusMaps,
          parse: parseOpening,
          timeout: Duration(milliseconds: 20),
        ),
      ),
      missing(LiveProblem.down),
    );
  });

  test('redirects are followed only to https on an allowed host', () async {
    Future<LiveState<String>> to(
      String location, {
      Set<String> hosts = const {},
    }) async {
      storage = LiveStorage.memory();
      final feed =
          live(
            (request) => request.url.path == '/hours'
                ? http.Response('', 301, headers: {'location': location})
                : html(hours('08:15')),
          ).feed(
            LiveSource(
              goodFor: GoodFor.weeks,
              id: 'test.moved',
              page: OfficialPage.campusMaps,
              address: 'https://www.uct.ac.za/hours',
              hosts: hosts,
              parse: parseOpening,
            ),
          );
      await feed.open();
      return feed.value;
    }

    expect(await to('/new-hours'), copy('08:15'));
    expect(await to('https://uct.ac.za/new-hours'), copy('08:15'));
    expect(
      await to('https://lib.uct.ac.za/x', hosts: {'lib.uct.ac.za'}),
      copy('08:15'),
    );
    for (final elsewhere in [
      'https://lib.uct.ac.za/x',
      'https://uct.ac.za.example.com/x',
      'https://uct.ac.za@example.com/x',
      'http://www.uct.ac.za/x',
      '/hours',
    ]) {
      asked.clear();
      expect(await to(elsewhere), missing(LiveProblem.changed));
      expect(
        asked.every((r) => r.url.path == '/hours'),
        isTrue,
        reason: 'nothing was sent to $elsewhere',
      );
    }
  });

  test('offline, the saved copy is shown with its own age', () async {
    await live((_) => html(hours('08:15'))).feed(source).open();
    final readAt = now;

    now = now.add(const Duration(days: 9));
    final feed = live((_) => throw http.ClientException('Offline'))
        .feed(source);
    final first = Completer<LiveState<String>>();
    feed.addListener(() {
      if (!first.isCompleted) first.complete(feed.value);
    });
    final opening = feed.open();

    // Before the network has had its say.
    final shown = await first.future as LiveCopy<String>;
    expect(shown.value, '08:15');
    expect(shown.checkedAt, readAt);
    expect(shown.isCurrent(uctTime(now)), isFalse);

    await opening;
    expect(feed.value, copy('08:15', problem: LiveProblem.offline));
    expect((feed.value as LiveCopy).checkedAt, readAt);

    // It does not keep asking, unless the student does.
    now = now.add(const Duration(seconds: 10));
    final before = asked.length;
    await feed.open();
    expect(asked, hasLength(before));
    await feed.refresh();
    expect(asked.length, greaterThan(before));
  });

  test('only the part a source asks for is parsed and saved', () async {
    var body = '<nav>${'x' * 20000}</nav>${hours('08:15')}';
    final data = live((_) => http.Response(body, 200, headers: {'etag': 'a'}));
    const part = LiveSource<String>(
      goodFor: GoodFor.weeks,
      id: 'test.part',
      page: OfficialPage.campusMaps,
      address: 'https://www.uct.ac.za/manual',
      keepOnly: _onlyOpening,
      parse: parseOpening,
    );
    final feed = data.feed(part);
    await feed.open();
    expect(feed.value.valueOrNull, '08:15');
    final saved = await storage.read(part.id);
    expect(saved!.bytes.length, lessThan(200));
    expect(saved.etag, 'a');

    // The part is gone: what was read before stays.
    body = page('Something else');
    await feed.refresh();
    expect(feed.value.valueOrNull, '08:15');
    expect((feed.value as LiveCopy<String>).problem, LiveProblem.changed);
    expect((await storage.read(part.id))!.checkedAt, saved.checkedAt);
  });

  test('a saved copy can be shown without asking anyone', () async {
    final data = live((_) => html(hours('08:15')));
    await data.feed(source).restore();
    expect(asked, isEmpty);
    expect(data.feed(source).value, isA<LiveWaiting<String>>());
    await data.feed(source).open();
    now = now.add(const Duration(days: 40));
    final later = live((_) => throw StateError('Nobody is to be asked'));
    await later.feed(source).restore();
    expect(later.feed(source).value.valueOrNull, '08:15');
  });

  test('a source is asked once, however many pages want it', () async {
    final answer = Completer<http.Response>();
    final data = live((_) => answer.future);
    final waiting = [
      data.feed(source).open(),
      data.feed(source).open(),
      data.feed(source).refresh(),
    ];
    await pumpEventQueue();
    expect(asked, hasLength(1));
    expect(identical(data.feed(source), data.feed(source)), isTrue);

    answer.complete(html(hours('08:15')));
    await Future.wait(waiting);
    expect(asked, hasLength(1));
  });

  test('at most three requests are open together', () async {
    final answers = <Completer<http.Response>>[];
    final data = live((_) {
      answers.add(Completer());
      return answers.last.future;
    });
    LiveSource<String> item(int i) => LiveSource(
      goodFor: GoodFor.weeks,
      id: 'test.item.$i',
      page: OfficialPage.campusMaps,
      address: 'https://www.uct.ac.za/items/$i',
      parse: parseOpening,
    );
    final all = [for (var i = 0; i < 5; i++) data.feed(item(i)).open()];
    await pumpEventQueue();
    expect(answers, hasLength(3));

    answers.first.complete(html(hours('08:15')));
    await pumpEventQueue();
    expect(answers, hasLength(4));
    answers[1].complete(html(hours('08:15')));
    await pumpEventQueue();
    for (final answer in answers.skip(2)) {
      answer.complete(html(hours('08:15')));
    }
    await Future.wait(all);
    expect(answers, hasLength(5));
  });

  test('sources made per item keep only the newest copies', () async {
    final data = live((_) => html(hours('08:15')));
    await data.feed(source).open();
    for (var i = 0; i < 5; i++) {
      now = now.add(const Duration(minutes: 1));
      final item = LiveSource(
        goodFor: GoodFor.weeks,
        id: 'test.event.$i',
        page: OfficialPage.campusMaps,
        address: 'https://www.uct.ac.za/events/$i',
        opens: Uri.parse('https://www.uct.ac.za/events/$i'),
        parse: parseOpening,
        keep: 2,
      );
      await data.feed(item).open();
      expect(item.official.path, '/events/$i');
    }
    expect(await storage.read('test.event.2'), isNull);
    expect(await storage.read('test.event.3'), isNotNull);
    expect(await storage.read('test.event.4'), isNotNull);
    expect(await storage.read(source.id), isNotNull);
  });

  test('ids are file names, and one id is one source', () {
    final data = live((_) => html(''));
    for (final id in ['', '../x', 'a/b', 'A', 'a..b', '.a']) {
      expect(
        () => data.feed(
          LiveSource<String>(
            goodFor: GoodFor.weeks,
            id: id,
            page: OfficialPage.campusMaps,
            parse: parseOpening,
          ),
        ),
        throwsArgumentError,
        reason: id,
      );
    }
    data.feed(source);
    expect(
      () => data.feed(
        const LiveSource<int>(
          goodFor: GoodFor.weeks,
          id: 'test.hours',
          page: OfficialPage.campusMaps,
          parse: _one,
        ),
      ),
      throwsArgumentError,
    );
  });

  test('closing while a page is on its way is quiet', () async {
    final answer = Completer<http.Response>();
    final data = LiveData(
      storage: storage,
      client: MockClient((_) => answer.future),
    );
    final feed = data.feed(source);
    final opening = feed.open();
    await pumpEventQueue();
    data.dispose();
    answer.complete(html(hours('08:15')));
    await opening;
    expect(feed.value, isA<LiveWaiting<String>>());
    expect(await storage.read(source.id), isNull);
  });

  group('saved files', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('ridge_live'));
    tearDown(() {
      if (folder.existsSync()) folder.deleteSync(recursive: true);
    });

    SavedReply reply(String text, DateTime at) => SavedReply(
      address: Uri.parse('https://www.uct.ac.za/hours'),
      checkedAt: at,
      bytes: utf8.encode(text),
      etag: '"7"',
    );

    test('come back as they were, and are trimmed by age', () async {
      final files = LiveStorage.files(folder: () async => folder);
      await files.write('a.b.1', reply('één\nTwo', now));
      final read = await files.read('a.b.1');
      expect(utf8.decode(read!.bytes), 'één\nTwo');
      expect(read.checkedAt, now);
      expect(read.etag, '"7"');
      expect(read.modified, isNull);
      expect(await files.read('a.b.2'), isNull);

      await files.write('a.b.2', reply('Two', now));
      File('${folder.path}/live/a.b.1.reply')
          .setLastModifiedSync(DateTime(2020));
      await files.trim('a.b.', 1);
      expect(await files.read('a.b.1'), isNull);
      expect(await files.read('a.b.2'), isNotNull);
    });

    test('that are cut short, foreign or cleared count as none', () async {
      final files = LiveStorage.files(folder: () async => folder);
      await files.write('a', reply('One', now));
      final file = File('${folder.path}/live/a.reply');
      final whole = file.readAsBytesSync();
      for (final broken in [
        whole.sublist(0, whole.length - 12),
        Uint8List(0),
        utf8.encode('hello'),
        gzip.encode(utf8.encode('{"format":9}\nOne')),
        gzip.encode(utf8.encode('{"format":1,"address":"x"}\nOne')),
      ]) {
        file.writeAsBytesSync(broken);
        expect(await files.read('a'), isNull);
      }

      folder.deleteSync(recursive: true);
      expect(await files.read('a'), isNull);
      await files.write('a', reply('Again', now));
      expect(utf8.decode((await files.read('a'))!.bytes), 'Again');
    });
  });
}

bool _isTime(String next, String? before) =>
    RegExp(r'^\d\d:\d\d$').hasMatch(next);

int _one(LiveReply reply) => 1;
