import '../../data/campus_info/academic_dates.dart';
import '../../data/portal/student_models.dart' show StudentEvent, uctTime;
import '../../features/schedule/schedule_agenda.dart' show AgendaKind;
import '../campus_clock.dart' show campusDays;
import 'week_ahead.dart';

/// "a, b and c".
String listWords(List<String> words) => words.length < 2
    ? words.join()
    : '${words.take(words.length - 1).join(', ')} and ${words.last}';

String _weekday(DateTime day) => campusDays[day.weekday - 1];

/// What a week is made of, one short piece for each kind: "14 classes",
/// "a test on Thursday", "2 deadlines so far". What matters most comes first,
/// so that whoever has little room takes the first few. Classes are only
/// counted when UCT has told all of them.
List<String> weekPieces(WeekAhead week) {
  String some(
    Iterable<DateTime> days,
    String one,
    String many, {
    bool more = false,
  }) {
    final list = days.toList();
    final count = list.length;
    return count == 1
        ? '${RegExp('^[aeiou]').hasMatch(one) ? 'an' : 'a'} $one '
              'on ${_weekday(list.first)}'
        : '$count $many${more ? ' so far' : ''}';
  }

  String events(List<StudentEvent> list, String one, String many) {
    final days = {for (final event in list) uctTime(event.start!).weekday};
    return switch (many) {
      // Two of these are worth naming their days.
      'exams' || 'tests' when list.length == 2 && days.length == 2 =>
        '$many on ${listWords([for (final day in days) campusDays[day - 1]])}',
      _ => some([for (final event in list) uctTime(event.start!)], one, many),
    };
  }

  final exams = week.of(AgendaKind.exam), tests = week.of(AgendaKind.test);
  final lessons = week.of(AgendaKind.lesson),
      others = week.of(AgendaKind.event);
  final own = week.of(AgendaKind.own);
  final mine = own.isEmpty
      ? null
      : own.length == 1 && own.first.title.length <= 40
      ? '${own.first.title} on ${_weekday(uctTime(own.first.start!))}'
      : '${own.length == 1 ? 'something' : '${own.length} things'} you planned';
  final deadlines = week.deadlines.toList(), tasks = week.tasks.toList();
  return [
    // The first thing for somebody who has nothing from UCT.
    if (!week.hasStudies) ?mine,
    if (exams.isNotEmpty) events(exams, 'exam', 'exams'),
    if (lessons.isNotEmpty && week.isSure) events(lessons, 'class', 'classes'),
    if (tests.isNotEmpty) events(tests, 'test', 'tests'),
    if (deadlines.isNotEmpty)
      some(
        [for (final item in deadlines) item.day!],
        'deadline',
        'deadlines',
        // Amathuba looks a week ahead of the day it was asked.
        more: week.work != WeekPart.whole,
      ),
    if (tasks.isNotEmpty)
      some([for (final item in tasks) item.day!], 'task', 'tasks'),
    if (others.isNotEmpty) events(others, 'event', 'events'),
    if (week.hasStudies) ?mine,
  ];
}

/// The [words] for the eye: "2 deadlines so far" goes to the next line as a
/// whole.
String keptTogether(String words) => words.replaceAllMapped(
  RegExp(r'\d+ \w+( so far)?'),
  (piece) => piece[0]!.replaceAll(' ', '\u00A0'),
);

/// The week in the sky of its page: a count that stands large, what it counts,
/// and the two things after it that matter most. The page has the rest.
/// Without a count the words stand alone.
typedef WeekHeadline = ({String count, String unit, String words});

/// [unknown] stands there when nobody can say that nothing is on.
WeekHeadline weekHeadline(WeekAhead week, {required String unknown}) {
  if (week.isEmpty) {
    final sure = week.isSure && week.work != WeekPart.missing;
    return (count: '', unit: '', words: sure ? 'Nothing on yet' : unknown);
  }
  final pieces = weekPieces(week);
  if (pieces.isEmpty) return (count: '', unit: '', words: unknown);

  final exams = week.of(AgendaKind.exam);
  final counted = RegExp(r'^(\d+) (.+)$').firstMatch(pieces.first);
  if (counted == null || !week.isSure) {
    final words = listWords(pieces.take(2).toList());
    return (
      count: '',
      unit: '',
      words: '${words[0].toUpperCase()}${words.substring(1)}',
    );
  }
  return (
    count: counted[1]!,
    unit: counted[2]!,
    words: listWords(
      [
        if (exams.length > 2)
          'the first on ${_weekday(uctTime(exams.first.start!))}',
        ...pieces.skip(1),
      ].take(2).toList(),
    ),
  );
}

/// What [date] means for [day], where it stands in the week: "Heritage Day",
/// "Exams start", "4th quarter ends".
String dateWordsOn(AcademicDate date, DateTime day) {
  final ends = !date.isOneDay && date.last == day;
  return switch (date.kind) {
    AcademicKind.holiday || AcademicKind.lecturesEnd => date.name,
    AcademicKind.results => 'Results',
    AcademicKind.supplementary => 'Supplementary exams start',
    _ when ends => '${date.name} ends'.replaceFirst('Exams ends', 'Exams end'),
    AcademicKind.consolidation || AcademicKind.exams => '${date.name} start',
    _ when date.isOneDay => date.name,
    _ => '${date.name} starts',
  };
}

/// "Monday is Heritage Day." Null without a public holiday.
String? holidayWords(WeekAhead week) {
  final free = [
    for (final day in week.days)
      if (day.holiday case final holiday?) (day.day, holiday),
  ];
  if (free.isEmpty) return null;
  if (free.length > 1) {
    return '${listWords([for (final (day, _) in free) _weekday(day)])} are '
        'public holidays.';
  }
  final (day, AcademicDate(:name)) = free.first;
  final known = name != 'Public holiday';
  return '${_weekday(day)} is ${known ? name : 'a public holiday'}.';
}

/// What a notification says.
typedef WeekNotice = ({String title, String body});

/// The notification on the Sunday before [week]. Null when there is nothing to
/// say, and nothing is sent then.
///
/// [usual] when the student has classes in the weeks that are known, and UCT is
/// teaching or examining in this one. Then there is a week to look at, also
/// when nobody knows yet what is in it.
WeekNotice? weekNotice(WeekAhead week, {bool usual = false}) {
  const title = 'Next week';
  const ready = (title: title, body: 'Your week is ready to look at.');
  // In a vacation only UCT's own dates count: Summer Term, an exam, a deadline.
  if (week.vacation && !week.hasStudies) return null;

  if (!week.isSure) {
    // What Ridge has may be old, or not all of it. So it counts nothing.
    return week.hasStudies || usual || !week.isEmpty ? ready : null;
  }
  if (week.isEmpty) return null;

  // Three are the most that anybody takes in at a glance.
  final body = listWords(weekPieces(week).take(3).toList());
  final exams = week.of(AgendaKind.exam);
  return (
    title: title,
    body: [
      '${body[0].toUpperCase()}${body.substring(1)}.',
      if (exams.length > 2)
        'The first exam is on ${_weekday(uctTime(exams.first.start!))}.',
      ?holidayWords(week),
      if (week.work == WeekPart.missing) 'Open Ridge to see what is due.',
    ].join(' '),
  );
}
