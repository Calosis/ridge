import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/personal/free_time.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/student_timetable.dart';
import 'package:ridge/data/study/study_planner.dart';
import 'package:shared_preferences/shared_preferences.dart';

StudentEvent event(
  String code,
  String from,
  String to, {
  String calendar = 'Lectures',
}) => StudentEvent.fromJson({
  'description1': calendar == 'Examinations' ? '$code Exam' : code,
  'courseCode': code,
  'start': '$from:00+02:00',
  'end': '$to:00+02:00',
}, calendar: calendar);

/// Friday 13 November 2026, 09:00 in Cape Town.
final exam = StudyExam(
  course: 'CSC2002S',
  title: 'Computer Science 2002',
  start: DateTime.utc(2026, 11, 13, 7),
  end: DateTime.utc(2026, 11, 13, 9, 15),
);

/// Monday 2 November 2026, 10:00 on campus.
final now = DateTime.utc(2026, 11, 2, 10);

StudyPlanner planner({List<BusyTime> busy = const [], DateTime? at}) =>
    StudyPlanner(exam: exam, busy: busy, now: at ?? now);

class _Portal extends StudentPortal {
  final asked = <(DateTime, DateTime)>[];
  int failAfter = 99;
  List<String> errors = const [];
  List<String> calendars = const ['Lectures'];
  StudentSession? state;

  @override
  StudentSession get session => state ?? super.session;

  @override
  String get account => 'example-account';

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async {
    asked.add((start, end));
    if (asked.length > failAfter) throw const PortalException('offline');
    return CalendarFeed(
      events: [event('MAM1000W', '2026-11-03T10:00', '2026-11-03T10:45')],
      errors: errors,
      calendars: calendars,
    );
  }
}

void main() {
  test('sessions are spread up to the day before the exam', () {
    final slots = planner().propose(const StudyWishes(sessions: 5));
    expect(slots, hasLength(5));
    expect(slots.map((slot) => slot.day).toSet(), hasLength(5));
    expect(slots.first.start.isAfter(now), isTrue);
    expect(slots.last.day.isBefore(exam.day), isTrue);
    // Much the same time every day.
    expect(slots.map((slot) => slot.start.hour).toSet().length, lessThan(3));
  });

  test('the first session leaves time to get there', () {
    final slots = planner(at: DateTime.utc(2026, 11, 12, 13, 50))
        .propose(const StudyWishes(sessions: 1));
    expect(slots.single.start, DateTime.utc(2026, 11, 12, 15));
  });

  test('classes, entries and exams are kept free', () {
    final personal = PersonalEntry.between(
      id: 'w',
      title: 'Shift',
      start: DateTime.utc(2026, 11, 3, 11),
      end: DateTime.utc(2026, 11, 3, 15),
    );
    final busy = busyTimes(
      events: [event('MAM1000W', '2026-11-03T09:00', '2026-11-03T09:45')],
      exams: [
        event(
          'STA2020S',
          '2026-11-04T14:00',
          '2026-11-04T16:15',
          calendar: 'Examinations',
        ),
      ],
      personal: personal.between(
        DateTime.utc(2026, 11),
        DateTime.utc(2026, 11, 30),
      ),
    );
    final plan = planner(busy: busy);
    String clock(StudySlot slot) =>
        '${slot.start.hour}:${'${slot.start.minute}'.padLeft(2, '0')}';
    // Class until 09:45 and the shift from 13:00 to 17:00.
    expect(plan.free(DateTime.utc(2026, 11, 3), minutes: 60).map(clock), [
      '10:00',
      '10:30',
      '11:00',
      '18:00',
      '18:30',
      '19:00',
      '19:30',
      '20:00',
    ]);
    // An hour around the exam from 14:00 to 16:15.
    expect(plan.free(DateTime.utc(2026, 11, 4), minutes: 60).map(clock), [
      '9:00',
      '9:30',
      '10:00',
      '10:30',
      '11:00',
      '18:00',
      '18:30',
      '19:00',
      '19:30',
      '20:00',
    ]);
  });

  test('a day with another exam is only used when nothing else is left', () {
    final busy = busyTimes(
      exams: [
        event(
          'STA2020S',
          '2026-11-11T09:00',
          '2026-11-11T11:00',
          calendar: 'Examinations',
        ),
      ],
    );
    final at = DateTime.utc(2026, 11, 10, 8);
    final other = DateTime.utc(2026, 11, 11);
    final plan = planner(busy: busy, at: at);
    final few = plan.propose(const StudyWishes(sessions: 4));
    expect(few, hasLength(4));
    expect(few.where((slot) => slot.day == other), isEmpty);
    final many = plan.propose(const StudyWishes(sessions: 6));
    expect(many.where((slot) => slot.day == other), hasLength(2));
  });

  test('never more a day than wanted, and never invented room', () {
    final slots = planner(at: DateTime.utc(2026, 11, 11, 8))
        .propose(const StudyWishes(sessions: 10));
    expect(slots, hasLength(4));
    for (final day in slots.map((slot) => slot.day)) {
      final today = slots.where((slot) => slot.day == day).toList();
      expect(today, hasLength(2));
      expect(
        today[1].start.difference(today[0].end).inMinutes,
        greaterThanOrEqualTo(30),
      );
    }
  });

  test('only the chosen parts of the day are used', () {
    final slots = planner().propose(
      const StudyWishes(sessions: 6, minutes: 90, parts: {DayPart.evening}),
    );
    expect(slots, hasLength(6));
    expect(slots.every((slot) => slot.start.hour >= 18), isTrue);
    expect(
      slots.every((slot) => slot.end.hour * 60 + slot.end.minute <= 21 * 60),
      isTrue,
    );
  });

  test('sessions that are kept count, and are not proposed again', () {
    final kept = StudySlot(DateTime.utc(2026, 11, 12, 9), 60);
    final slots = planner(at: DateTime.utc(2026, 11, 12, 8))
        .propose(const StudyWishes(sessions: 3), kept: [kept]);
    expect(slots, hasLength(1));
    expect(slots.single, isNot(kept));
  });

  test('on the day of the exam there is nothing to propose', () {
    final plan = planner(at: DateTime.utc(2026, 11, 13, 6));
    expect(plan.days, isEmpty);
    expect(plan.propose(const StudyWishes()), isEmpty);
  });

  test('a long way ahead only the last eight weeks are planned', () {
    final plan = planner(at: DateTime.utc(2026, 7, 1, 9));
    expect(plan.days, hasLength(56));
    expect(plan.days.last, DateTime.utc(2026, 11, 12));
  });

  test('an exam after midnight in Cape Town keeps its campus date', () {
    final late = StudyExam(
      course: 'AST1000F',
      start: DateTime.utc(2026, 11, 12, 22, 30),
    );
    expect(late.day, DateTime.utc(2026, 11, 13));
  });

  test('accepted sessions are found again as calendar entries', () async {
    SharedPreferences.setMockInitialValues({});
    final portal = StudentPortal();
    final calendar = PersonalCalendar(
      await SharedPreferences.getInstance(),
      portal,
    );
    addTearDown(() {
      calendar.dispose();
      portal.dispose();
    });
    await calendar.saveEntries([
      for (final hour in [15, 9])
        PersonalEntry.between(
          id: '$hour',
          title: 'Study CSC2002S',
          start: DateTime.utc(2026, 11, 9, hour),
          end: DateTime.utc(2026, 11, 9, hour + 1),
          kind: PersonalKind.study,
          link: exam.link,
        ),
      exam.toEntry(calendar),
    ]);
    expect(
      plannedFor(exam, calendar.entries).map((session) => session.entry.id),
      ['9', '15'],
    );
    // The same exam on a new date in the same month keeps its sessions.
    final moved = StudyExam(
      course: 'CSC2002S',
      start: DateTime.utc(2026, 11, 20, 7),
    );
    expect(plannedFor(moved, calendar.entries), hasLength(2));
    final june = StudyExam(
      course: 'CSC2002S',
      start: DateTime.utc(2026, 6, 5, 7),
    );
    expect(plannedFor(june, calendar.entries), isEmpty);

    final typed = StudyExam.typedIn(calendar).single;
    expect(typed.start, exam.start);
    expect(typed.course, 'CSC2002S');
    // One that UCT publishes too is listed once.
    final ahead = examsAhead(
      published: [
        event(
          'CSC2002S',
          '2026-11-13T09:00',
          '2026-11-13T11:15',
          calendar: 'Examinations',
        ),
      ],
      personal: calendar,
      now: campusInstant(now),
    );
    expect(ahead, hasLength(1));
    expect(ahead.single.entryId, isNull);
  });

  group('Classes', () {
    // Wednesday 4 November 2026. The week began on the 2nd.
    final at = DateTime.utc(2026, 11, 4, 8), today = DateTime.utc(2026, 11, 4);
    final to = DateTime.utc(2026, 11, 24);

    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    StudentTimetable timetable(_Portal portal) {
      final classes = StudentTimetable(portal, now: () => at);
      addTearDown(portal.dispose);
      addTearDown(classes.dispose);
      return classes;
    }

    test('are read in whole fortnights', () async {
      final portal = _Portal()..authenticated = true;
      final all = await readClasses(timetable(portal), today, to);
      // Two pieces from the Monday, as instants.
      expect(portal.asked, [
        (DateTime.utc(2026, 11, 1, 22), DateTime.utc(2026, 11, 15, 22)),
        (DateTime.utc(2026, 11, 15, 22), DateTime.utc(2026, 11, 29, 22)),
      ]);
      expect(all.complete, isTrue);
      expect(all.until, to);
      expect(all.savedAt, isNull);
    });

    test('that fail say how far they are known', () async {
      final portal = _Portal()
        ..authenticated = true
        ..failAfter = 1;
      final some = await readClasses(
        timetable(portal),
        today,
        DateTime.utc(2026, 12, 20),
      );
      expect(some.complete, isFalse);
      expect(some.until, DateTime.utc(2026, 11, 16));
      expect(some.events, isNotEmpty);
      // One failure is enough to stop asking.
      expect(portal.asked, hasLength(2));
    });

    test('come from the phone without a connection', () async {
      final before = _Portal()..authenticated = true;
      final kept = timetable(before);
      await readClasses(kept, today, DateTime.utc(2026, 11, 14));
      await kept.open();

      final portal = _Portal()..state = StudentSession.unconfirmed;
      final copy = timetable(portal);
      final known = await readClasses(copy, today, DateTime.utc(2026, 11, 14));
      expect(portal.asked, isEmpty);
      expect(known.events.single.courseCode, 'MAM1000W');
      expect(known.complete, isTrue);
      expect(known.savedAt, at);

      final further = await readClasses(copy, today, to);
      expect(further.complete, isFalse);
      expect(further.until, DateTime.utc(2026, 11, 16));
      expect(further.events, hasLength(1));
    });

    test('are not known when UCT knew no calendar, or one failed', () async {
      final portal = _Portal()
        ..authenticated = true
        ..calendars = const [];
      final none = await readClasses(timetable(portal), today, to);
      expect(none.complete, isFalse);
      expect(none.until, isNull);

      final partial = _Portal()
        ..authenticated = true
        ..calendars = const ['Lectures', 'Tutorials']
        ..errors = const ['Couldn’t load Tutorials.'];
      final some = await readClasses(timetable(partial), today, to);
      expect(some.complete, isFalse);
      expect(some.until, isNull);
      // What did arrive is still kept free.
      expect(some.events, isNotEmpty);
    });
  });
}
