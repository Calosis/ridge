import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/personal/free_time.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';

import 'support/personal_fixture.dart' show lesson, task;

DateTime day(int year, int month, int day) => DateTime.utc(year, month, day);

/// The instant at a campus wall-clock time.
DateTime at(int year, int month, int day, [int hour = 0, int minute = 0]) =>
    campusInstant(DateTime.utc(year, month, day, hour, minute));

PersonalEntry entry({
  DateTime? on,
  int? from = 600,
  int? to = 660,
  WeeklyRepeat? repeat,
  List<DateTime> skipped = const [],
  int? remind,
}) => PersonalEntry(
  id: 'e',
  title: 'Tutorial',
  day: on ?? day(2026, 10, 29),
  from: from,
  to: to,
  repeat: repeat,
  skipped: skipped,
  remind: remind,
);

List<String> daysOf(PersonalEntry entry, DateTime from, DateTime to) => [
  for (final item in entry.between(from, to)) dayKey(item.day),
];

void main() {
  group('repeats', () {
    test('run across the end of a month', () {
      final weekly = entry(
        repeat: WeeklyRepeat(
          weekdays: const [DateTime.thursday],
          until: day(2026, 11, 12),
        ),
      );
      expect(daysOf(weekly, at(2026, 10, 1), at(2026, 12, 1)), [
        '2026-10-29',
        '2026-11-05',
        '2026-11-12',
      ]);
    });

    test('run across the end of a year and a leap day', () {
      final years = entry(
        on: day(2027, 12, 27),
        repeat: WeeklyRepeat(
          weekdays: const [DateTime.monday, DateTime.saturday],
          until: day(2028, 1, 8),
        ),
      );
      expect(daysOf(years, at(2027, 12, 1), at(2028, 2, 1)), [
        '2027-12-27',
        '2028-01-01',
        '2028-01-03',
        '2028-01-08',
      ]);

      final leap = entry(
        on: day(2028, 2, 22),
        repeat: WeeklyRepeat(
          weekdays: const [DateTime.tuesday],
          until: day(2028, 3, 7),
        ),
      );
      expect(daysOf(leap, at(2028, 2, 1), at(2028, 4, 1)), [
        '2028-02-22',
        '2028-02-29',
        '2028-03-07',
      ]);
    });

    test('begin on the first chosen weekday and leave out skipped days', () {
      final weekly = entry(
        on: day(2026, 10, 21),
        repeat: WeeklyRepeat(
          weekdays: const [DateTime.monday],
          until: day(2026, 11, 9),
        ),
        skipped: [day(2026, 11, 2)],
      );
      expect(weekly.nextOn(day(2026, 10, 1))!.day, day(2026, 10, 26));
      expect(daysOf(weekly, at(2026, 10, 1), at(2026, 12, 1)), [
        '2026-10-26',
        '2026-11-09',
      ]);
      expect(weekly.startsOn(day(2026, 11, 2)), isFalse);
      expect(weekly.nextOn(day(2026, 11, 10)), isNull);
    });
  });

  test('times are South African, wherever the phone is', () {
    final late = entry(on: day(2026, 10, 21), from: 60, to: 120);
    final item = late.nextOn(day(2026, 10, 1))!;
    expect(item.start, DateTime.utc(2026, 10, 20, 23));
    expect(item.campusStart, DateTime.utc(2026, 10, 21, 1));
    expect(item.id, 'e@2026-10-21');

    final planned = PersonalEntry.between(
      id: 'p',
      title: 'Study',
      start: DateTime.utc(2026, 10, 20, 22, 30),
      end: DateTime.utc(2026, 10, 21),
    );
    expect(dayKey(planned.day), '2026-10-21');
    expect((planned.from, planned.to), (30, 120));
  });

  test('a night shift belongs to the day it begins and shows on the next', () {
    final shift = entry(
      on: day(2026, 12, 31),
      from: 22 * 60,
      to: 30 * 60,
      repeat: WeeklyRepeat(
        weekdays: const [DateTime.thursday],
        until: day(2026, 12, 31),
      ),
    );
    final morning = shift.between(at(2027, 1, 1), at(2027, 1, 2)).single;
    expect(morning.day, day(2026, 12, 31));
    expect(morning.end, at(2027, 1, 1, 6));
    expect(shift.between(at(2027, 1, 1, 6), at(2027, 1, 2)), isEmpty);
  });

  test('all day lasts to midnight and reminds from 08:00', () {
    final birthday = entry(from: null, to: null, remind: 1440);
    final item = birthday.nextOn(day(2026, 10, 1))!;
    expect(item.end.difference(item.start), const Duration(days: 1));
    expect(item.remindAt, at(2026, 10, 28, 8));
    expect(birthday.between(at(2026, 10, 30), at(2026, 10, 31)), isEmpty);
  });

  test('a task without a time is late when its day is over', () {
    final item = task('t', 'Read', day: day(2026, 10, 21), remind: 0);
    expect(item.isLate(at(2026, 10, 21, 23, 59)), isFalse);
    expect(item.isLate(at(2026, 10, 22, 0, 1)), isTrue);
    expect(item.remindAt, at(2026, 10, 21, 8));
    expect(item.copyWith(done: at(2026, 10, 21, 9)).remindAt, isNull);
    expect(task('u', 'Some day').isLate(at(2030, 1, 1)), isFalse);
  });

  group('the saved document', () {
    final full = PersonalEntry(
      id: 'full',
      title: 'Shift',
      day: day(2026, 10, 21),
      from: 1320,
      to: 1800,
      kind: PersonalKind.work,
      place: 'Library',
      placeId: '12',
      courseCode: 'CSC2042S',
      hue: PersonalHue.disa,
      note: 'Key',
      remind: 60,
      repeat: WeeklyRepeat(weekdays: const [3, 6], until: day(2026, 11, 28)),
      skipped: [day(2026, 10, 28)],
      series: 'other',
      link: 'study-plan:CSC2042S:2026-11',
    );
    final done = task(
      'done',
      'Read',
      day: day(2026, 10, 21),
      time: 960,
      course: 'CSC2042S',
      remind: 60,
      done: at(2026, 10, 20),
    );

    test('keeps every field', () {
      final source = PersonalDocument(
        entries: {full.id: full},
        tasks: {done.id: done},
      ).encode();
      final read = PersonalDocument.decode(source);
      expect((read.unread, read.newer), (0, false));
      expect(read.document.entries['full']!.toJson(), full.toJson());
      expect(read.document.tasks['done']!.toJson(), done.toJson());
      expect(read.document.encode(), source);
    });

    test('reads one without the fields that came later', () {
      final read = PersonalDocument.decode(
        jsonEncode({
          'version': 1,
          'entries': [
            {
              'id': 'a',
              'title': 'Old',
              'day': '2026-10-21',
              'kind': 'a kind from another version',
              'something': 'else',
            },
          ],
        }),
      );
      expect(read.unread, 0);
      expect(read.document.entries['a']!.kind, PersonalKind.event);
      expect(read.document.entries['a']!.allDay, isTrue);
      expect(read.document.tasks, isEmpty);
    });

    test('loses only the items that are damaged', () {
      final read = PersonalDocument.decode(
        jsonEncode({
          'version': 1,
          'entries': [
            full.toJson(),
            {'id': 'x', 'title': 'No day'},
            {
              'id': 'y',
              'title': 'Backwards',
              'day': '2026-10-21',
              'from': 700,
              'to': 600,
            },
            {'id': 'z', 'title': 'Bad date', 'day': 'soon'},
            'not an entry',
          ],
          'tasks': [
            {'id': 't', 'title': 'No creation'},
            done.toJson(),
          ],
        }),
      );
      expect(read.document.entries.keys, ['full']);
      expect(read.document.tasks.keys, ['done']);
      expect(read.unread, 5);
    });

    test('refuses what is not a calendar', () {
      for (final source in ['', '{', '[]', '{}', '{"version":1,"entries":3}']) {
        expect(
          () => PersonalDocument.decode(source),
          throwsFormatException,
          reason: source,
        );
      }
      expect(PersonalDocument.decode('{"version":2}').newer, isTrue);
    });
  });

  group('time that is taken', () {
    final lecture = lesson(
      'CSC2002S',
      'LEC',
      DateTime.utc(2026, 10, 22, 9),
      DateTime.utc(2026, 10, 22, 9, 45),
    );
    final lab = lesson(
      'CSC2042S',
      'LAB',
      DateTime.utc(2026, 10, 22, 14),
      DateTime.utc(2026, 10, 22, 17),
    );

    test('classes and the student’s own entries stand by when they start', () {
      final group = entry(on: day(2026, 10, 22), from: 600, to: 800);
      final busy = busyTimes(
        events: [lab, lecture],
        personal: [group.nextOn(day(2026, 10, 22))!],
      );
      expect(busy.map((time) => time.kind), [
        BusyKind.lesson,
        BusyKind.personal,
        BusyKind.lesson,
      ]);
    });

    test('a class without a finish says that nobody knows it', () {
      final open = StudentEvent.fromJson({
        'desc1': 'Guest talk',
        'start': at(2026, 10, 22, 10).toIso8601String(),
      }, calendar: 'Events');
      final busy = busyTimes(events: [open, lab]);
      expect(busy.first.endKnown, isFalse);
    });

    test('an exam in both timetable and calendar counts once', () {
      final exam = StudentEvent.fromJson({
        'desc1': 'CSC2002S Exam',
        'courseCode': 'CSC2002S',
        'start': at(2026, 11, 2, 9).toIso8601String(),
        'end': at(2026, 11, 2, 11).toIso8601String(),
      }, calendar: 'Examinations');
      final busy = busyTimes(events: [exam], exams: [exam]);
      expect(busy, hasLength(1));
      expect(busy.single.kind, BusyKind.exam);
    });

    test('clashes name each day, and touching is not overlapping', () {
      final weekly = entry(
        on: day(2026, 10, 15),
        from: 16 * 60,
        to: 18 * 60,
        repeat: WeeklyRepeat(
          weekdays: const [DateTime.thursday],
          until: day(2026, 10, 29),
        ),
      );
      final found = clashesOf(weekly, busyTimes(events: [lecture, lab]));
      expect(found.single.occurrence.day, day(2026, 10, 22));
      expect(found.single.other.source, lab);

      final after = entry(on: day(2026, 10, 22), from: 17 * 60, to: 18 * 60);
      expect(clashesOf(after, busyTimes(events: [lab])), isEmpty);
      final whole = entry(on: day(2026, 10, 22), from: null, to: null);
      expect(clashesOf(whole, busyTimes(events: [lab])), isEmpty);
    });

    test('an entry does not clash with itself while it is changed', () {
      final own = entry(on: day(2026, 10, 22));
      final busy = busyTimes(personal: [own.nextOn(own.day)!]);
      expect(clashesOf(own.copyWith(to: 700), busy), isEmpty);
      expect(clashesOf(own.copyWith(id: 'new'), busy), hasLength(1));
      expect(clashesOf(own.copyWith(id: 'new'), busy, editing: 'e'), isEmpty);
    });
  });
}
