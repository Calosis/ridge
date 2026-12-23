import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/personal/free_time.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/features/personal/entry_draft.dart';
import 'package:ridge/features/personal/personal_words.dart';
import 'package:ridge/features/personal/task_draft.dart';
import 'package:ridge/features/personal/task_groups.dart';

import 'support/personal_fixture.dart';

DateTime day(int month, int day) => DateTime.utc(2026, month, day);

void main() {
  group('a new entry', () {
    test('starts from where the student is', () {
      final tapped = EntryDraft(
        now: personalNow,
        start: DateTime.utc(2026, 10, 22, 13),
        end: DateTime.utc(2026, 10, 22, 14),
      );
      expect((tapped.day, tapped.from, tapped.to), (day(10, 22), 780, 840));

      final gap = EntryDraft(
        now: personalNow,
        start: DateTime.utc(2026, 10, 22, 12),
        end: DateTime.utc(2026, 10, 22, 17),
      );
      expect(gap.length, const Duration(hours: 2));

      final today = EntryDraft(now: personalNow);
      expect((today.day, today.from), (day(10, 21), 11 * 60));
      final later = EntryDraft(now: personalNow, day: day(10, 24));
      expect((later.day, later.from), (day(10, 24), 9 * 60));

      // Late in the evening the next hour is tomorrow's.
      final midnight = EntryDraft(now: DateTime.utc(2026, 12, 31, 23, 20));
      expect((midnight.day, midnight.from), (DateTime.utc(2027), 0));
    });

    test('keeps its length when it moves, and can end the next day', () {
      final draft = EntryDraft(
        now: personalNow,
        start: DateTime.utc(2026, 10, 22, 13),
      );
      draft.from = 15 * 60;
      expect(draft.to, 16 * 60);
      draft.to = 6 * 60;
      expect(draft.endsNextDay, isTrue);
      expect(draft.length, const Duration(hours: 15));
      draft.to = 17 * 60;
      expect(draft.endsNextDay, isFalse);
    });

    test('a repeat moves with its day and never runs empty', () {
      final draft = EntryDraft(now: personalNow, day: day(10, 22))
        ..setRepeating(true);
      expect(draft.repeat!.weekdays, {DateTime.thursday});
      expect(draft.days, hasLength(12));
      draft.toggleWeekday(DateTime.thursday);
      expect(draft.repeat!.weekdays, {DateTime.thursday});
      draft.day = day(10, 23);
      expect(draft.repeat!.weekdays, {DateTime.friday});
      draft.until = day(10, 20);
      expect(draft.days, [day(10, 23)]);
      draft
        ..until = day(10, 31)
        ..toggleWeekday(DateTime.monday)
        ..toggleWeekday(DateTime.friday);
      final built = draft.build('id', fallbackTitle: 'Event');
      expect(built.day, day(10, 26));
      expect(built.title, 'Event');
    });

    test('a changed setting offers fitting reminders', () {
      final draft = EntryDraft(now: personalNow)..remind = 30;
      draft.allDay = true;
      expect(leadChoices(wholeDay: true), contains(draft.remind));
      draft.allDay = false;
      expect(leadChoices(wholeDay: false), contains(draft.remind));

      final task = TaskDraft(dueDay: day(10, 22))
        ..dueTime = 600
        ..remind = 60;
      task.dueTime = null;
      expect(leadChoices(wholeDay: true), contains(task.remind));
      task.dueDay = null;
      expect(task.remind, isNull);
    });
  });

  test('moving one day of a repeat is not a change of the repeat', () {
    EntryDraft shift() =>
        EntryDraft.of(PersonalOccurrence(workShift, day(10, 28)));
    expect((shift()..day = day(10, 29)).changesRepeat, isFalse);
    expect((shift()..from = 600).changesRepeat, isFalse);
    expect((shift()..toggleWeekday(DateTime.monday)).changesRepeat, isTrue);
    expect((shift()..until = day(11, 4)).changesRepeat, isTrue);
    expect((shift()..setRepeating(false)).changesRepeat, isTrue);
  });

  test('sentences', () {
    expect(weekdayWords({2, 4}), 'Every Tuesday and Thursday');
    expect(weekdayWords({1, 2, 3, 4, 5}), 'Every weekday');
    expect(weekdayWords({1, 2, 3, 4, 5, 6, 7}), 'Every day');
    expect(dateWords(DateTime.utc(2027, 1, 7), personalNow), '7 January 2027');
    expect(dayInSentence(day(10, 20), personalNow), 'yesterday');
    expect(dayInSentence(day(10, 23), personalNow), 'on Friday');
    expect(dayInSentence(day(10, 28), personalNow), 'on 28 October');
    expect(leadWords(1440, wholeDay: true), 'The day before, at 08:00');
    expect(leadWords(90, wholeDay: false), '1 hr 30 min before');
  });

  test('a clash is told as it is, for one day or for many', () {
    BusyTime lab(int date) => BusyTime.event(
      lesson(
        'CSC2042S',
        'LAB',
        DateTime.utc(2026, 10, date, 14),
        DateTime.utc(2026, 10, date, 17),
      ),
    )!;
    final weekly = PersonalEntry(
      id: 'w',
      title: 'Shift',
      day: day(10, 22),
      from: 960,
      to: 1080,
      repeat: WeeklyRepeat(
        weekdays: const [DateTime.thursday],
        until: day(11, 5),
      ),
    );
    String? words(List<BusyTime> busy, {int happens = 3}) =>
        clashWords(clashesOf(weekly, busy), personalNow, happens: happens);
    expect(words([]), isNull);
    expect(
      words([lab(22)], happens: 1),
      'Overlaps CSC2042S lab, 14:00 to 17:00.',
    );
    expect(
      words([lab(22)]),
      'Tomorrow it overlaps CSC2042S lab, 14:00 to 17:00.',
    );
    expect(
      words([lab(22), lab(29)]),
      'Overlaps on 2 of 3 days. The first is tomorrow: CSC2042S lab, 14:00 to 17:00.',
    );
  });

  test('the task page sorts by day and never calls coursework late', () {
    final diary = TaskDiary(
      personalNow,
      tasks: [
        task('later', 'Later', day: day(11, 13)),
        task('late', 'Late', day: day(10, 21), time: 600),
        task('today', 'Today', day: day(10, 21)),
        task('none', 'None'),
        task('done', 'Done', done: DateTime.utc(2026, 10, 20)),
      ],
      work: [
        coursework('old', 'Old', 'CSC', DateTime.utc(2026, 10, 20, 12)),
        coursework('quiz', 'Quiz', 'CSC', DateTime.utc(2026, 10, 21, 20)),
        coursework(
          'in',
          'In',
          'CSC',
          DateTime.utc(2026, 10, 22),
          completed: true,
        ),
      ],
    );
    expect(diary.late.map((item) => item.id), ['late']);
    expect(diary.days.keys, [day(10, 21), day(11, 13)]);
    expect(diary.days[day(10, 21)]!.map((item) => item.id), ['quiz', 'today']);
    expect(diary.undated.map((item) => item.id), ['none']);
  });
}
