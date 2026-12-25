import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/exams/exam_http_session.dart';
import 'package:ridge/api/exams/exam_web_session.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:ridge/features/exams/exam_session_host.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'exam_site_fixture.dart';
import 'support/page_web_view.dart';

void main() {
  setUp(FakePageWebView.install);

  WebExamSession session({
    String cookies = 'exam-session=fake',
    required http.Response Function() answers,
  }) => WebExamSession(
    http: ExamHttpSession(
      cookieReader: () async => cookies,
      client: MockClient((_) async => answers()),
    ),
  );

  test('a list that plain requests can read needs no web view', () async {
    final reader = session(answers: () => http.Response(examListPage(), 200));
    expect(await reader.readTimetable(), contains('ABC1234S'));
    reader.close();
    expect(reader.page.value, isNull);
    expect(FakePageWebView.last, isNull);
  });

  testWidgets('without a sign-in there the page is opened, attached and left', (
    tester,
  ) async {
    late WebExamSession reader;
    final portal = StudentPortal(
      client: MockClient((_) async => http.Response('', 503)),
      cookieReader: () async => '',
    )..authenticated = true;
    final sync = ExamSync(
      portal,
      () => reader = session(
        cookies: '',
        answers: () => throw StateError('Must not request'),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ExamSessionHost(sync: sync, child: const Text('Ridge')),
      ),
    );
    final refresh = sync.refresh();
    await tester.pump();
    await tester.pump();

    final page = FakePageWebView.last!;
    expect(page.asked, [examStudentUrl]);
    final attached = find.byType(WebViewWidget, skipOffstage: false);
    expect(
      tester.widget<WebViewWidget>(attached).platform.params.controller,
      page,
    );
    expect(await page.goes('https://login.microsoftonline.com/x'), isTrue);
    expect(await page.goes('https://other.example/'), isFalse);

    // Its sign-in page stays, so only the student can go on.
    page.arrives('https://login.microsoftonline.com/x');
    await tester.pump(const Duration(seconds: 3));
    await refresh;
    await tester.pump();
    expect(sync.needsSignIn, isTrue);
    expect(page.asked.last, 'about:blank');
    expect(attached, findsNothing);
    expect(await page.goes(examStudentUrl), isFalse);
    expect(reader.page.value, isNotNull);

    await tester.pumpWidget(const SizedBox());
    sync.dispose();
    portal.dispose();
  });

  // Not after the 25 seconds that the exam site has for its answer.
  for (final (stage, ready) in const [
    ('for the cookies', 0),
    ('for the list', 1),
    ('for the page', 2),
  ]) {
    for (final how in ['a sign-out', 'the official page', 'the end of Ridge']) {
      testWidgets('$how ends a reading that waits $stage, at once', (
        tester,
      ) async {
        FlutterSecureStorage.setMockInitialValues({});
        // A sign-out switches the notifications off, and waits for that.
        final messenger = tester.binding.defaultBinaryMessenger;
        const session = MethodChannel('ridge/session');
        messenger.setMockMethodCallHandler(session, (_) async => null);
        addTearDown(() => messenger.setMockMethodCallHandler(session, null));
        final portal = StudentPortal(
          client: MockClient((_) async => http.Response('', 503)),
          cookieReader: () async => '',
          cookieClearer: () async {},
        )..authenticated = true;
        late WebExamSession reader;
        final cookies = Completer<String>(), site = _SilentClient();
        final sync = ExamSync(
          portal,
          () => reader = WebExamSession(
            http: ExamHttpSession(
              cookieReader: () => switch (ready) {
                0 => cookies.future,
                1 => Future.value('exam-session=fake'),
                _ => Future.value(''),
              },
              client: site,
            ),
          ),
        );
        var ended = false;
        sync.refresh().whenComplete(() => ended = true);
        await tester.pump();
        await tester.pump();
        expect(ended, isFalse);
        expect(reader.page.value, ready == 2 ? isNotNull : isNull);

        Future<void>? left;
        switch (how) {
          case 'a sign-out':
            left = portal.signOut();
          case 'the official page':
            sync.beginInteraction();
          default:
            sync.dispose();
        }
        await tester.pump();
        expect(ended, isTrue);
        if (ready == 2) {
          expect(FakePageWebView.last!.asked.last, 'about:blank');
        }

        // Cookies that come now belong to a reading that is over.
        cookies.complete('exam-session=fake');
        await tester.pump();
        expect(site.asked, ready == 1 ? 1 : 0);
        expect(reader.page.value, ready == 2 ? isNotNull : isNull);

        // The test itself looks for timers that are left.
        if (left != null) {
          await tester.pump(const Duration(seconds: 15));
          await left;
        }
        if (how != 'the end of Ridge') sync.dispose();
        portal.dispose();
      });
    }
  }
}

/// UCT has the question and says nothing, until nobody asks any more.
class _SilentClient extends http.BaseClient {
  final _waiting = <Completer<http.StreamedResponse>>[];

  int get asked => _waiting.length;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final answer = Completer<http.StreamedResponse>();
    _waiting.add(answer);
    return answer.future;
  }

  @override
  void close() {
    for (final answer in _waiting) {
      answer.completeError(http.RequestAbortedException());
    }
  }
}
