import 'package:flutter/foundation.dart';

import '../../data/amathuba/amathuba_activity.dart';
import '../../data/campus_info/academic_dates.dart';
import '../../data/exams/exam_details.dart' show isExamEvent;
import '../../data/freshness.dart' show isOld;
import '../../data/personal/personal_models.dart';
import '../../data/portal/student_models.dart';
import '../../features/personal/task_groups.dart' show TaskItem;
import '../../features/schedule/schedule_agenda.dart';

export '../../features/personal/task_groups.dart' show TaskItem;

/// How much of one part of a week is known.
enum WeekPart {
  /// Nobody to ask: a visitor has no classes at UCT.
  nobody,

  /// It is there, but Ridge doesn't have it.
  missing,

  /// Some of it. What is here is true, and there may be more.
  partly,

  whole,
}

/// One day of a [WeekAhead].
@immutable
class WeekDay {
  const WeekDay._({
    required this.day,
    required this.agenda,
    required this.busy,
    required this.due,
    required this.dates,
  });

  /// A campus date.
  final DateTime day;

  /// Classes, tests, exams, events, and what the student added.
  final DayAgenda agenda;

  /// How long something is on. What overlaps counts once, and what lasts all
  /// day counts as nothing.
  final Duration busy;

  /// Open work and tasks that are due on this day and not late yet.
  final List<TaskItem> due;

  /// What begins, ends or falls on this day in UCT's academic year.
  final List<AcademicDate> dates;

  bool get isWeekend => day.weekday > DateTime.friday;

  AcademicDate? get holiday =>
      dates.where((date) => date.kind == AcademicKind.holiday).firstOrNull;

  Iterable<StudentEvent> get events => agenda.allDay.followedBy(agenda.timed);

  Iterable<StudentEvent> of(AgendaKind kind) =>
      events.where((event) => agendaKind(event) == kind);

  bool get isEmpty => agenda.isEmpty && due.isEmpty && dates.isEmpty;

  /// How much of the day is booked, from none to all of it. Seven hours are a
  /// full one.
  double get fullness => (busy.inMinutes / (7 * 60)).clamp(0, 1);
}

/// Everything that is known about one week, for the page, for Home and for the
/// notification on Sunday. Plain Dart, and it never guesses: what isn't known
/// is told by [classes] and [work].
@immutable
class WeekAhead {
  const WeekAhead._({
    required this.monday,
    required this.days,
    required this.classes,
    required this.work,
    required this.workUntil,
    required this.vacation,
  });

  /// [at] is the instant at which somebody reads this. For a notification that
  /// is when it arrives, so what is known now has to be good enough by then.
  factory WeekAhead({
    required DateTime monday,
    required DateTime at,
    Iterable<StudentEvent> events = const [],
    Iterable<StudentEvent> exams = const [],

    /// When UCT gave [events]. Null when it has not.
    DateTime? eventsAt,

    /// Whether [events] is all that UCT has for a campus date.
    bool Function(DateTime day)? covers,

    /// Whether there is an account that has classes.
    bool hasAccount = true,
    Iterable<AmathubaActivity>? work,

    /// When Amathuba gave [work], and up to when it looked.
    DateTime? workAt,
    DateTime? workUntil,

    /// Whether Amathuba is something to wait for.
    bool hasWork = true,
    Iterable<PersonalOccurrence> own = const [],
    Iterable<PersonalTask> tasks = const [],
    AcademicYear? year,
  }) {
    final dates = [for (var i = 0; i < 7; i++) monday.add(Duration(days: i))];
    // The timetable's own card has the seat, so it replaces the calendar's
    // copy of the same exam.
    final sat = {for (final exam in exams) (exam.courseCode, exam.start)};
    final listed = [
      for (final event in events)
        if (!isExamEvent(event) ||
            !sat.contains((event.courseCode, event.start)))
          event,
      ...exams,
    ];
    final old = workAt != null && isOld(workAt, at, goodFor);
    final due =
        [
            for (final task in tasks)
              if (!task.isDone) TaskItem.task(task),
            if (!old)
              for (final item in work ?? const <AmathubaActivity>[])
                if (!item.completed) TaskItem.work(item),
          ].where((item) => item.due?.isAfter(at) ?? false).toList()
          ..sort((a, b) => a.due!.compareTo(b.due!));

    final end = campusInstant(monday.add(const Duration(days: 7)));
    return WeekAhead._(
      monday: monday,
      days: [
        for (final day in dates)
          _day(
            day,
            [
              for (final event in listed)
                if (occursOn(event, day)) event,
              for (final item in own)
                if (_isOn(item, day)) OwnEvent(item, shownOn: day),
            ],
            [
              for (final item in due)
                if (item.day == day) item,
            ],
            year,
          ),
      ],
      classes: !hasAccount
          ? WeekPart.nobody
          : eventsAt == null
          ? WeekPart.missing
          : isOld(eventsAt, at, goodFor) ||
                !dates.every((day) => covers?.call(day) ?? false)
          ? WeekPart.partly
          : WeekPart.whole,
      work: !hasWork && work == null
          ? WeekPart.nobody
          : work == null || workAt == null || workUntil == null || old
          ? WeekPart.missing
          : workUntil.isBefore(end)
          ? workUntil.isAfter(campusInstant(monday))
                ? WeekPart.partly
                : WeekPart.missing
          : WeekPart.whole,
      workUntil: work == null || old ? null : workUntil,
      vacation:
          year != null &&
          dates.take(5).every((day) {
            final kind = year.seasonOn(day)?.kind;
            return kind == AcademicKind.vacation ||
                year.holidayOn(day) != null && kind != AcademicKind.exams;
          }) &&
          dates
              .take(5)
              .any((day) => year.seasonOn(day)?.kind == AcademicKind.vacation),
    );
  }

  static WeekDay _day(
    DateTime day,
    List<StudentEvent> events,
    List<TaskItem> due,
    AcademicYear? year,
  ) {
    final agenda = DayAgenda(events);
    final midnight = day.add(const Duration(days: 1));
    var busy = Duration.zero;
    for (final stop in agenda.stops) {
      // A night shift goes on after midnight, and that is another day.
      final end = stop.end.isAfter(midnight) ? midnight : stop.end;
      if (end.isAfter(stop.start)) busy += end.difference(stop.start);
    }
    return WeekDay._(
      day: day,
      agenda: agenda,
      busy: busy,
      due: due,
      dates: [
        for (final date in year?.dates ?? const <AcademicDate>[])
          if (date.first == day ||
              date.last == day && _endMatters.contains(date.kind))
            date,
      ],
    );
  }

  static bool _isOn(PersonalOccurrence item, DateTime day) =>
      item.campusStart.isBefore(day.add(const Duration(days: 1))) &&
      item.campusEnd.isAfter(day);

  /// Whose last day is worth knowing too.
  static const _endMatters = {
    AcademicKind.quarter,
    AcademicKind.exams,
    AcademicKind.registration,
  };

  /// How long an answer from UCT or Amathuba counts for a week ahead. From
  /// Friday, when students are last on campus, until Sunday evening. Classes
  /// don't move over a weekend.
  static const goodFor = Duration(days: 3);

  /// A campus date.
  final DateTime monday;

  /// Monday to Sunday.
  final List<WeekDay> days;

  /// What is known of UCT's calendars, and of Amathuba's deadlines.
  final WeekPart classes, work;

  /// The instant up to which Amathuba's deadlines are known. Null when they
  /// aren't.
  final DateTime? workUntil;

  /// Whether every weekday lies in a vacation.
  final bool vacation;

  DateTime get sunday => monday.add(const Duration(days: 6));

  /// What is due, the nearest first.
  Iterable<TaskItem> get due => days.expand((day) => day.due);

  Iterable<TaskItem> get deadlines => due.where((item) => item.work != null);
  Iterable<TaskItem> get tasks => due.where((item) => item.task != null);

  /// Each event once, in order, although a night shift stands in two days.
  List<StudentEvent> of(AgendaKind kind) => [
    ...{
      for (final day in days)
        for (final event in day.of(kind))
          event is OwnEvent ? event.item.id : event: event,
    }.values,
  ];

  /// What a week is about, before what the student added: UCT's classes, tests,
  /// exams and events, and deadlines.
  bool get hasStudies =>
      deadlines.isNotEmpty ||
      days.any((day) => day.events.any((event) => event is! OwnEvent));

  /// Whether there is anything at all to get ready for. Academic dates alone
  /// are not: nobody has to do anything on Heritage Day.
  bool get isEmpty =>
      days.every((day) => day.agenda.isEmpty && day.due.isEmpty);

  /// Whether a weekday can be called free or light: only when UCT has told
  /// everything, or when there is nobody to ask.
  bool get isSure => classes == WeekPart.whole || classes == WeekPart.nobody;

  /// The day that has clearly more in it than any other. Null when there is
  /// none, when it can't be known, or when most days have nothing in them.
  WeekDay? get fullest {
    if (!isSure || days.where((day) => day.busy > Duration.zero).length < 4) {
      return null;
    }
    final sorted = [...days]..sort((a, b) => b.busy.compareTo(a.busy));
    final first = sorted[0].busy;
    return first >= const Duration(hours: 3) &&
            first - sorted[1].busy >= const Duration(minutes: 45)
        ? sorted[0]
        : null;
  }

  /// The weekday that has clearly less in it than the others, with [fullest]
  /// to compare it to. A holiday is not a light day, it is a holiday.
  WeekDay? get lightest {
    final full = fullest;
    if (full == null) return null;
    final open = [
      for (final day in days.take(5))
        if (day.holiday == null && day.day != full.day) day,
    ]..sort((a, b) => a.busy.compareTo(b.busy));
    if (open.length < 2) return null;

    final least = open[0].busy;
    return open[1].busy - least >= const Duration(minutes: 45) &&
            least <= full.busy ~/ 2 &&
            open[0].of(AgendaKind.exam).isEmpty &&
            open[0].of(AgendaKind.test).isEmpty
        ? open[0]
        : null;
  }
}

/// A stretch of a day with nothing on, in campus time.
typedef FreeTime = ({DateTime start, DateTime end});

extension WeekFreeTime on WeekAhead {
  static const _from = Duration(hours: 8), _to = Duration(hours: 18);
  static const _enough = Duration(hours: 2);

  /// The longest stretch on campus with nothing on, in full hours, after [now]
  /// and before [until]. Null when there is none of two hours or more, or when
  /// the timetable isn't known well enough to call an hour free. Both are
  /// campus time.
  FreeTime? freeBetween(DateTime now, DateTime until) {
    if (!isSure) return null;
    FreeTime? best;
    for (final day in days.take(5)) {
      if (day.agenda.allDay.isNotEmpty || day.holiday != null) continue;

      final last = day.day.add(_to);
      final end = until.isBefore(last) ? until : last;
      var from = day.day.add(_from);
      if (now.isAfter(from)) from = now;
      for (final stop in [
        for (final stop in day.agenda.stops) (stop.start, stop.end),
        (end, end),
      ]) {
        final to = stop.$1.isBefore(end) ? stop.$1 : end;
        final start = DateTime.utc(
          from.year,
          from.month,
          from.day,
          from.minute > 0 || from.second > 0 ? from.hour + 1 : from.hour,
        );
        final finish = DateTime.utc(to.year, to.month, to.day, to.hour);
        final length = finish.difference(start);
        if (length >= _enough &&
            (best == null || length > best.end.difference(best.start))) {
          best = (start: start, end: finish);
        }
        if (stop.$2.isAfter(from)) from = stop.$2;
      }
    }
    return best;
  }
}

/// The Monday of the week that a student looks ahead to: from Saturday on it is
/// the next one. [now] is campus time.
DateTime weekAheadOf(DateTime now) {
  final monday = campusDay(now).subtract(Duration(days: now.weekday - 1));
  return now.weekday >= DateTime.saturday
      ? monday.add(const Duration(days: 7))
      : monday;
}
