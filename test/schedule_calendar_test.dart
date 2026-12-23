import 'dart:async';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/schedule_calendar.dart';
import 'package:flutter_test/flutter_test.dart';

class CalendarPortal extends StudentPortal {
  final calls =
      <({DateTime start, DateTime end, Completer<CalendarFeed> result})>[];
  int version = 0;

  @override
  int get generation => version;

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) {
    final result = Completer<CalendarFeed>();
    calls.add((start: start, end: end, result: result));
    return result.future;
  }

  void signOutForTest() {
    authenticated = false;
    version++;
    notifyListeners();
  }
}

final lecture = StudentEvent.fromJson({
  'desc1': 'CSC2002S/LEC',
  'start': '2026-10-23T09:00:00+02:00',
  'end': '2026-10-23T10:00:00+02:00',
}, calendar: 'Timetable PI');

CalendarFeed feed([List<StudentEvent> events = const []]) =>
    CalendarFeed(events: events, errors: const []);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late CalendarPortal portal;
  late ScheduleCalendar calendar;
  setUp(() {
    portal = CalendarPortal()..authenticated = true;
    calendar = ScheduleCalendar(portal);
  });
  tearDown(() {
    calendar.dispose();
    portal.dispose();
  });
  test('live legacy fields and blank modern aliases retain titles, notes and venues', () {
    final event = StudentEvent.fromJson({
      'description1': '',
      'desc1': 'CSC2002S/LEC',
      'desc2': 'CSC2002S',
      'desc3': 'LEC',
      'locCode': 'Lecture Theatre 1',
      'start': '2026-10-23T09:00:00+02:00',
      'end': '2026-10-23T10:00:00+02:00',
    }, calendar: 'Timetable PI');
    expect(event.title, 'CSC2002S/LEC');
    expect(event.subtitle, 'CSC2002S');
    expect(event.details, 'LEC');
    expect(event.courseCode, 'CSC2002S');
    expect(event.location, 'Lecture Theatre 1');
    expect(hhmm(event.start!), '09:00');
  });
  test('October navigation requests the correct SAST week and caches it independently of November', () async {
    final october = calendar.showWeek(DateTime.utc(2026, 10, 23));
    expect(portal.calls.single.start, DateTime.utc(2026, 10, 18, 22));
    expect(portal.calls.single.end, DateTime.utc(2026, 10, 25, 22));
    portal.calls.single.result.complete(feed([lecture]));
    await october;
    expect(calendar.feed!.events.single.title, 'CSC2002S/LEC');
    expect(lecture.courseCode, 'CSC2002S');
    final november = calendar.showWeek(DateTime.utc(2026, 11, 15));
    expect(calendar.feed, isNull);
    portal.calls.last.result.complete(feed());
    await november;
    await calendar.showWeek(DateTime.utc(2026, 10, 22));
    expect(portal.calls.length, 2);
    expect(calendar.feed!.events, [lecture]);
    final forced = calendar.showWeek(DateTime.utc(2026, 10, 23), force: true);
    expect(portal.calls.length, 3);
    portal.calls.last.result.complete(feed([lecture]));
    await forced;
  });
  test(
    'late responses from another week cannot overwrite the selected date',
    () async {
      final october = calendar.showWeek(DateTime.utc(2026, 10, 23));
      final november = calendar.showWeek(DateTime.utc(2026, 11, 15));
      portal.calls.last.result.complete(feed());
      await november;
      portal.calls.first.result.complete(feed([lecture]));
      await october;
      expect(calendar.week, DateTime.utc(2026, 11, 9));
      expect(calendar.feed!.events, isEmpty);

      await calendar.showWeek(DateTime.utc(2026, 10, 23));
      expect(portal.calls.length, 2);
      expect(calendar.feed!.events, [lecture]);
    },
  );
  test('Returning to an in-flight week reuses its request', () async {
    final october = calendar.showWeek(DateTime.utc(2026, 10, 23));
    final november = calendar.showWeek(DateTime.utc(2026, 11, 15));
    final returned = calendar.showWeek(DateTime.utc(2026, 10, 23));
    expect(portal.calls.length, 2);

    portal.calls[1].result.complete(feed());
    await november;
    expect(calendar.loading, isTrue);
    expect(calendar.feed, isNull);

    portal.calls[0].result.complete(feed([lecture]));
    await Future.wait([october, returned]);
    expect(calendar.week, DateTime.utc(2026, 10, 19));
    expect(calendar.feed!.events, [lecture]);
    expect(calendar.loading, isFalse);
  });

  test(
    'failed refresh keeps the saved week, and says nothing while it is good',
    () async {
      var request = calendar.showWeek(DateTime.utc(2026, 10, 23));
      portal.calls.last.result.complete(feed([lecture]));
      await request;
      request = calendar.showWeek(DateTime.utc(2026, 10, 23), force: true);
      portal.calls.last.result.completeError(Exception('offline'));
      await request;
      expect(calendar.feed!.events, [lecture]);
      expect(calendar.trouble, isNotNull, reason: 'for a student who asked');
      expect(calendar.error, isNull);
      expect(calendar.loading, isFalse);
    },
  );
  test('sign-out clears all weeks and rejects delayed personal data', () async {
    final request = calendar.showWeek(DateTime.utc(2026, 10, 23));
    portal.signOutForTest();
    portal.calls.last.result.complete(feed([lecture]));
    await request;
    expect(calendar.feed, isNull);
    expect(calendar.loading, isFalse);
  });
  test('disposing while loading does not notify or restore events', () async {
    final local = ScheduleCalendar(portal);
    final request = local.showWeek(DateTime.utc(2026, 10, 23));
    local.dispose();
    portal.calls.last.result.complete(feed([lecture]));
    await request;
    expect(local.feed, isNull);
  });
}
