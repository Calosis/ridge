import 'dart:async';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/api/exams/exam_http_session.dart';
import 'package:ridge/data/exams/exam_changes.dart';

import 'exam_site_fixture.dart';

const page = '''<nav>2026 Year-end exams timetable for TESTST001</nav>
<div class="card"><div class="card-header">Friday, 20 November INF2011S Paper 1 <span>14:00 PM</span></div>
<div class="card-body">Total duration: 3hrs<br>INF Dept<br>Seat#: N/A</div></div>''';

/// Made up: UCT's list page with nothing on it.
const emptyPage = '<nav>2026 exams timetable for TESTST001</nav>';

class TestPortal extends StudentPortal {
  int version = 0;

  /// The phone has not yet handed over the saved exams.
  Completer<void>? reading;

  @override
  Future<void> get examsRestored => reading?.future ?? Future.value();

  @override
  int get generation => version;

  void changeAccount({bool signedIn = true}) {
    version++;
    authenticated = signedIn;
    examEvents = [];
    examsUpdated = null;
    notifyListeners();
  }
}

class FakeSession implements ExamSession {
  final result = Completer<String>();
  bool closed = false;

  @override
  Future<String> readTimetable() => result.future;

  @override
  void close() {
    closed = true;
  }
}

void main() {
  test('stale timetable warning starts strictly after 48 hours', () {
    final now = DateTime.utc(2026, 11, 16, 12);
    expect(examTimetableIsStale(null, now), isFalse);
    expect(examTimetableIsStale(now, now), isFalse);
    expect(
      examTimetableIsStale(now.subtract(const Duration(days: 2)), now),
      isFalse,
    );
    expect(
      examTimetableIsStale(
        now.subtract(const Duration(days: 2, seconds: 1)),
        now,
      ),
      isTrue,
    );
  });

  late TestPortal portal;
  late ExamSync sync;
  late List<FakeSession> readers;
  late DateTime now;
  setUp(() {
    portal = TestPortal()..authenticated = true;
    readers = [];
    now = DateTime.utc(2026, 11, 1, 8);
    sync = ExamSync(portal, () {
      final reader = FakeSession();
      readers.add(reader);
      return reader;
    }, now: () => now);
  });
  tearDown(() {
    sync.dispose();
    portal.dispose();
  });
  test('signed-out visitors never start an exam request', () async {
    portal.authenticated = false;
    await sync.refresh();
    expect(readers, isEmpty);
  });
  test('sync imports exams without interactive sign-in and avoids duplicate requests', () async {
    final pending = sync.refresh();
    await sync.refresh();
    expect(readers, hasLength(1));
    readers.single.result.complete(page);
    await pending;
    expect(portal.examEvents.single.start, DateTime.utc(2026, 11, 20, 12));
    expect(portal.examsUpdated, isNotNull);
    expect(sync.needsInteraction, isFalse);
    expect(sync.loading, isFalse);
  });
  test(
    'policy or MFA checkpoint asks for continuation, preserving last data',
    () async {
      portal.updateExams([]);
      final updated = portal.examsUpdated;
      final pending = sync.refresh();
      readers.single.result.completeError(const ExamInteractionRequired());
      await pending;
      expect(sync.needsInteraction, isTrue);
      expect(sync.error, isNull);
      expect(portal.examsUpdated, updated);
    },
  );
  test(
    'malformed response and transport failure retain the previous timetable',
    () async {
      sync.importPage(page, portal.generation);
      final previous = portal.examEvents;
      var pending = sync.refresh();
      readers.last.result.complete('<html>Sign in</html>');
      await pending;
      expect(portal.examEvents, same(previous));
      expect(sync.error, isNotNull);
      pending = sync.refresh();
      readers.last.result.completeError(StateError('Offline'));
      await pending;
      expect(portal.examEvents, same(previous));
    },
  );
  test(
    'account change rejects both old reader and interactive responses',
    () async {
      final generation = portal.generation;
      final pending = sync.refresh();
      portal.changeAccount();
      expect(readers.single.closed, isTrue);
      readers.single.result.complete(page);
      await pending;
      sync.importPage(page, generation);
      expect(portal.examEvents, isEmpty);
    },
  );
  test(
    'sign-out cancels sync; a late response cannot restore private data',
    () async {
      final pending = sync.refresh();
      portal.changeAccount(signedIn: false);
      readers.single.result.complete(page);
      await pending;
      expect(sync.loading, isFalse);
      expect(portal.examEvents, isEmpty);
      expect(portal.examsUpdated, isNull);
    },
  );
  test('canceling Continue does not restart the login loop', () async {
    final pending = sync.refresh();
    readers.single.result.completeError(const ExamInteractionRequired());
    await pending;
    sync.beginInteraction();
    await sync.refresh();
    expect(readers, hasLength(1));
    sync.endInteraction();
    expect(readers, hasLength(1));
    expect(sync.needsInteraction, isTrue);
    expect(sync.loading, isFalse);
  });
  testWidgets(
    'successful Continue waits five minutes before the next refresh',
    (tester) async {
      sync.start();
      readers.single.result.completeError(const ExamInteractionRequired());
      await tester.pump();
      sync.beginInteraction();
      expect(sync.importPage(page, portal.generation), isTrue);
      sync.endInteraction();
      expect(readers, hasLength(1));
      expect(sync.needsInteraction, isFalse);
      sync.setForeground(false);
      sync.setForeground(true);
      expect(readers, hasLength(1));
      await tester.pump(const Duration(minutes: 4));
      expect(readers, hasLength(1));
      await tester.pump(const Duration(minutes: 1));
      expect(readers, hasLength(2));
      readers.last.result.complete(page);
      await tester.pump();
      sync.dispose();
      sync = ExamSync(portal, FakeSession.new);
    },
  );
  testWidgets(
    'a hung reader times out without claiming UCT needs interaction',
    (tester) async {
      sync.start();
      await tester.pump(const Duration(seconds: 31));
      expect(sync.loading, isFalse);
      expect(sync.needsInteraction, isFalse);
      expect(sync.error, contains('isn’t answering'));
      expect(readers.single.closed, isTrue);
      expect(sync.session, isNull);
      readers.single.result.complete(page);
      await tester.pump();
      expect(portal.examEvents, isEmpty);
      sync.dispose();
      sync = ExamSync(portal, FakeSession.new);
    },
  );
  test(
    'background pauses automatic requests, foreground resumes them',
    () async {
      sync.setForeground(false);
      sync.start();
      expect(readers, isEmpty);
      sync.setForeground(true);
      expect(readers, hasLength(1));
      readers.single.result.complete(page);
      await Future<void>.delayed(Duration.zero);
      expect(portal.examEvents, hasLength(1));
    },
  );
  testWidgets(
    'Ridge looks every five minutes near an exam and pauses at a checkpoint',
    (tester) async {
      now = DateTime.utc(2026, 11, 14, 8);
      sync.start();
      readers.single.result.complete(page);
      await tester.pump();
      now = now.add(const Duration(minutes: 5));
      await tester.pump(const Duration(minutes: 5));
      expect(readers, hasLength(2));
      readers.last.result.completeError(const ExamInteractionRequired());
      await tester.pump();
      await tester.pump(const Duration(minutes: 10));
      expect(readers, hasLength(2));
      expect(sync.needsInteraction, isTrue);
      sync.dispose();
      // tearDown may dispose again; use a fresh inactive coordinator.
      sync = ExamSync(portal, FakeSession.new);
    },
  );
  Future<void> answer(Object result) async {
    final pending = sync.refresh();
    if (result is String) {
      readers.last.result.complete(result);
    } else {
      readers.last.result.completeError(result);
    }
    await pending;
  }

  test('an empty list is an answer, and not a failure', () async {
    await answer(emptyPage);
    expect(portal.examsUpdated, isNotNull);
    expect(portal.examEvents, isEmpty);
    expect(sync.needsInteraction, isFalse);
    expect(sync.error, isNull);
    expect(sync.unlisted, isFalse);
  });
  test('an empty list never removes exams that are still ahead', () async {
    await answer(page);
    final saved = portal.examEvents, checked = portal.examsUpdated;
    await answer(emptyPage);
    expect(portal.examEvents, same(saved));
    expect(portal.examsUpdated, checked);
    expect(sync.unlisted, isTrue);
    expect(sync.importPage(emptyPage, portal.generation), isTrue);
    expect(portal.examEvents, same(saved));
    // UCT lists them again.
    await answer(page);
    expect(sync.unlisted, isFalse);
    expect(portal.examEvents, hasLength(1));
  });
  test('past exams stay on record when the next list is empty', () async {
    await answer(page);
    now = DateTime.utc(2027, 2, 1);
    await answer(emptyPage);
    expect(portal.examEvents, hasLength(1));
    expect(sync.unlisted, isFalse);
  });
  test('an empty list waits for the exams saved on the phone', () async {
    portal.reading = Completer();
    final pending = sync.refresh();
    readers.single.result.complete(emptyPage);
    await Future<void>.delayed(Duration.zero);
    expect(portal.examsUpdated, isNull);
    sync.importPage(page, portal.generation);
    portal.reading!.complete();
    await pending;
    expect(portal.examEvents, hasLength(1));
    expect(sync.unlisted, isTrue);
  });
  for (final (name, result) in <(String, Object)>[
    ('nothing is published', emptyPage),
    ('UCT wants a confirmation', const ExamInteractionRequired()),
    ('the page cannot be read', '<html>Something else</html>'),
  ]) {
    testWidgets('without exams Ridge looks once per opening: $name', (
      tester,
    ) async {
      void finish() => result is String
          ? readers.last.result.complete(result)
          : readers.last.result.completeError(result);

      sync.start();
      finish();
      await tester.pump();
      now = now.add(const Duration(hours: 3));
      await tester.pump(const Duration(hours: 3));
      expect(readers, hasLength(1));
      // Ridge was open all along.
      sync.setForeground(true);
      expect(readers, hasLength(1));

      sync.setForeground(false);
      sync.setForeground(true);
      expect(readers, hasLength(2));
      finish();
      await tester.pump();
      // Back within a minute.
      sync.setForeground(false);
      sync.setForeground(true);
      expect(readers, hasLength(2));
      sync.dispose();
      sync = ExamSync(portal, FakeSession.new);
    });
  }
  test('disposing rejects a delayed successful response', () async {
    final pending = sync.refresh();
    final disposed = sync;
    disposed.dispose();
    readers.single.result.complete(page);
    await pending;
    expect(portal.examEvents, isEmpty);
    sync = ExamSync(portal, FakeSession.new);
  });
  test('exam URL validation requires exact HTTPS origin and path', () {
    expect(isExamListAddress(Uri.parse(examListUrl)), isTrue);
    for (final url in [
      'http://examtimetable.uct.ac.za/StudentTimeTable_List.aspx',
      'https://examtimetable.uct.ac.za.evil.test/StudentTimeTable_List.aspx',
      'https://examtimetable.uct.ac.za:444/StudentTimeTable_List.aspx',
      'https://user@examtimetable.uct.ac.za/StudentTimeTable_List.aspx',
      examStudentUrl,
    ]) {
      expect(isExamListAddress(Uri.parse(url)), isFalse);
    }
  });

  testWidgets(
    'weeks before an exam, or when one is due, half an hour is enough',
    (tester) async {
      sync.start();
      readers.single.result.complete(page);
      await tester.pump();
      await tester.pump(const Duration(minutes: 29));
      expect(readers, hasLength(1));
      await tester.pump(const Duration(minutes: 1));
      expect(readers, hasLength(2));
      readers.last.result.complete(page);
      await tester.pump();
      sync.dispose();

      // No exams yet, and UCT's timetable is expected.
      portal.changeAccount();
      readers.clear();
      sync = ExamSync(portal, () {
        final reader = FakeSession();
        readers.add(reader);
        return reader;
      }, now: () => now)..expecting = () => true;
      sync.start();
      readers.last.result.complete(emptyPage);
      await tester.pump();
      now = now.add(const Duration(minutes: 30));
      await tester.pump(const Duration(minutes: 30));
      expect(readers, hasLength(2));
      readers.last.result.complete(emptyPage);
      await tester.pump();
      sync.dispose();
      sync = ExamSync(portal, FakeSession.new);
    },
  );

  test('the student agrees once, and Ridge goes on by itself', () async {
    final site = FakeExamSite(list: examListPage());
    portal.personId = '1234567';
    final sync = ExamSync(
      portal,
      () => ExamHttpSession(
        cookieReader: () async => 'exam-session=fake',
        client: site.client,
      ),
      now: () => DateTime.utc(2026, 12, 22),
    );
    addTearDown(sync.dispose);
    await sync.refresh();
    expect(sync.agreement!.sentence, examSentence);
    expect(sync.needsInteraction, isTrue);
    expect(portal.examsUpdated, isNull);
    expect(site.asked.where((r) => r.method == 'POST'), isEmpty);

    await sync.agree();
    expect(sync.agreement, isNull);
    expect(sync.needsInteraction, isFalse);
    expect(portal.examEvents.single.courseCode, 'ABC1234S');

    // A new session at UCT, days later.
    site.through = false;
    await sync.refresh();
    expect(sync.agreement, isNull);
    expect(site.through, isTrue);

    // Other words are another question.
    site
      ..through = false
      ..entry = examEntryPage(sentence: 'I accept every rule in the ');
    await sync.refresh();
    expect(sync.agreement!.sentence, startsWith('I accept every rule'));
    expect(portal.examEvents, hasLength(1));
  });

  test('UCT’s answer names the exams it has nothing for', () async {
    await answer(examNothingPage);
    expect(sync.none, isTrue);
    expect(sync.period!.year, 2027);
    expect(sync.error, isNull);
  });

  test('what UCT moves is kept with what it was before', () async {
    now = DateTime.utc(2026, 12, 22);
    await answer(examListPage());
    expect(sync.changesOf(portal.examEvents.single), isEmpty);
    await answer(examListPage(venue: 'Other Hall', seat: '20'));
    await answer(
      examListPage(
        venue: 'Third Hall',
        seat: '20',
        date: 'Tuesday, 12 January',
      ),
    );
    final exam = portal.examEvents.single;
    expect(
      {for (final c in sync.changesOf(exam)) c.part: c.before},
      {
        ExamPart.venue: 'Example Hall',
        ExamPart.seat: '14',
        ExamPart.day: '2027-01-11T07:00:00.000Z',
      },
    );
    // An empty or a strange answer takes nothing away.
    await answer(examNothingPage);
    expect(portal.examEvents.single, same(exam));
    await answer('<p>Something else</p>');
    expect(sync.changesOf(exam), hasLength(3));
    // A week later nobody needs to hear of it any more.
    now = DateTime.utc(2026, 12, 30);
    await answer(
      examListPage(
        venue: 'Third Hall',
        seat: '20',
        date: 'Tuesday, 12 January',
      ),
    );
    expect(sync.changesOf(portal.examEvents.single), isEmpty);
  });
}
