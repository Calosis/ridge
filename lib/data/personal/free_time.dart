import '../exams/exam_details.dart';
import '../portal/student_models.dart';
import 'personal_models.dart';

/// What takes up a stretch of time.
enum BusyKind { lesson, exam, personal }

/// A stretch of time that is taken, whoever put it there. [start] and [end]
/// are instants.
class BusyTime {
  const BusyTime._({
    required this.title,
    required this.start,
    required this.end,
    required this.kind,
    required this.source,
    this.endKnown = true,
  });

  /// Null for something that takes no time of the day: it lasts all day, or
  /// has no start.
  static BusyTime? event(StudentEvent event) {
    final start = event.start, end = event.end;
    if (start == null || event.allDay) return null;

    final known = end != null && end.isAfter(start);
    return BusyTime._(
      title: event.title.isEmpty ? event.courseCode : event.title,
      start: start,
      end: known ? end : start.add(const Duration(minutes: 45)),
      endKnown: known,
      kind: isExamEvent(event) ? BusyKind.exam : BusyKind.lesson,
      source: event,
    );
  }

  static BusyTime? personal(PersonalOccurrence occurrence) => occurrence.allDay
      ? null
      : BusyTime._(
          title: occurrence.title,
          start: occurrence.start,
          end: occurrence.end,
          kind: BusyKind.personal,
          source: occurrence,
        );

  final String title;
  final DateTime start;
  final DateTime end;

  /// False when UCT gives no finish time. [end] is then 45 minutes after the
  /// start, as on Ridge's other screens, and must not be shown.
  final bool endKnown;
  final BusyKind kind;

  /// The [StudentEvent] or [PersonalOccurrence].
  final Object source;

  bool overlaps(DateTime from, DateTime to) =>
      start.isBefore(to) && end.isAfter(from);
}

/// Classes, exams and entries on one line, by when they start. An exam that is
/// in both the timetable and the calendar counts once.
List<BusyTime> busyTimes({
  Iterable<StudentEvent> events = const [],
  Iterable<StudentEvent> exams = const [],
  Iterable<PersonalOccurrence> personal = const [],
}) {
  final sat = {for (final exam in exams) (exam.courseCode, exam.start)};
  return [
    for (final event in events)
      if (!isExamEvent(event) || !sat.contains((event.courseCode, event.start)))
        ?BusyTime.event(event),
    for (final exam in exams) ?BusyTime.event(exam),
    for (final occurrence in personal) ?BusyTime.personal(occurrence),
  ]..sort((a, b) {
    final start = a.start.compareTo(b.start);
    return start == 0 ? a.end.compareTo(b.end) : start;
  });
}

/// An occurrence that is being planned, and what it would overlap.
typedef Clash = ({PersonalOccurrence occurrence, BusyTime other});

/// Where [entry] overlaps [busy]. It cannot know about days that are not in
/// [busy], so whoever shows the answer has to say which were looked at.
///
/// An entry does not clash with itself, nor with [editing], the entry that it
/// is about to replace.
List<Clash> clashesOf(
  PersonalEntry entry,
  List<BusyTime> busy, {
  String? editing,
}) {
  if (entry.allDay || busy.isEmpty) return const [];

  bool itself(BusyTime other) =>
      other.source is PersonalOccurrence &&
      {
        entry.id,
        editing,
      }.contains((other.source as PersonalOccurrence).entry.id);
  final others = busy.where((other) => !itself(other)).toList();
  if (others.isEmpty) return const [];

  final to = others.map((b) => b.end).reduce((a, b) => a.isAfter(b) ? a : b);
  return [
    for (final occurrence in entry.between(others.first.start, to))
      for (final other in others)
        if (other.overlaps(occurrence.start, occurrence.end))
          (occurrence: occurrence, other: other),
  ];
}
