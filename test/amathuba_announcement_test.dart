import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/announcement_files_api.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/data/amathuba/address_shape.dart';
import 'package:ridge/data/amathuba/course_address.dart';
import 'package:ridge/data/amathuba/lasting_pictures.dart';
import 'package:ridge/features/amathuba/amathuba_updates_page.dart';
import 'package:ridge/features/amathuba/announcement_content.dart';
import 'package:ridge/features/amathuba/reading/learning_prose.dart';
import 'package:ridge/features/amathuba/reading/lecturer_picture.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_viewer.dart';

import 'support/amathuba_fixtures.dart';
import 'support/course_pictures.dart';
import 'support/spoken.dart';

const _title = 'Deferred exams note';
const _temporary = '/d2l/lp/files/temp/Image.png/View';
const _lasting = '/content/enforced/123-CSC2002S_2026/Image.png';

Map<String, dynamic> _news(
  int id,
  String title, {
  List<String> files = const [],
  String html = '<p>Please read the attached</p>',
}) => {
  'Id': id,
  'Title': title,
  'Body': {'Text': '', 'Html': html},
  'Attachments': [
    for (final (index, name) in files.indexed)
      {'FileId': index + 1, 'FileName': name, 'Size': 2048},
  ],
};

/// Amathuba with one course. The graph knows it by another name than the news.
Future<http.Response> Function(http.Request) _amathuba(
  Future<http.Response> Function(http.Request) news, {
  List<String>? asked,
  String? home,
}) => (request) async {
  if (request.url.path == '/graphql') {
    expect(
      (jsonDecode(request.body) as Map)['operationName'],
      'EnrollmentPage',
    );
    return learningResponse({
      'data': {
        'enrollmentPage': {
          'next': null,
          'enrollments': [
            for (final number in const [123, 456])
              {
                'organization': {
                  'id': graphId(number),
                  'name': 'Course $number',
                  'homeUrl': home ?? courseHome(number),
                },
              },
          ],
        },
      },
    });
  }
  expect(request.method, 'GET');
  asked?.add(request.url.path);
  return news(request);
};

http.Response _picture() => http.Response.bytes(
  smallPicture,
  200,
  headers: {'content-type': 'image/png'},
);

void main() {
  Future<AnnouncementNews> read(
    Future<http.Response> Function(http.Request) news, {
    String id = '77',
    String? course,
    List<String>? asked,
    String? home,
  }) async {
    final client = await learningClient(
      _amathuba(news, asked: asked, home: home),
    );
    return client.announcementNews(course ?? graphId(123), id, title: _title);
  }

  Matcher fails(Trouble trouble) => throwsA(
    isA<AmathubaException>().having((e) => e.trouble, 'trouble', trouble),
  );

  test('the news is asked for by the number of the course', () async {
    for (final id in ['77', '123_77', 'urn:x:77']) {
      final asked = <String>[];
      final found = await read(
        (_) async => learningResponse(
          _news(77, 'Deferred  exams note ', files: ['Note.pdf', 'Form.docx']),
        ),
        id: id,
        asked: asked,
      );
      expect(asked, ['/d2l/api/le/1.95/123/news/77']);
      expect(found.course, orgUnit(123));
      expect(found.newsId, '77');
      expect(found.files.map((file) => file.name), ['Note.pdf', 'Form.docx']);
      expect(found.files.first.size, 2048);
    }
  });

  test('without a number for the course nothing is sent', () async {
    for (final (course, home) in [
      ('', null),
      (graphId(789), null),
      (graphId(123), 'https://amathuba.uct.ac.za/d2l/home/other'),
    ]) {
      final asked = <String>[];
      await expectLater(
        read(
          (_) async => learningResponse([]),
          course: course,
          home: home,
          asked: asked,
        ),
        fails(Trouble.gone),
      );
      expect(asked, isEmpty);
    }
  });

  test('another number leads to the list, and only the title counts', () async {
    Future<http.Response> answer(http.Request r) async =>
        r.url.path.endsWith('/news/')
        ? learningResponse([
            _news(5, 'Welcome', files: ['Welcome.pdf']),
            _news(6, _title, files: ['Note.pdf']),
            // Something odd about one that was not asked for does no harm.
            {'Title': 'Broken'},
          ])
        : r.url.path.endsWith('/77')
        ? learningResponse(_news(77, 'Something else', files: ['Wrong.pdf']))
        : learningResponse({}, status: r.url.path.endsWith('/78') ? 404 : 403);
    for (final id in ['77', '78', 'x79', 'abc']) {
      final found = await read(answer, id: id);
      expect(found.newsId, '6', reason: id);
      expect(found.files.single.name, 'Note.pdf');
    }
  });

  test('no files is an answer, not knowing is none', () async {
    final none = await read((_) async => learningResponse(_news(77, _title)));
    expect(none.files, isEmpty);

    await expectLater(
      read((_) async => learningResponse({'Id': 77, 'Title': _title})),
      fails(Trouble.noAnswer),
    );
    await expectLater(
      read((_) async => learningResponse({}, status: 403)),
      fails(Trouble.notAllowed),
    );
    // Two of the same name: nobody can say which one it is.
    await expectLater(
      read(
        (r) async => r.url.path.endsWith('/news/')
            ? learningResponse([_news(1, _title), _news(2, _title)])
            : learningResponse({}, status: 404),
      ),
      fails(Trouble.gone),
    );
  });

  test('a temporary picture is the one in the same place in the news', () {
    Uri at(String source) => CourseAddress(source).uri!;
    String text(List<String> sources) =>
        [for (final source in sources) '<p><img src="$source"></p>'].join('A');
    Uri? lasting(List<String> ours, List<String> theirs) => lastingPicture(
      at(_temporary),
      text: text(ours),
      news: text(theirs),
    )?.uri;

    expect(lasting([_temporary], [_lasting]), at(_lasting));
    expect(
      lasting(['/content/a.png', _temporary], ['/content/a.png', _lasting]),
      at(_lasting),
    );
    // Another number of pictures, or a temporary one there as well.
    expect(lasting([_temporary], [_lasting, _lasting]), isNull);
    expect(lasting([_temporary], []), isNull);
    expect(lasting([_temporary], [_temporary]), isNull);
    expect(lasting([_temporary], ['']), isNull);
    expect(lasting(['/content/a.png'], [_lasting]), isNull);
  });

  group('on the page', () {
    /// The answers of the client arrive outside of the test's clock.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      await tester.pumpAndSettle();
    }

    Future<void> show(
      WidgetTester tester,
      Future<http.Response> Function(http.Request) news, {
      String course = 'graph-123-id',
      String body = '',
      List<String>? asked,
    }) async {
      final client = (await tester.runAsync(
        () => learningClient(_amathuba(news, asked: asked)),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              child: AnnouncementContent(
                client: client,
                courseId: course,
                id: '77',
                announcement: AmathubaAnnouncement.fromJson({
                  'title': _title,
                  'bodyHtml': body,
                }),
                words: LearningProse(body, client: client),
              ),
            ),
          ),
        ),
      );
      await settle(tester);
    }

    testWidgets('the files are asked for together with the words', (
      tester,
    ) async {
      final words = Completer<void>(), asked = <String>[];
      var fails = true;
      final course = _amathuba(
        (_) async => learningResponse(_news(77, _title, files: ['Note.pdf'])),
        asked: asked,
      );
      final client = (await tester.runAsync(
        () => learningClient((request) async {
          if (request.url.path != '/graphql' ||
              (jsonDecode(request.body) as Map)['operationName'] ==
                  'EnrollmentPage') {
            return course(request);
          }
          await words.future;
          return fails
              ? http.Response('', 503)
              : learningResponse({
                  'data': {
                    'announcement': {'id': '77', 'title': _title},
                  },
                });
        }),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: AmathubaAnnouncementPage(
            id: '77',
            client: client,
            update: AmathubaUpdate.fromJson({
              'id': 'update',
              'message': _title,
              'announcementId': '77',
              'organization': {'id': graphId(123), 'name': 'Course'},
            }),
          ),
        ),
      );
      // Waiting for the words, and the skeleton never settles.
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      expect(asked, ['/d2l/api/le/1.95/123/news/77']);
      expect(find.text('Note.pdf'), findsNothing);

      // Without the words the files are no page either, and nothing breaks.
      words.complete();
      await settle(tester);
      expect(find.text('Note.pdf'), findsNothing);
      expect(tester.takeException(), isNull);

      fails = false;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(find.text('Note.pdf'), findsOneWidget);
    });

    testWidgets('a file opens in Ridge', (tester) async {
      final asked = <String>[];
      await show(
        tester,
        (_) async => learningResponse(_news(77, _title, files: ['Note.pdf'])),
        asked: asked,
      );
      expect(find.text('Attached file'), findsOneWidget);
      await tester.tap(find.text('Note.pdf'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(RidgeViewer), findsOneWidget);
      expect(asked.last, '/d2l/api/le/1.95/123/news/77/attachments/1');
    });

    testWidgets('a screen reader gets text, heading and file apart', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await show(
        tester,
        (_) async => learningResponse(_news(77, _title, files: ['Note.pdf'])),
        body:
            '<p>Hi everyone</p><p>Please read the attached.</p>'
            '<p>Then <a href="https://www.uct.ac.za/a">the rules</a></p>',
      );
      expectApart(
        tester,
        text: ['Hi everyone', 'Please read the attached.'],
        headings: ['Attached file'],
        buttons: [RegExp(r'Note\.pdf\nPDF · 2 KB')],
      );
      expect(
        spoken(tester).where((stop) => stop.words == 'the rules').single.tap,
        isTrue,
      );
      handle.dispose();
    });

    testWidgets('nothing is said about no files', (tester) async {
      await show(tester, (_) async => learningResponse(_news(77, _title)));
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('not knowing is said, with what helps', (tester) async {
      const words = 'Ridge couldn’t check whether this has files.';
      var works = false;
      await show(
        tester,
        (_) async => works
            ? learningResponse(_news(77, _title, files: ['Note.pdf']))
            : learningResponse({}, status: 500),
      );
      expect(find.text(words), findsOneWidget);
      works = true;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(find.text('Note.pdf'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await show(tester, (_) async => learningResponse({}, status: 403));
      expect(find.text(words), findsOneWidget);
      expect(find.text('Open Announcements in Amathuba'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);

      // Without a number there is no page of the course to open.
      await tester.pumpWidget(const SizedBox());
      await show(
        tester,
        (_) async => learningResponse([]),
        course: graphId(789),
      );
      expect(find.text(words), findsOneWidget);
      expect(find.text('Open Amathuba'), findsOneWidget);
    });

    testWidgets('a picture comes from where the news has it', (tester) async {
      final asked = <String>[];
      await show(
        tester,
        (r) async => r.url.path == _lasting
            ? _picture()
            : learningResponse(
                _news(77, _title, html: '<p><img src="$_lasting"></p>'),
              ),
        body: '<p><img src="$_temporary"></p>',
        asked: asked,
      );
      expect(
        find.descendant(
          of: find.byType(LecturerPicture),
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );
      expect(asked, ['/d2l/api/le/1.95/123/news/77', _lasting]);
    });

    testWidgets('one that is gone everywhere is one plain line', (
      tester,
    ) async {
      for (final status in [404, 403]) {
        await show(
          tester,
          (r) async => r.url.path == _temporary
              ? learningResponse({}, status: status)
              : learningResponse(
                  _news(77, _title, html: '<p><img src="$_temporary"></p>'),
                ),
          body: '<p><img src="$_temporary"></p>',
        );
        expect(
          find.text('This picture is no longer on Amathuba.'),
          findsOneWidget,
        );
        expect(find.text('Try again'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('while the news is not answering it is not called gone', (
      tester,
    ) async {
      var works = false;
      await show(
        tester,
        (r) async => !works
            ? learningResponse({}, status: 500)
            : r.url.path == _lasting
            ? _picture()
            : learningResponse(
                _news(77, _title, html: '<p><img src="$_lasting"></p>'),
              ),
        body: '<p><img src="$_temporary"></p>',
      );
      expect(find.textContaining('no longer'), findsNothing);
      expect(find.textContaining('didn’t load'), findsOneWidget);
      works = true;
      await tester.tap(find.text('Try again').first);
      await settle(tester);
      expect(find.byType(Image), findsOneWidget);
    });
  });

  test('the shape of an address says nothing of the address', () {
    for (final (address, shape) in [
      ('Image.png', 'relative x.png'),
      ('../Thabo M.jpg?x1=2', 'relative ../x.jpg ?x'),
      (
        'https://amathuba.uct.ac.za/d2l/le/news/4711/Secret.png?ou=1&name=T',
        'absolute d2l/le/news/#/x.png ?ou&x',
      ),
      (
        '/content/enforced/12345-CSC2002S_2026/Map of labs.png',
        'from the top content/enforced/#-x/x.png',
      ),
      (_temporary, 'from the top d2l/lp/files/temp/x.png/view'),
      ('/JDOEXX001/a.secret', 'from the top x/x'),
      ('data:image/png;base64,AAAA', 'data'),
      ('', 'empty'),
    ]) {
      expect(addressShape(address), shape);
    }
  });
}
