import 'dart:math' as math;

import '../personal/free_time.dart';
import '../personal/personal_models.dart';
import '../portal/student_models.dart';
import '../schedule/schedule_calendar.dart';
import '../schedule/student_timetable.dart';
import 'study_exam.dart';

export 'study_exam.dart';

/// When on a day to study. Minutes after midnight, campus time.
enum DayPart {
  morning(9 * 60, 12 * 60, 'Mornings'),
  afternoon(13 * 60, 17 * 60, 'Afternoons'),
  evening(18 * 60, 21 * 60, 'Evenings');

  const DayPart(this.from, this.to, this.label);

  final int from;
  final int to;
  final String label;
}

/// How a student would like to study.
class StudyWishes {
  const StudyWishes({
    this.sessions = 8,
    this.minutes = 60,
    this.perDay = 2,
    this.parts = const {DayPart.morning, DayPart.afternoon, DayPart.evening},
  });

  final int sessions;
  final int minutes;
  final int perDay;
  final Set<DayPart> parts;

  StudyWishes copyWith({
    int? sessions,
    int? minutes,
    int? perDay,
    Set<DayPart>? parts,
  }) => StudyWishes(
    sessions: sessions ?? this.sessions,
    minutes: minutes ?? this.minutes,
    perDay: perDay ?? this.perDay,
    parts: parts ?? this.parts,
  );
}

/// One study session. [start] and [end] are campus times.
class StudySlot {
  const StudySlot(this.start, this.minutes);

  final DateTime start;
  final int minutes;

  DateTime get end => start.add(Duration(minutes: minutes));
  DateTime get day => campusDay(start);

  @override
  bool operator ==(Object other) =>
      other is StudySlot && other.start == start && other.minutes == minutes;

  @override
  int get hashCode => Object.hash(start, minutes);
}

/// Finds time for one exam around everything else.
class StudyPlanner {
  const StudyPlanner({
    required this.exam,
    required this.busy,
    required this.now,
  });

  final StudyExam exam;

  /// Classes, exams and calendar entries, as far as they are known.
  final List<BusyTime> busy;

  /// Campus time.
  final DateTime now;

  /// Walking there and back.
  static const _between = Duration(minutes: 10);

  /// Nobody studies for one exam at the door of another.
  static const _aroundExam = Duration(hours: 1);
  static const _step = 30;

  /// Today up to the day before the exam, as campus dates. Only the last eight
  /// weeks: anything longer is not a plan any more.
  List<DateTime> get days {
    final today = campusDay(now);
    final left = exam.day.difference(today).inDays;
    return [
      for (var i = math.max(0, left - 56); i < left; i++)
        today.add(Duration(days: i)),
    ];
  }

  /// Every half hour on [day] at which a session of [minutes] would fit.
  /// [taken] are sessions already chosen.
  List<StudySlot> free(
    DateTime day, {
    required int minutes,
    Set<DayPart> parts = const {
      DayPart.morning,
      DayPart.afternoon,
      DayPart.evening,
    },
    Iterable<StudySlot> taken = const [],
  }) {
    final slots = <StudySlot>[];
    for (final part in DayPart.values) {
      if (!parts.contains(part)) continue;
      for (var at = part.from; at + minutes <= part.to; at += _step) {
        final slot = StudySlot(day.add(Duration(minutes: at)), minutes);
        if (_fits(slot, taken)) slots.add(slot);
      }
    }
    return slots;
  }

  bool _fits(StudySlot slot, Iterable<StudySlot> taken) {
    // Leave a moment to get ready for one that starts today.
    if (slot.start.isBefore(now.add(const Duration(minutes: 15)))) return false;
    final from = campusInstant(slot.start), to = campusInstant(slot.end);
    if (!to.isBefore(exam.start.subtract(_aroundExam))) return false;
    for (final other in busy) {
      final room = other.kind == BusyKind.exam ? _aroundExam : _between;
      if (other.overlaps(from.subtract(room), to.add(room))) return false;
    }
    return taken.every(
      (other) =>
          !slot.start.isBefore(other.end.add(const Duration(minutes: 30))) ||
          !other.start.isBefore(slot.end.add(const Duration(minutes: 30))),
    );
  }

  /// Sessions spread evenly up to the exam, at much the same time of day. May
  /// be fewer than wanted when there is no more room.
  List<StudySlot> propose(
    StudyWishes wishes, {
    Iterable<StudySlot> kept = const [],
  }) {
    final days = this.days;
    final chosen = [...kept];
    final proposed = <StudySlot>[];
    if (days.isEmpty) return proposed;

    // Days with another exam are for that exam, unless nothing else is left.
    final examDays = {
      for (final other in busy)
        if (other.kind == BusyKind.exam) campusDay(uctTime(other.start)),
    };
    int? habit;
    for (var i = 0; i < wishes.sessions; i++) {
      final ideal = (i + .5) * days.length / wishes.sessions;
      final order = [for (var d = 0; d < days.length; d++) d]
        ..sort((a, b) {
          final exams = (examDays.contains(days[a]) ? 1 : 0).compareTo(
            examDays.contains(days[b]) ? 1 : 0,
          );
          if (exams != 0) return exams;
          final near = (a + .5 - ideal).abs().compareTo((b + .5 - ideal).abs());
          return near == 0 ? a.compareTo(b) : near;
        });
      for (final index in order) {
        final day = days[index];
        final today = chosen.where((slot) => slot.day == day);
        if (today.length >= wishes.perDay) continue;
        final options = free(
          day,
          minutes: wishes.minutes,
          parts: wishes.parts,
          taken: chosen,
        );
        if (options.isEmpty) continue;

        double cost(StudySlot slot) {
          final at = slot.start.hour * 60 + slot.start.minute;
          return (at % 60 == 0 ? 0 : 45) +
              (habit == null ? at / 60 : (at - habit).abs().toDouble());
        }

        final best = options.reduce((a, b) => cost(b) < cost(a) ? b : a);
        habit ??= best.start.hour * 60 + best.start.minute;
        chosen.add(best);
        proposed.add(best);
        break;
      }
    }
    return proposed..sort((a, b) => a.start.compareTo(b.start));
  }
}

/// The sessions of [exam] that are in the calendar, soonest first.
List<PersonalOccurrence> plannedFor(
  StudyExam exam,
  Iterable<PersonalEntry> entries,
) => [
  for (final entry in entries)
    if (entry.link == exam.link && !entry.allDay)
      PersonalOccurrence(entry, entry.day),
]..sort((a, b) => a.start.compareTo(b.start));

/// Classes between two days, and how far they are known.
typedef KnownClasses = ({
  List<StudentEvent> events,

  /// The first day that is not fully known. Null when none is.
  DateTime? until,
  bool complete,

  /// When the oldest class here was read, if UCT did not answer just now and
  /// the copy on the phone was used.
  DateTime? savedAt,
});

/// The classes from [from] up to [to], both campus dates. Asks UCT in the
/// two-week pieces that the rest of Ridge uses, and falls back on what the
/// phone has kept. A week without either is not known, which is not the same
/// as a week without classes.
Future<KnownClasses> readClasses(
  StudentTimetable timetable,
  DateTime from,
  DateTime to,
) async {
  // Secure storage that never answers must not keep the plan waiting.
  Future<void> openCopy() =>
      timetable.open().timeout(const Duration(seconds: 3), onTimeout: () {});

  final events = <StudentEvent>[];
  DateTime? until, savedAt;
  var complete = true;
  // After one failure the copy has to do, instead of a wait for every piece.
  var answers = timetable.portal.authenticated;
  if (!answers) await openCopy();
  for (
    var at = ScheduleCalendar.weekOf(from);
    at.isBefore(to);
    at = at.add(const Duration(days: 14))
  ) {
    var whole = false;
    if (answers) {
      try {
        final feed = await timetable.fetch(at, weeks: 2);
        events.addAll(feed.events);
        // Without any calendar UCT did not know the student.
        whole = feed.errors.isEmpty && feed.calendars.isNotEmpty;
      } on Exception {
        answers = false;
      }
      // The answer is only in the copy after this.
      if (!whole) await openCopy();
    }
    for (final week in [at, at.add(const Duration(days: 7))]) {
      if (!week.isBefore(to)) break;
      if (!whole) {
        final saved = timetable.week(week);
        // A class that is here twice takes up no more time.
        events.addAll(saved?.events ?? const []);
        if (saved != null && (savedAt?.isAfter(saved.savedAt) ?? true)) {
          savedAt = saved.savedAt;
        }
        // Later weeks still count as taken, but not as fully known.
        if (saved == null || !saved.complete) complete = false;
      }
      if (complete) {
        final next = week.add(const Duration(days: 7));
        until = next.isAfter(to) ? to : next;
      }
    }
  }
  return (events: events, until: until, complete: complete, savedAt: savedAt);
}
