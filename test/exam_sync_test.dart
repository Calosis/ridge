import 'dart:async';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:flutter_test/flutter_test.dart';

const page = '''<nav>2026 Year-end exams timetable for TESTST001</nav>
<div class="card"><div class="card-header">Friday, 20 November INF2011S Paper 1 <span>14:00 PM</span></div>
<div class="card-body">Total duration: 3hrs<br>INF Dept<br>Seat#: N/A</div></div>''';

class TestPortal extends StudentPortal {
  int version = 0;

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
  setUp(() {
    portal = TestPortal()..authenticated = true;
    readers = [];
    sync = ExamSync(portal, () {
      final reader = FakeSession();
      readers.add(reader);
      return reader;
    });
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
      expect(sync.error, contains('too long'));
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
    'automatic refresh runs every five minutes and pauses at a checkpoint',
    (tester) async {
      sync.start();
      readers.single.result.complete(page);
      await tester.pump();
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
}
