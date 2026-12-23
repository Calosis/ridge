import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/amathuba/amathuba_activity.dart';
import 'package:ridge/data/personal/personal_models.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/today/today_plan.dart';

StudentEvent _event(
  String start, {
  String? end,
  String title = 'CSC2002S/LEC',
  bool allDay = false,
}) => StudentEvent.fromJson({
  'desc1': title,
  'start': '$start:00+02:00',
  if (end != null) 'end': '$end:00+02:00',
  if (allDay) 'allDay': true,
}, calendar: 'Class timetable');

StudentEvent _exam(String start, {String course = 'CSC2002S'}) =>
    StudentEvent.fromJson({
      'description1': '$course Exam',
      'courseCode': course,
      'start': '$start:00+02:00',
    }, calendar: 'Examinations');

void main() {
  final now = DateTime.utc(2026, 10, 20, 10, 18);

  test('A day splits into what is over, what is on and what follows', () {
    final plan = TodayPlan(
      now: now,
      events: [
        _event('2026-10-20T14:00', end: '2026-10-20T16:00', title: 'Later'),
        _event('2026-10-20T10:00', end: '2026-10-20T10:45'),
        _event('2026-10-20T08:00', end: '2026-10-20T08:45', title: 'Early'),
        _event('2026-10-21T09:00', end: '2026-10-21T09:45', title: 'Next day'),
      ],
    );
    expect(plan.done, 1);
    expect(plan.ahead.map((e) => e.title), ['CSC2002S', 'Later']);
    expect(plan.next!.title, 'Next day');
    expect(plan.nextIsTomorrow, isTrue);
  });

  test('A class is over the minute it ends', () {
    TodayPlan at(int minute) => TodayPlan(
      now: DateTime.utc(2026, 10, 20, 10, minute),
      events: [_event('2026-10-20T10:00', end: '2026-10-20T10:45')],
    );
    expect(at(44).ahead, hasLength(1));
    expect(at(45).ahead, isEmpty);
    expect(at(45).done, 1);
  });

  test('A finish time UCT did not publish is never presented as one', () {
    final item = TodayPlan(
      now: now,
      events: [_event('2026-10-20T10:00')],
    ).ahead.single;
    expect(item.publishedEnd, isNull);
    expect(item.detail, 'Lecture');
  });

  test('The day after a long weekend is not tomorrow', () {
    final plan = TodayPlan(
      now: now,
      events: [_event('2026-10-26T08:00', end: '2026-10-26T08:45')],
    );
    expect(plan.next, isNotNull);
    expect(plan.nextIsTomorrow, isFalse);
  });

  test('An exam is in sight from seven days before it', () {
    TodayPlan days(String date) =>
        TodayPlan(now: now, events: const [], exams: [_exam('${date}T09:00')]);
    expect(days('2026-10-27').closeExam, isNotNull);
    expect(days('2026-10-27').daysTo(days('2026-10-27').closeExam!), 7);
    expect(days('2026-10-28').closeExam, isNull);
    expect(days('2026-10-28').exams, hasLength(1));
  });

  test('An exam in both feeds appears once', () {
    final plan = TodayPlan(
      now: now,
      events: [_exam('2026-10-20T14:00')],
      exams: [_exam('2026-10-20T14:00')],
    );
    expect(plan.closeExam, isNotNull);
    expect(plan.ahead, isEmpty);
  });

  test('What happens next comes before an exam on a later day', () {
    TodayPlan plan(String exam, List<StudentEvent> events) =>
        TodayPlan(now: now, events: events, exams: [_exam(exam)]);
    final today = _event('2026-10-20T11:00', end: '2026-10-20T11:45');
    final thursday = _event('2026-10-22T08:00', end: '2026-10-22T08:45');
    expect(plan('2026-10-23T09:00', [today]).examFirst, isFalse);
    expect(plan('2026-10-23T09:00', [thursday]).examFirst, isFalse);
    // Nothing else comes before it.
    expect(plan('2026-10-23T09:00', []).examFirst, isTrue);
    expect(plan('2026-10-21T09:00', [thursday]).examFirst, isTrue);
    // On the day itself it leads, even with a class in between.
    expect(plan('2026-10-20T14:00', [today]).examFirst, isTrue);
  });

  test('A published course name leads and the code follows', () {
    final items = TodayPlan(
      now: now,
      events: [
        _event('2026-10-20T11:00', end: '2026-10-20T11:45'),
        _event(
          '2026-10-20T12:00',
          end: '2026-10-20T12:45',
          title: 'PHI1024F/TUT',
        ),
      ],
      nameOf: (code) => code == 'CSC2002S' ? 'Computer Science 2B' : null,
    ).ahead;
    expect(items.first.title, 'Computer Science 2B');
    expect(items.first.detail, 'CSC2002S · Lecture · 45 min');
    expect(items.last.title, 'PHI1024F');
    expect(items.last.detail, 'Tutorial · 45 min');
  });

  test('The student’s own entries take their place in the day', () {
    final plan = TodayPlan(
      now: now,
      events: [
        _event('2026-10-20T11:00', end: '2026-10-20T11:45'),
        _event(
          '2026-10-20T14:00',
          end: '2026-10-20T14:45',
          title: 'MAM2000W/TUT',
        ),
      ],
      own: PersonalEntry(
        id: 'e',
        title: 'Lunch with Sam',
        day: DateTime.utc(2026, 10, 20),
        from: 13 * 60,
        to: 13 * 60 + 45,
      ).between(DateTime.utc(2026, 10, 19, 22), DateTime.utc(2026, 10, 27)),
    );
    expect(plan.ahead.map((e) => e.title), [
      'CSC2002S',
      'Lunch with Sam',
      'MAM2000W',
    ]);
    expect(plan.ahead[1], isA<TodayOwn>());
    expect(plan.ahead[1].time, '13:00');
  });

  AmathubaActivity work(String id, String? due, {bool completed = false}) =>
      AmathubaActivity.fromJson({
        'id': id,
        'dueDate': due,
        'completed': completed,
      });

  test('Only open work with a date in the next three days is due soon', () {
    final due = dueSoon(
      now,
      work: [
        work('friday', '2026-10-23T21:59:00Z'),
        work('tonight', '2026-10-20T21:59:00Z'),
        work('an hour ago', '2026-10-20T07:18:00Z'),
        work('done', '2026-10-21T10:00:00Z', completed: true),
        work('undated', null),
        // 00:30 on Saturday in Cape Town, although still Friday in UTC.
        work('saturday', '2026-10-23T22:30:00Z'),
      ],
    );
    expect(due.map((e) => e.id), ['tonight', 'friday']);
  });

  test('Late tasks come first, and a task without a time is due all day', () {
    PersonalTask task(String id, int day, {int? time, DateTime? done}) =>
        PersonalTask(
          id: id,
          title: id,
          created: DateTime.utc(2026, 10),
          dueDay: DateTime.utc(2026, 10, day),
          dueTime: time,
          done: done,
        );
    final due = dueSoon(
      now,
      work: [work('coursework', '2026-10-20T15:00:00Z')],
      tasks: [
        task('today', 20),
        task('this morning', 20, time: 9 * 60),
        task('last week', 13),
        task('ticked off', 20, done: DateTime.utc(2026, 10, 20, 6)),
        task('next week', 27),
      ],
    );
    expect(due.map((e) => e.id), [
      'last week',
      'this morning',
      'coursework',
      'today',
    ]);
    expect(due.map((e) => e.late), [true, true, false, false]);
    expect(due.last.timed, isFalse);
    expect(due.last.at, DateTime.utc(2026, 10, 20));
  });

  test('Clock times and spans read the way people say them', () {
    expect(clockTime(DateTime.utc(2026, 1, 1, 8, 5)), '08:05');
    expect(todaySpan(const Duration(minutes: 45)), '45 min');
    expect(todaySpan(const Duration(minutes: 120)), '2 hr');
    expect(todaySpan(const Duration(minutes: 135)), '2 hr 15 min');
  });
}
