import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/documents/public_documents.dart';
import 'package:ridge/api/documents/robot_rules.dart';
import 'package:ridge/api/transport/public_http_client.dart';
import 'package:ridge/core/paper_reader.dart';
import 'package:ridge/data/documents/ridge_document.dart';
import 'package:ridge/data/trouble.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/common.dart';
import 'package:ridge/ui/ridge_viewer.dart';
import 'package:ridge/ui/viewer/paper_view.dart';

import 'support/paper_fixtures.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  group('a public document', () {
    setUp(PublicDocuments.forgetRobots);

    final form = Uri.parse(
      'https://uct.ac.za/sites/default/files/media/documents/form.pdf',
    );
    late List<http.BaseRequest> asked;

    http.StreamedResponse reply(
      List<int> bytes, {
      int status = 200,
      Map<String, String> headers = const {'content-type': 'application/pdf'},
    }) => http.StreamedResponse(Stream.value(bytes), status, headers: headers);

    PublicDocuments site(
      http.StreamedResponse Function(http.BaseRequest request) answer, {
      Map<String, String> robots = const {},
      FutureOr<http.StreamedResponse> Function(Uri address)? onRobots,
    }) {
      asked = [];
      final documents = PublicDocuments(
        client: MockClient.streaming((request, _) async {
          if (request.url.path == '/robots.txt') {
            if (onRobots != null) return onRobots(request.url);
            final rules = robots[request.url.host];
            return rules == null
                ? reply([], status: 404)
                : reply(rules.codeUnits);
          }
          asked.add(request);
          return answer(request);
        }),
      );
      addTearDown(documents.close);
      return documents;
    }

    test('is fetched with nothing about the student', () async {
      final file = await site(
        (_) => reply(
          pdfFile(),
          headers: {'content-type': 'application/pdf; charset=binary'},
        ),
      ).read(form);

      expect(file.kind, DocumentKind.pdf);
      expect(file.name, 'form.pdf');
      expect(file.contentType, 'application/pdf');
      expect(
        asked.single.headers.keys.map((name) => name.toLowerCase()),
        isNot(anyElement(anyOf('cookie', 'authorization', 'referer'))),
      );
    });

    test('is found behind an address without a name', () async {
      final file = await site(
        (request) => request.url.path == '/media/819597'
            ? reply(
                [],
                status: 301,
                headers: {'location': '/sites/default/files/1-claremont.pdf'},
              )
            : reply(pdfFile()),
      ).read(Uri.parse('https://uct.ac.za/media/819597'));

      expect(file.name, '1-claremont.pdf');
    });

    for (final elsewhere in [
      'https://files.example.com/form.pdf',
      'http://uct.ac.za/form.pdf',
      'https://uct.ac.za:8443/form.pdf',
      'https://amathuba.uct.ac.za/form.pdf',
      'https://examtimetable.uct.ac.za/form.pdf',
      'https://uct.ac.za.example.com/form.pdf',
    ]) {
      test('does not follow a redirect to $elsewhere', () async {
        await expectLater(
          site((_) => reply([], status: 302, headers: {'location': elsewhere}))
              .read(form),
          throwsA(isA<NotADocument>()),
        );
        expect(asked, hasLength(1));
      });
    }

    test('follows UCT to another of its sites, but not in circles', () async {
      http.StreamedResponse moved(http.BaseRequest request) =>
          request.url.host == 'uct.ac.za'
          ? reply(
              [],
              status: 302,
              headers: {'location': 'https://commerce.uct.ac.za/form.pdf'},
            )
          : reply(pdfFile());
      expect((await site(moved).read(form)).kind, DocumentKind.pdf);

      PublicDocuments.forgetRobots();
      await expectLater(
        site(
          moved,
          robots: {'commerce.uct.ac.za': 'User-agent: *\nDisallow: /'},
        ).read(form),
        throwsA(isA<NotADocument>()),
      );
      expect(asked, hasLength(1));

      await expectLater(
        site(
          (request) => reply(
            [],
            status: 302,
            headers: {
              'location': request.url.host == 'uct.ac.za'
                  ? 'https://law.uct.ac.za/form.pdf'
                  : 'https://uct.ac.za/form.pdf',
            },
          ),
        ).read(form),
        throwsA(isA<NotADocument>()),
      );
      expect(asked, hasLength(3));
    });

    test('stays a web page where the site asks programs to stay out', () async {
      final closed = site(
        (_) => reply(pdfFile()),
        robots: {'uct.ac.za': 'User-agent: *\nDisallow: /sites/*.pdf\$'},
      );
      await expectLater(closed.read(form), throwsA(isA<NotADocument>()));
      expect(asked, isEmpty);
    });

    http.StreamedResponse moved(String to) =>
        reply([], status: 301, headers: {'location': to});

    for (final (asks, answers) in [
      ('uct.ac.za', 'www.uct.ac.za'),
      ('www.uct.ac.za', 'uct.ac.za'),
    ]) {
      test('goes by the rules $asks keeps at $answers', () async {
        final file = Uri.https(asks, '/forms/form.pdf');
        Future<RidgeDocument> read(String rules) => site(
          (_) => reply(pdfFile()),
          onRobots: (address) => address.host == asks
              ? moved('https://$answers/robots.txt')
              : reply(rules.codeUnits),
        ).read(file);

        expect(
          (await read('User-agent: *\nDisallow: /search')).name,
          isNotEmpty,
        );
        PublicDocuments.forgetRobots();
        await expectLater(
          read('User-agent: *\nDisallow: /forms/'),
          throwsA(isA<NotADocument>()),
        );
        expect(asked, isEmpty);
      });
    }

    for (final (what, answer) in [
      ('lead out of UCT', () => moved('https://example.com/robots.txt')),
      ('lead to a sign-in', () => moved('https://login.uct.ac.za/robots.txt')),
      ('lead to plain http', () => moved('http://uct.ac.za/robots.txt')),
      ('go round in circles', () => moved('https://uct.ac.za/robots.txt')),
      ('are too long', () => reply(Uint8List(600 * 1000))),
    ]) {
      test('opens as a web page when the rules $what', () async {
        await expectLater(
          site((_) => reply(pdfFile()), onRobots: (_) => answer()).read(form),
          throwsA(isA<NotADocument>()),
        );
        expect(asked, isEmpty);

        // That says nothing about the next time.
        await site((_) => reply(pdfFile())).read(form);
        expect(asked, hasLength(1));
      });
    }

    test('can be tried again when the rules fail on the site', () async {
      await expectLater(
        site(
          (_) => reply(pdfFile()),
          onRobots: (_) => reply([], status: 503),
        ).read(form),
        throwsA(Trouble.noAnswer),
      );
      expect(asked, isEmpty);
      await site((_) => reply(pdfFile())).read(form);
      expect(asked, hasLength(1));
    });

    testWidgets('can be tried again when the rules never come', (tester) async {
      Object? end;
      unawaited(
        site(
          (_) => reply(pdfFile()),
          onRobots: (_) => Completer<http.StreamedResponse>().future,
        ).read(form).then<void>((_) {}, onError: (Object error) => end = error),
      );
      await tester.pump(const Duration(seconds: 24));
      expect(end, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(troubleOf(end!), Trouble.noAnswer);
      expect(asked, isEmpty);
    });

    test('says so when there is no connection to ask for the rules', () async {
      try {
        await site(
          (_) => reply(pdfFile()),
          onRobots: (_) => throw const SocketException('no network'),
        ).read(form);
        fail('There is no network');
      } catch (error) {
        expect(troubleOf(error), Trouble.offline);
      }
    });

    test('can be tried again when a page comes in its place', () async {
      await expectLater(
        site(
          (_) => reply(
            '\n<!DOCTYPE html><title>Sorry</title>'.codeUnits,
            headers: {'content-type': 'text/html'},
          ),
        ).read(form),
        throwsA(Trouble.noAnswer),
      );
    });

    test('stops at a size, whether the server names it or not', () async {
      var sent = 0;
      final endless = Stream.periodic(Duration.zero, (_) {
        sent++;
        return Uint8List(5 * 1000 * 1000);
      });
      await expectLater(
        site((_) => http.StreamedResponse(endless, 200)).read(form),
        throwsA(isA<TooBigException>()),
      );
      expect(sent, lessThan(12));

      await expectLater(
        site(
          (_) => http.StreamedResponse(
            const Stream.empty(),
            200,
            headers: {'content-length': '900000000'},
          ),
        ).read(form),
        throwsA(isA<TooBigException>()),
      );
    });

    test('says how much of it is here', () async {
      final parts = <DownloadProgress>[];
      await site(
        (_) => http.StreamedResponse(
          Stream.fromIterable([pdfFile(), Uint8List(9), Uint8List(18)]),
          200,
          headers: {'content-length': '36'},
        ),
      ).read(form, onProgress: parts.add);
      expect(parts, [
        (here: 9, all: 36),
        (here: 18, all: 36),
        (here: 36, all: 36),
      ]);
    });

    test('that is gone, or cannot be reached, says which', () async {
      await expectLater(
        site((_) => reply([], status: 404)).read(form),
        throwsA(Trouble.gone),
      );
      await expectLater(
        site((_) => reply([], status: 503)).read(form),
        throwsA(Trouble.noAnswer),
      );
      final offline = site((_) => throw const SocketException('no network'));
      try {
        await offline.read(form);
        fail('There is no network');
      } catch (error) {
        expect(troubleOf(error), Trouble.offline);
      }
    });

    test('comes only from public sites of UCT', () {
      bool has(String address) => PublicDocuments.has(Uri.parse(address));

      expect(has('https://uct.ac.za/students/media/846477'), isTrue);
      expect(has('https://www.uct.ac.za/files/Rules.PDF'), isTrue);
      expect(has('https://forms.uct.ac.za/aca08.pdf'), isTrue);
      expect(has('https://commerce.uct.ac.za/sites/a.pdf'), isTrue);
      expect(has('https://uct.ac.za/images/map.jpg'), isTrue);

      expect(has('http://uct.ac.za/a.pdf'), isFalse);
      expect(has('https://user@uct.ac.za/a.pdf'), isFalse);
      expect(has('https://uct.ac.za:8443/a.pdf'), isFalse);
      expect(has('https://example.com/a.pdf'), isFalse);
      expect(has('https://notuct.ac.za/a.pdf'), isFalse);
      expect(has('https://uct.ac.za/students/fees'), isFalse);
      for (final session in [
        'amathuba.uct.ac.za',
        'examtimetable.uct.ac.za',
        'mycareer.uct.ac.za',
        'bookmyresource.uct.ac.za',
        'login.uct.ac.za',
        'uct.ombiel.co.uk',
        'outlook.office.com',
      ]) {
        expect(has('https://$session/a.pdf'), isFalse, reason: session);
      }
    });
  });

  test('robots.txt: the longest rule decides', () {
    bool may(String rules, String path, {int status = 200}) => RobotRules.of(
      status,
      Uint8List.fromList(rules.codeUnits),
    ).allow(Uri.parse('https://uct.ac.za$path'));

    const site =
        'User-agent: Other\nDisallow: /\n\n'
        'User-agent: *\nDisallow: /search # not for programs\n'
        'Disallow: /*/media/oembed\nDisallow: /core/\nAllow: /core/*.png\n'
        'Disallow: /*.doc\$\nDisallow:\n';
    expect(may(site, '/media/819597'), isTrue);
    expect(may(site, '/students/media/1'), isTrue);
    expect(may(site, '/search?q=a'), isFalse);
    expect(may(site, '/en/media/oembed'), isFalse);
    expect(may(site, '/core/a.pdf'), isFalse);
    expect(may(site, '/core/a.png'), isTrue);
    expect(may(site, '/a.doc'), isFalse);
    expect(may(site, '/a.docx'), isTrue);

    const named =
        'User-agent: *\nAllow: /\nUser-agent: CampusReader\nDisallow: /';
    expect(may(named, '/a.pdf'), isFalse);
    expect(may('<html>Sorry</html>', '/a.pdf'), isTrue);
    expect(may('', '/a.pdf', status: 404), isTrue);
    expect(may('', '/a.pdf', status: 503), isFalse);

    for (final (rules, pauses) in [
      ('User-agent: *\nCrawl-delay: 10', true),
      ('User-agent: *\nCrawl-delay: 0', false),
      (site, false),
    ]) {
      final read = RobotRules.of(200, Uint8List.fromList(rules.codeUnits));
      expect(read.wantsPauses, pauses, reason: rules);
    }
  });

  test('a file is what its first bytes say', () {
    DocumentKind kind(List<int> bytes, {String name = 'x', String type = ''}) =>
        RidgeDocument(
          bytes: Uint8List.fromList(bytes),
          name: name,
          contentType: type,
        ).kind;

    expect(kind(pdfFile()), DocumentKind.pdf);
    expect(kind([13, 10, ...pdfFile()]), DocumentKind.pdf);
    expect(kind(pngFile), DocumentKind.picture);
    expect(kind([0xff, 0xd8, 0xff, 0xe0]), DocumentKind.picture);
    expect(kind('<!-- x -->\n<html>'.codeUnits), DocumentKind.page);
    expect(
      kind('PK\u0003\u0004'.codeUnits, name: 'a.pdf', type: 'application/pdf'),
      DocumentKind.other,
    );
    expect(kind([]), DocumentKind.other);

    expect(RidgeDocument.canShow('Notes.PDF'), isTrue);
    expect(RidgeDocument.canShow('photo', 'image/jpeg; q=1'), isTrue);
    expect(RidgeDocument.canShow('essay.docx'), isFalse);
    expect(RidgeDocument.canShow('drawing.svg', 'image/svg+xml'), isFalse);
  });

  test('an address gives a title when it has words', () {
    String? title(String address) => documentTitle(Uri.parse(address));

    expect(
      title('https://uct.ac.za/a/transcript-request_form%202026.pdf'),
      'Transcript request form 2026',
    );
    expect(title('https://uct.ac.za/media/819597'), isNull);
    expect(title('https://uct.ac.za/'), isNull);
  });

  group('the phone’s reader', () {
    final calls = <MethodCall>[];

    void phone(Object? Function(MethodCall call) answer) {
      calls.clear();
      messenger.setMockMethodCallHandler(PaperReader.channel, (call) async {
        calls.add(call);
        return answer(call);
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(PaperReader.channel, null),
      );
    }

    Matcher refuses(PaperTrouble trouble) => throwsA(
      isA<PaperException>().having((it) => it.trouble, 'trouble', trouble),
    );

    test('says what is wrong with a file', () async {
      for (final (code, trouble) in [
        ('broken', PaperTrouble.broken),
        ('locked', PaperTrouble.locked),
        ('password', PaperTrouble.wrongPassword),
        ('sealed', PaperTrouble.sealed),
        ('anything', PaperTrouble.broken),
      ]) {
        phone((_) => throw PlatformException(code: code));
        await expectLater(
          const PaperReader().open(pdfFile()),
          refuses(trouble),
        );
      }
      messenger.setMockMethodCallHandler(PaperReader.channel, null);
      await expectLater(
        const PaperReader().open(pdfFile()),
        refuses(PaperTrouble.unsupported),
      );
    });

    Map<String, Object> opened(int id, {int count = 2}) => {
      'id': id,
      'count': count,
      'sizes': [100.0, 200.0],
    };

    test('draws a part and measures what is further on', () async {
      phone(
        (call) => switch (call.method) {
          'open' => opened(7),
          'sizes' => [200.0, 100.0],
          'draw' => Uint8List(20 * 10 * 4),
          _ => null,
        },
      );
      final paper = await const PaperReader().open(pdfFile());
      expect(paper.sizeOf(1), const ui.Size(100, 200), reason: 'a guess');
      await paper.measured;
      expect(paper.sizeOf(1), const ui.Size(200, 100));

      final image = await paper.draw(
        1,
        scale: 2,
        part: const Rect.fromLTWH(5, 10, 10, 5),
      );
      expect((image.width, image.height), (20, 10));
      expect(calls.last.arguments, {
        'id': 7,
        'page': 1,
        'scale': 2.0,
        'left': 10.0,
        'top': 20.0,
        'width': 20,
        'height': 10,
      });
      paper.close();
      expect(calls.last.method, 'close');
    });

    test('is asked again when the phone stopped it, but not forever', () async {
      var id = 0, alive = 1;
      phone((call) {
        if (call.method == 'open') return opened(++id);
        if ((call.arguments as Map)['id'] != alive) {
          throw PlatformException(code: 'gone');
        }
        return Uint8List(4);
      });
      final paper = await const PaperReader().open(pdfFile());
      const dot = Rect.fromLTWH(0, 0, 1, 1);

      alive = 2;
      await paper.draw(0, scale: 1, part: dot);
      expect(id, 2);

      alive = -1;
      for (var i = 0; i < 4; i++) {
        await expectLater(
          paper.draw(0, scale: 1, part: dot),
          throwsA(isA<PaperException>()),
        );
      }
      expect(id, 3);
    });
  });

  group('the viewer', () {
    setUp(() {
      final before = PaperReader.instance;
      addTearDown(() => PaperReader.instance = before);
    });

    late FakePaperReader reader;

    Future<void> show(
      WidgetTester tester, {
      Future<RidgeDocument> Function()? load,
      FakePaperReader? phone,
      VoidCallback? onPage,
      Future<bool> Function()? onSignIn,
    }) async {
      PaperReader.instance = reader = phone ?? FakePaperReader(pages: 3);
      const title = 'Reading list', who = 'Amathuba';
      final fetch =
          load ??
          () async => RidgeDocument(
            bytes: pdfFile(),
            name: 'reading list.pdf',
            contentType: 'application/pdf',
          );
      // As the pages of Ridge open it, unless the file has a web page.
      void open(BuildContext context) => unawaited(
        onPage == null
            ? RidgeViewer.open(
                context,
                title: title,
                who: who,
                onSignIn: onSignIn,
                load: fetch,
              )
            : Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RidgeViewer(
                    title: title,
                    who: who,
                    onPage: onPage,
                    onSignIn: onSignIn,
                    load: fetch,
                  ),
                ),
              ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Builder(
            builder: (context) => Center(
              child: GestureDetector(
                onTap: () => open(context),
                child: const Text('Open it'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open it'));
      await tester.pumpAndSettle();
    }

    testWidgets('runs under the bar of the phone, the buttons do not', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1
        ..padding = const FakeViewPadding(top: 30, bottom: 24)
        ..viewPadding = const FakeViewPadding(top: 30, bottom: 24);
      addTearDown(tester.view.reset);
      await show(tester);

      expect(tester.getRect(find.byType(PaperView)).bottom, 800);
      Rect buttons() => tester.getRect(find.bySemanticsLabel('Bigger'));
      expect(buttons().bottom, lessThanOrEqualTo(800 - 24));

      for (var i = 0; i < 2; i++) {
        await tester.tap(find.bySemanticsLabel('Next page'));
        await tester.pumpAndSettle();
      }
      await tester.drag(find.byType(PaperView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      final last = tester.getRect(find.byKey(const ValueKey(2)));
      expect(last.bottom, lessThanOrEqualTo(buttons().top));
    });

    testWidgets('goes from page to page', (tester) async {
      await show(tester);
      final paper = reader.opened.single;
      expect(find.text('1 of 3'), findsOneWidget);
      expect(paper.drawn.map((it) => it.page).toSet(), {0, 1});

      await tester.tap(find.bySemanticsLabel('Next page'));
      await tester.pumpAndSettle();
      expect(find.text('2 of 3'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Next page'));
      await tester.pumpAndSettle();
      expect(find.text('3 of 3'), findsOneWidget);
      expect(paper.drawn.map((it) => it.page).toSet(), {0, 1, 2});

      await tester.tap(find.bySemanticsLabel('Previous page'));
      await tester.pumpAndSettle();
      expect(find.text('2 of 3'), findsOneWidget);

      await tester.dragFrom(const Offset(300, 200), const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(find.text('1 of 3'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
      expect(paper.closed, isTrue);
      expect(find.text('Open it'), findsOneWidget);
    });

    testWidgets('draws finer what is enlarged, and only that', (tester) async {
      await show(tester);
      final paper = reader.opened.single;
      expect(paper.drawn.where((it) => it.part != null), isEmpty);

      await tester.tap(find.bySemanticsLabel('Bigger'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      final whole = paper.drawn.first, fine = paper.drawn.last;
      expect(fine.scale / whole.scale, closeTo(1.7, .01));
      expect(fine.part!.width, lessThan(595));

      // Two taps lead back out.
      await tester.tapAt(const Offset(400, 300));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(const Offset(400, 300));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 200));
      final drawn = paper.drawn.length;
      await tester.tap(find.bySemanticsLabel('Smaller'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(paper.drawn, hasLength(drawn));
    });

    testWidgets('keeps the place when the phone turns', (tester) async {
      addTearDown(tester.view.reset);
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(400, 800);
      await show(tester, phone: FakePaperReader(pages: 9));
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.bySemanticsLabel('Next page'));
        await tester.pumpAndSettle();
      }
      expect(find.text('5 of 9'), findsOneWidget);

      tester.view.physicalSize = const Size(800, 400);
      await tester.pumpAndSettle();
      expect(find.text('5 of 9'), findsOneWidget);
      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpAndSettle();
      expect(find.text('5 of 9'), findsOneWidget);
    });

    testWidgets('reads the page out where the phone can', (tester) async {
      final handle = tester.ensureSemantics();
      await show(
        tester,
        phone: FakePaperReader(pages: 2, words: 'Lectures  start\nat ten.'),
      );
      expect(
        find.bySemanticsLabel('Page 1 of 2. Lectures start at ten.'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('asks for a password, and says when it is another one', (
      tester,
    ) async {
      final private = <Object?>[];
      const privacy = MethodChannel('ridge/privacy');
      messenger.setMockMethodCallHandler(privacy, (call) async {
        if (call.method == 'setPrivate') private.add(call.arguments);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(privacy, null));

      await show(tester, phone: FakePaperReader(password: 'fynbos'));
      expect(find.text('This document has a password'), findsOneWidget);
      expect(private, [true]);

      await tester.enterText(find.byType(EditableText), 'protea');
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Wrong password. Try again.'), findsOneWidget);

      await tester.enterText(find.byType(EditableText), 'fynbos');
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('This document has a password'), findsNothing);
      expect(reader.opened, hasLength(1));
      expect(private, [true, false]);
    });

    testWidgets('saves what it shows, and what it cannot show', (tester) async {
      final saved = <Map<Object?, Object?>>[];
      const session = MethodChannel('ridge/session');
      messenger.setMockMethodCallHandler(session, (call) async {
        saved.add(call.arguments as Map<Object?, Object?>);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(session, null));

      await show(tester);
      await tester.tap(find.bySemanticsLabel('Save'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(saved.single['name'], 'reading list.pdf');
      expect(saved.single['bytes'], pdfFile());
      expect(find.text('Saved'), findsOneWidget);
      await tester.pumpAndSettle();

      for (final (trouble, title) in [
        (PaperTrouble.broken, 'Ridge can’t show this file'),
        (PaperTrouble.sealed, 'This document has a password'),
        (PaperTrouble.unsupported, 'This phone can’t show PDFs in Ridge'),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await show(tester, phone: FakePaperReader(trouble: trouble));
        expect(find.text(title), findsOneWidget);
        expect(find.text('Save'), findsOneWidget);
      }
    });

    testWidgets('says what went wrong on the way and tries again', (
      tester,
    ) async {
      var tries = 0;
      await show(
        tester,
        load: () async {
          if (++tries == 1) throw const SocketException('no network');
          return RidgeDocument(bytes: pdfFile(), name: 'a.pdf');
        },
      );
      expect(
        find.text(
          'Ridge can’t reach Amathuba right now. Check your connection and '
          'try again.',
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Save'), findsNothing);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(reader.opened, hasLength(1));
    });

    testWidgets('offers to sign in when the sign-in ended', (tester) async {
      var signedIn = false, asked = 0;
      await show(
        tester,
        onSignIn: () async => signedIn = ++asked > 1,
        load: () async => signedIn
            ? RidgeDocument(bytes: pdfFile(), name: 'a.pdf')
            : throw Trouble.signIn,
      );
      expect(find.text('Try again'), findsNothing);
      await tester.tap(find.text('Sign in to Amathuba again'));
      await tester.pumpAndSettle();
      expect(reader.opened, isEmpty, reason: 'the student turned back');
      await tester.tap(find.text('Sign in to Amathuba again'));
      await tester.pumpAndSettle();
      expect(reader.opened, hasLength(1));
    });

    testWidgets('leads back when the page before has the sign-in', (
      tester,
    ) async {
      await show(tester, load: () async => throw Trouble.signIn);
      expect(find.text('Your Amathuba sign-in ended'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await tester.tap(find.text('Go back'));
      await tester.pumpAndSettle();
      expect(find.byType(RidgeViewer), findsNothing);
    });

    testWidgets('makes room for the web page when there is no file', (
      tester,
    ) async {
      var pages = 0;
      await show(
        tester,
        onPage: () => pages++,
        load: () async => throw const NotADocument(),
      );
      expect(pages, 1);
      expect(find.text('Open it'), findsOneWidget);
      expect(find.byType(RidgeViewer), findsNothing);
    });

    testWidgets('leads to the page of a file that is too big', (tester) async {
      var pages = 0;
      await show(
        tester,
        onPage: () => pages++,
        load: () async => throw const TooBigException(1, 'x'),
      );
      expect(find.text('This file is too big for Ridge'), findsOneWidget);
      await tester.tap(find.text('Open on UCT’s site'));
      expect(pages, 1);
    });

    testWidgets('a big file says how big, and can be stopped', (tester) async {
      final progress = ValueNotifier<DownloadProgress>((
        here: 3100000,
        all: 12400000,
      ));
      addTearDown(progress.dispose);
      var stopped = false;
      final late = Completer<RidgeDocument>();
      PaperReader.instance = FakePaperReader();
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Builder(
            builder: (context) => GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RidgeViewer(
                    title: 'Handbook',
                    progress: progress,
                    load: () {
                      progress.value = (here: 3100000, all: 12400000);
                      return late.future;
                    },
                    onDispose: () => stopped = true,
                  ),
                ),
              ),
              child: const Text('Open it'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open it'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('3.1 of 12.4 MB'), findsOneWidget);
      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();
      expect(stopped, isTrue);

      // What comes after that opens nothing.
      late.complete(RidgeDocument(bytes: pdfFile(), name: 'a.pdf'));
      await tester.pumpAndSettle();
      expect((PaperReader.instance as FakePaperReader).opened, isEmpty);
    });

    testWidgets('a picture is a document of one page', (tester) async {
      await tester.runAsync(() async {
        final paper = await PicturePaper.open(pngFile);
        expect((paper.pages, paper.sizeOf(0)), (1, const ui.Size(1, 1)));
        paper.close();
        await expectLater(
          PicturePaper.open(Uint8List.fromList([0xff, 0xd8, 0xff, 1, 2])),
          throwsA(isA<PaperException>()),
        );
      });
    });
  });

  group('a link', () {
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    late List<Map<Object?, Object?>> launched;

    Future<void> tap(
      WidgetTester tester,
      String address, {
      bool Function(Map<Object?, Object?> how)? works,
      bool outside = false,
    }) async {
      launched = [];
      messenger.setMockMethodCallHandler(launcher, (call) async {
        final how = call.arguments as Map<Object?, Object?>;
        launched.add(how);
        return works?.call(how) ?? true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Scaffold(
            body: Builder(
              builder: (context) => GestureDetector(
                onTap: () => openLink(context, address, outside: outside),
                child: const Text('Link'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Link'));
      await tester.pump(const Duration(milliseconds: 600));
    }

    bool inApp(Map<Object?, Object?> how) => how['useWebView'] == true;
    bool appOnly(Map<Object?, Object?> how) =>
        how['universalLinksOnly'] == true;

    testWidgets('to a web page outside UCT opens over Ridge', (tester) async {
      await tap(tester, 'https://example.com/students/fees');
      expect(inApp(launched.single), isTrue);
      await tap(tester, 'https://example.com/a.pdf');
      expect(inApp(launched.single), isTrue);
    });

    testWidgets('to a call or a chat opens its app, if it is there', (
      tester,
    ) async {
      for (final address in [
        'https://wa.me/27000000000',
        'https://chat.whatsapp.com/abc',
        'https://teams.microsoft.com/l/meetup-join/abc',
        'https://uct-za.zoom.us/j/000',
        'https://www.google.com/maps/search/?api=1&query=0,0',
      ]) {
        await tap(tester, address);
        expect(appOnly(launched.single), isTrue, reason: address);

        await tap(tester, address, works: (how) => !appOnly(how));
        expect(launched, hasLength(2));
        expect(inApp(launched.last), isTrue, reason: address);
        expect(launched.map((how) => how['url']).toSet(), {address});
      }
    });

    testWidgets('opens the browser only for someone who asked', (tester) async {
      await tap(tester, 'https://uct.ac.za/', outside: true);
      expect(inApp(launched.single), isFalse);
      await tap(tester, 'tel:0210000000');
      expect(inApp(launched.single), isFalse);
    });

    testWidgets('that cannot open says so', (tester) async {
      await tap(tester, 'https://example.com/', works: (_) => false);
      expect(find.textContaining('didn’t open'), findsOneWidget);
      await tap(tester, 'intent://example.com/');
      expect(launched, isEmpty);
    });
  });
}
