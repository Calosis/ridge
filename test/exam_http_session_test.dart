import 'dart:async';

import 'package:ridge/api/exams/exam_http_session.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:ridge/data/exams/exam_timetable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Synthetic data with the observed card layout. No personal timetable is stored.
const syntheticTimetable = '''<nav>2027 exams timetable for SAMPLE001</nav>
<div class="card m-2 text-truncate bg-info">
<div class="card-header h6 px-2 py-1">Monday, 13 December
<span class="float-right">09:00 AM</span><br>ABC1234S Paper 1</div>
<div class="card-body small p-1">Example subject<br>
Reading time: 0hrs 15min<br>Writing time: 2hrs<br>Total duration: 2hrs 15min<br>
Example Hall<br>Seat#: 1</div></div>''';

void main() {
  test('background refresh uses exam cookies at the fixed origin without redirects', () async {
    final session = ExamHttpSession(
      cookieReader: () async => 'exam-session=fake',
      client: MockClient((r) async {
        expect(r.url.toString(), examListUrl);
        expect(r.followRedirects, isFalse);
        expect(r.headers['Cookie'], 'exam-session=fake');
        expect(r.headers.containsKey('Authorization'), isFalse);
        return http.Response(syntheticTimetable, 200);
      }),
    );
    final events = parseExamTimetable(await session.readTimetable());
    expect(events.single.start, DateTime.utc(2027, 12, 13, 7));
    expect(events.single.end, DateTime.utc(2027, 12, 13, 9, 15));
    session.close();
  });
  test('missing exam session triggers SSO without making an unauthenticated request', () async {
    final session = ExamHttpSession(
      cookieReader: () async => '',
      client: MockClient((_) async => throw StateError('Must not request')),
    );
    await expectLater(
      session.readTimetable(),
      throwsA(isA<ExamInteractionRequired>()),
    );
    session.close();
  });
  test(
    'a redirect requests SSO without sending exam cookies to its target',
    () async {
      var calls = 0;
      final session = ExamHttpSession(
        cookieReader: () async => 'exam-session=fake',
        client: MockClient((r) async {
          calls++;
          return http.Response(
            '',
            302,
            headers: {'location': 'https://login.microsoftonline.com/example'},
          );
        }),
      );
      await expectLater(
        session.readTimetable(),
        throwsA(isA<ExamInteractionRequired>()),
      );
      expect(calls, 1);
      session.close();
    },
  );
  test('policy page requires continuation; a server failure remains a connection error', () async {
    var policy = true;
    final session = ExamHttpSession(
      cookieReader: () async => 'exam-session=fake',
      client: MockClient(
        (_) async => policy
            ? http.Response('<input type="checkbox">Exams policy', 200)
            : http.Response('', 503),
      ),
    );
    await expectLater(
      session.readTimetable(),
      throwsA(isA<ExamInteractionRequired>()),
    );
    policy = false;
    await expectLater(session.readTimetable(), throwsStateError);
    session.close();
  });
  test('sign-out while reading cookies prevents the request', () async {
    final cookie = Completer<String>();
    final session = ExamHttpSession(
      cookieReader: () => cookie.future,
      client: MockClient((_) async => throw StateError('Must not request')),
    );
    final pending = session.readTimetable();
    session.close();
    cookie.complete('exam-session=fake');
    await expectLater(pending, throwsStateError);
  });
}
