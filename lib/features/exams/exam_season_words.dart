import '../../core/campus_clock.dart' show campusMonths;
import '../../data/campus_info/campus_words.dart';
import '../../data/exams/exam_outlook.dart';
import '../../data/exams/exam_release.dart';

/// How Ridge says when an exam timetable comes out. An estimate always says
/// "usually", and only UCT's own notice makes something certain.

/// "the first week of May".
String weekWords(MonthWeek week) {
  const names = ['first', 'second', 'third', 'fourth', 'last'];
  return 'the ${names[week.week - 1]} week of ${campusMonths[week.month - 1]}';
}

/// "First semester", with its year when that is not the current one.
String seasonName(ExamSeason season, DateTime now) {
  final name = switch (season.cycle) {
    ExamCycle.midYear => 'First semester',
    ExamCycle.yearEnd => 'Second semester',
    ExamCycle.supplementary => 'Supplementary and deferred',
  };
  return season.year == now.year ? name : '$name ${season.year}';
}

/// When the final timetable of [season] comes out: "30 April", "Usually the
/// first week of May". Null when nobody has said.
String? releaseWords(ExamSeason season, DateTime now) =>
    switch ((season.finalOn, season.usually)) {
      (final day?, _) => dateName(day, now),
      (_, final week?) => 'Usually ${weekWords(week)}',
      _ => null,
    };

/// The answer to "is it out yet?" for the next [season]: what it is about, the
/// answer, and what goes with it. [checked] is "Updated 14:14" once UCT has said
/// that it lists nothing for this student.
({String about, String title, String? detail}) releaseState(
  ExamSeason season,
  DateTime now, {
  String? checked,
}) {
  final nothing = checked == null
      ? null
      : 'UCT lists no exams for you. $checked.';
  if (season.hasBegunBy(now)) {
    final last = season.last;
    return (
      about: seasonName(season, now),
      title: last == null
          ? 'Exams are on'
          : 'Exams until ${dateName(last, now)}',
      detail: nothing,
    );
  }
  if (season.isOut) {
    return (about: 'Next exam timetable', title: 'It’s out', detail: nothing);
  }
  if (season.stage == ExamStage.provisional) {
    return (
      about: 'Next exam timetable',
      title: 'A provisional one is out',
      detail: nothing ?? provisionalWarning(season, now),
    );
  }

  final due = season.due;
  final from = due == null ? 0 : daysFrom(now, due.first);
  final to = due == null ? 0 : daysFrom(now, due.last);
  return (
    about: 'Next exam timetable',
    title: switch (season) {
      _ when due == null => 'Not announced yet',
      ExamSeason(:final finalOn?) => switch (from) {
        0 => 'Due today',
        < 0 => 'Was due on ${dateName(finalOn, now)}',
        _ => 'Out on ${dateName(finalOn, now)}',
      },
      _ when from > 0 => 'Usually ${weekWords(season.usually!)}',
      _ when to >= 0 => 'Usually out this week',
      _ => 'Usually out by now',
    },
    detail: from > 0 || due == null ? null : nothing,
  );
}

/// What a provisional timetable means for a student, in UCT's sense.
String provisionalWarning(ExamSeason season, DateTime now) {
  final day = season.finalOn;
  final when = day != null && daysFrom(now, day) >= 0
      ? ' on ${dateName(day, now)}'
      : '';
  return 'Dates can still change. Don’t book travel before the final one$when.';
}
