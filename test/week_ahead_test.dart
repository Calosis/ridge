import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/core/week/week_ahead.dart';
import 'package:ridge/core/week/week_words.dart';
import 'package:ridge/data/amathuba/amathuba_activity.dart';
import 'package:ridge/data/campus_info/academic_dates.dart';
import 'package:ridge/data/personal/personal_models.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/schedule/schedule_agenda.dart';

import 'support/week_fixtures.dart';

/// When the notification arrives: Sunday at 18:00 on campus.
final _sunday = campusInstant(DateTime.utc(2026, 10, 18, 18));

AcademicDate _date(
  AcademicKind kind,
  String name,
  DateTime first, [
  DateTime? last,
]) => AcademicDate(kind: kind, name: name, first: first, last: last ?? first);

AcademicYear _year(List<AcademicDate> dates) => AcademicYear(
  days: AcademicDays(dates: dates, months: const {}),
);

WeekAhead _week({
  DateTime? monday,
  DateTime? at,
  List<StudentEvent>? events,
  List<StudentEvent> exams = const [],
  DateTime? eventsAt,
  bool complete = true,
  bool account = true,
  List<AmathubaActivity>? work = const [],
  DateTime? workAt,
  List<PersonalEntry> own = const [],
  List<PersonalTask> tasks = const [],
  AcademicYear? year,
}) {
  final start = monday ?? weekMonday;
  final when = at ?? _sunday;
  final from = campusInstant(start);
  final asked = workAt ?? when;
  return WeekAhead(
    monday: start,
    at: when,
    events: events ?? fullWeek(start),
    exams: exams,
    eventsAt: account ? eventsAt ?? when : null,
    covers: (_) => complete,
    hasAccount: account,
    work: work,
    workAt: work == null ? null : asked,
    workUntil: work == null ? null : asked.add(const Duration(days: 7)),
    hasWork: account,
    own: [
      for (final entry in own)
        ...entry.between(from, from.add(const Duration(days: 7))),
    ],
    tasks: tasks,
    year: year,
  );
}

String? _says(WeekAhead week, {bool usual = false}) {
  final notice = weekNotice(week, usual: usual);
  return notice == null ? null : '${notice.title}: ${notice.body}';
}

void main() {
  test('a full week, as it is said and as it stands', () {
    final week = _week(work: weekWork);

    expect(
      _says(week),
      'Next week: 14 classes, a test on Thursday and 2 deadlines so far.',
    );
    expect(week.classes, WeekPart.whole);
    // Amathuba looks seven days ahead, and the week ends after that.
    expect(week.work, WeekPart.partly);
    expect(week.fullest?.day.weekday, DateTime.tuesday);
    expect(week.lightest?.day.weekday, DateTime.friday);
    expect(week.due.map((item) => item.day!.weekday), [3, 5]);
    expect(week.days[1].busy, const Duration(hours: 5, minutes: 15));
    expect(week.days[5].isEmpty, isTrue);
  });

  test('one of a kind is told with its day', () {
    final week = _week(
      events: [fullWeek(weekMonday).first],
      work: [weekWork.last],
      tasks: [fundingForm],
    );
    expect(
      _says(week),
      'Next week: A class on Monday, a deadline on Friday and a task on '
      'Thursday.',
    );
  });

  test('an empty week says nothing', () {
    expect(_says(_week(events: const [])), isNull);
    // Also when only the calendar has something.
    final year = _year([
      _date(AcademicKind.holiday, 'Heritage Day', weekMonday),
    ]);
    expect(_says(_week(events: const [], year: year)), isNull);
    // And when nobody knows whether something is due.
    expect(_says(_week(events: const [], work: null)), isNull);
  });

  test('a vacation says nothing, unless UCT has something in it', () {
    final year = _year([
      _date(
        AcademicKind.vacation,
        'Vacation',
        weekMonday.subtract(const Duration(days: 9)),
        weekMonday.add(const Duration(days: 20)),
      ),
    ]);
    final own = _week(
      events: const [],
      own: [hockey],
      tasks: [fundingForm],
      year: year,
    );
    expect(own.vacation, isTrue);
    expect(_says(own), isNull);
    expect(_says(own, usual: true), isNull);

    final summer = _week(
      events: [fullWeek(weekMonday).first],
      own: [hockey],
      year: year,
    );
    expect(
      _says(summer),
      'Next week: A class on Monday and Hockey practice on Tuesday.',
    );
  });

  test('deadlines that nobody could read are not called nothing', () {
    final week = _week(work: null);
    expect(week.work, WeekPart.missing);
    expect(
      _says(week),
      'Next week: 14 classes and a test on Thursday. '
      'Open Ridge to see what is due.',
    );
  });

  test('a calendar that is missing means that nothing is counted', () {
    final week = _week(complete: false, work: weekWork);
    expect(week.classes, WeekPart.partly);
    expect(_says(week), 'Next week: Your week is ready to look at.');
    // Neither is a day called light that may have a class in it.
    expect(week.fullest, isNull);
    expect(week.lightest, isNull);
  });

  test('old knowledge is not repeated on Sunday', () {
    // Friday morning is good enough. The Wednesday before is not.
    final friday = campusInstant(DateTime.utc(2026, 10, 16, 9));
    final wednesday = campusInstant(DateTime.utc(2026, 10, 14, 9));
    expect(
      _says(_week(eventsAt: friday, workAt: friday, work: weekWork)),
      'Next week: 14 classes, a test on Thursday and 2 deadlines so far.',
    );
    expect(
      _says(_week(eventsAt: wednesday)),
      'Next week: Your week is ready to look at.',
    );
    expect(
      _says(_week(workAt: wednesday, work: weekWork)),
      'Next week: 14 classes and a test on Thursday. '
      'Open Ridge to see what is due.',
    );
  });

  test('a week that nobody has seen yet is only told when there is one', () {
    WeekAhead unknown() => WeekAhead(monday: weekMonday, at: _sunday);

    expect(unknown().classes, WeekPart.missing);
    expect(_says(unknown()), isNull);
    expect(
      _says(unknown(), usual: true),
      'Next week: Your week is ready to look at.',
    );
  });

  test('an exam week starts with the exams', () {
    final week = _week(
      monday: examMonday,
      at: campusInstant(DateTime.utc(2026, 11, 1, 18)),
      events: [
        // UCT's calendar has one of them as well.
        examOn(examMonday, 'STA2004S', 'Statistical theory', '09:00', '11:15'),
      ],
      exams: examWeek,
    );
    expect(week.of(AgendaKind.exam), hasLength(3));
    expect(_says(week), 'Next week: 3 exams. The first exam is on Monday.');
    expect(
      weekPieces(
        _week(
          monday: examMonday,
          events: const [],
          exams: [...examWeek.take(2)],
        ),
      ),
      ['exams on Monday and Thursday'],
    );
  });

  test('a public holiday on Monday', () {
    // Women's Day was on a Sunday in 2026.
    final monday = DateTime.utc(2026, 8, 10);
    final week = _week(
      monday: monday,
      at: campusInstant(DateTime.utc(2026, 8, 9, 18)),
      events: [
        for (final event in fullWeek(monday))
          if (uctTime(event.start!).weekday > 1) event,
      ],
      year: _year([
        _date(
          AcademicKind.quarter,
          '3rd quarter',
          DateTime.utc(2026, 7, 20),
          DateTime.utc(2026, 8, 28),
        ),
        _date(AcademicKind.holiday, 'Public holiday', monday),
      ]),
    );
    expect(
      _says(week),
      'Next week: 11 classes and a test on Thursday. '
      'Monday is a public holiday.',
    );
    // It is a holiday, and not a light day.
    expect(week.lightest?.day.weekday, isNot(DateTime.monday));
    expect(week.vacation, isFalse);
  });

  test('a visitor has what they added, and nothing is missing', () {
    final week = _week(
      account: false,
      events: const [],
      work: null,
      own: [hockey],
      tasks: [fundingForm],
    );
    expect(week.classes, WeekPart.nobody);
    expect(week.work, WeekPart.nobody);
    expect(week.isSure, isTrue);
    expect(
      _says(week),
      'Next week: Hockey practice on Tuesday and a task on Thursday.',
    );
    expect(_says(_week(account: false, events: const [], work: null)), isNull);
  });

  test('only what is still ahead is due', () {
    final week = _week(
      // Wednesday noon.
      at: campusInstant(DateTime.utc(2026, 10, 21, 12)),
      work: [
        ...weekWork,
        work(
          'Quiz 3',
          'STA2004S 2026 | Statistics',
          DateTime.utc(2026, 10, 20),
        ),
        work(
          'Handed in',
          'STA2004S 2026 | Statistics',
          DateTime.utc(2026, 10, 22),
          completed: true,
        ),
      ],
      tasks: [fundingForm.copyWith(done: DateTime.utc(2026, 10, 20))],
    );
    expect(week.due.map((item) => item.id), [
      'Assignment 4: Threads that share',
      'Problem set 7',
    ]);
  });

  test('days are Cape Town days, whatever the phone thinks', () {
    // 22:30 UTC on Sunday is half past midnight on Monday.
    final late = StudentEvent.fromJson({
      'desc1': 'CSC2002S/LEC',
      'courseCode': 'CSC2002S',
      'start': '2026-10-18T22:30:00Z',
      'end': '2026-10-18T23:15:00Z',
    }, calendar: 'Class timetable');
    final before = StudentEvent.fromJson({
      'desc1': 'CSC2002S/TUT',
      'courseCode': 'CSC2002S',
      'start': '2026-10-18T21:30:00Z',
      'end': '2026-10-18T21:45:00Z',
    }, calendar: 'Class timetable');
    final week = _week(events: [late, before]);
    expect(week.of(AgendaKind.lesson), [late]);
    expect(week.days.first.events, [late]);
  });

  test('a night shift is one thing on two days', () {
    final shift = PersonalEntry(
      id: 'night',
      title: 'Night shift',
      day: weekMonday,
      from: 22 * 60,
      to: 30 * 60,
      kind: PersonalKind.work,
    );
    final week = _week(events: const [], own: [shift]);
    expect(week.of(AgendaKind.own), hasLength(1));
    expect(week.days[0].busy, const Duration(hours: 2));
    expect(week.days[1].events, hasLength(1));
    expect(week.days[1].busy, Duration.zero);
  });

  test('from Saturday on, the week ahead is the next one', () {
    expect(weekAheadOf(DateTime.utc(2026, 10, 16, 23, 59)).day, 12);
    expect(weekAheadOf(DateTime.utc(2026, 10, 17)), weekMonday);
    expect(weekAheadOf(weekSunday), weekMonday);
    expect(weekAheadOf(DateTime.utc(2026, 10, 19, 7)), weekMonday);
  });

  group('In the sky of the page', () {
    String line(WeekAhead week) {
      final (:count, :unit, :words) = weekHeadline(week, unknown: 'Next week');
      return '$count|$unit|$words';
    }

    WeekAhead read({
      bool whole = true,
      List<AmathubaActivity>? work,
      int days = 14,
    }) => WeekAhead(
      monday: weekMonday,
      at: campusInstant(weekSunday),
      events: fullWeek(weekMonday),
      eventsAt: campusInstant(weekSunday),
      covers: (_) => whole,
      work: work,
      workAt: work == null ? null : campusInstant(weekSunday),
      workUntil: work == null
          ? null
          : campusInstant(weekSunday).add(Duration(days: days)),
      tasks: [fundingForm],
    );

    test('stands a count, and the two things that matter most', () {
      expect(
        line(read(work: weekWork)),
        '14|classes|a test on Thursday and 2 deadlines',
      );
      expect(
        line(read(work: weekWork, days: 7)),
        '14|classes|a test on Thursday and 2 deadlines so far',
      );
      expect(
        line(
          WeekAhead(
            monday: examMonday,
            at: campusInstant(examMonday),
            exams: examWeek,
            eventsAt: campusInstant(examMonday),
            covers: (_) => true,
          ),
        ),
        '3|exams|the first on Monday',
      );
    });

    test('classes are not counted while some may be missing', () {
      final week = read(work: weekWork, whole: false);
      expect(line(week), '||A test on Thursday and 2 deadlines');
      expect(week.fullest, isNull);
      expect(week.freeBetween(weekSunday, weekMonday), isNull);
    });

    test('nothing on is only said when it is known', () {
      WeekAhead empty({required bool known}) => WeekAhead(
        monday: weekMonday,
        at: campusInstant(weekSunday),
        eventsAt: known ? campusInstant(weekSunday) : null,
        covers: (_) => known,
        work: const [],
        workAt: campusInstant(weekSunday),
        workUntil: campusInstant(weekSunday).add(const Duration(days: 14)),
      );
      expect(line(empty(known: true)), '||Nothing on yet');
      expect(line(empty(known: false)), '||Next week');
    });
  });

  test('free time lies between now and the deadline, on a weekday', () {
    final week = WeekAhead(
      monday: weekMonday,
      at: campusInstant(weekSunday),
      events: fullWeek(weekMonday),
      eventsAt: campusInstant(weekSunday),
      covers: (_) => true,
    );
    expect(week.freeBetween(weekSunday, DateTime.utc(2026, 10, 21, 23, 59)), (
      start: DateTime.utc(2026, 10, 19, 12),
      end: DateTime.utc(2026, 10, 19, 18),
    ));
    // Not before something that is due on Monday morning.
    expect(
      week.freeBetween(weekSunday, DateTime.utc(2026, 10, 19, 10)),
      isNull,
    );
  });
}
