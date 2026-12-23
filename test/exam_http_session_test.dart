import 'dart:async';

import 'package:ridge/api/exams/exam_http_session.dart';
import 'package:ridge/data/exams/exam_entry.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:ridge/data/exams/exam_timetable.dart';
import 'package:ridge/data/portal/portal_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'exam_site_fixture.dart';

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
    await expectLater(session.readTimetable(), throwsA(isA<PortalException>()));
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

  group('UCT’s page in front of the list', () {
    ExamHttpSession through(FakeExamSite site, {String? agreed}) {
      final session = ExamHttpSession(
        cookieReader: () async => 'exam-session=fake',
        client: site.client,
      )..agreed = () async => agreed;
      addTearDown(session.close);
      return session;
    }

    test('is answered for a student who agreed to its words', () async {
      final site = FakeExamSite(list: examListPage());
      final source = await through(site, agreed: examSentence).readTimetable();
      expect(parseExamTimetable(source).single.courseCode, 'ABC1234S');
      expect(site.way, [
        'GET List.aspx',
        'GET /StudentTimeTable.aspx',
        'POST /StudentTimeTable.aspx',
        'GET List.aspx',
      ]);
      final sent = site.asked[2].bodyFields;
      expect(sent['ctl00\$studentnumber'], examStudent);
      expect(site.asked.every((r) => !r.followRedirects), isTrue);
      expect(
        site.asked.last.headers['Cookie'],
        'exam-session=fake; way=through',
      );
      // The next look needs one request.
      site.asked.clear();
      await through(site, agreed: examSentence).readTimetable();
      expect(site.way, ['GET List.aspx']);
    });

    test('is never answered for anybody else', () async {
      for (final agreed in [null, 'I accept the policy', '$examSentence.']) {
        final site = FakeExamSite();
        await expectLater(
          through(site, agreed: agreed).readTimetable(),
          throwsA(
            isA<ExamAgreementRequired>()
                .having((e) => e.agreement.sentence, 'words', examSentence)
                .having(
                  (e) => '${e.agreement.rules}',
                  'rules',
                  'https://examtimetable.uct.ac.za/Exams%20Policy%20Manual.htm',
                ),
          ),
        );
        expect(site.asked.where((r) => r.method == 'POST'), isEmpty);
      }
    });

    test('is asked for when the list says nothing Ridge knows', () async {
      final site = FakeExamSite()
        ..before = () => http.Response('<p>Student number</p>', 200);
      final source = await through(site, agreed: examSentence).readTimetable();
      expect(parseExamTimetable(source), isEmpty);
    });

    test('may stand at the address of the list as well', () async {
      final site = FakeExamSite()
        ..before = () => http.Response(examEntryPage(), 200);
      final source = await through(site, agreed: examSentence).readTimetable();
      expect(source, examNothingPage);
    });

    test('that comes back again and again ends in a question', () async {
      final site = FakeExamSite(entry: examEntryPage(state: 'other'));
      await expectLater(
        through(site, agreed: examSentence).readTimetable(),
        throwsA(isA<ExamInteractionRequired>()),
      );
      expect(site.asked.length, lessThan(7));
    });

    test('is no reason to send anything to another host', () async {
      final site = FakeExamSite(
        entry: examEntryPage().replaceFirst(
          './StudentTimeTable.aspx',
          'https://example.org/StudentTimeTable.aspx',
        ),
      );
      await expectLater(
        through(site, agreed: examSentence).readTimetable(),
        throwsA(isA<ExamInteractionRequired>()),
      );
      expect(site.asked.where((r) => r.method == 'POST'), isEmpty);
    });

    test('that looks different is not answered', () {
      final page = examEntryPage(), at = Uri.parse(examStudentUrl);
      expect(ExamEntry.read(page, at), isNotNull);
      for (final other in [
        page.replaceFirst('value="Continue"', 'value="Accept and pay"'),
        page.replaceFirst('</form>', '<input type="checkbox" name="b"></form>'),
        page.replaceFirst('</form>', '<input type="password"></form>'),
        page.replaceFirst('method="post"', 'method="get"'),
        examNothingPage,
      ]) {
        expect(ExamEntry.read(other, at), isNull);
      }
    });
  });
}
