import '../../core/course_names.dart';
import '../../data/exams/exam_details.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/class_kind.dart';
import 'own_event.dart';

export 'own_event.dart';

/// What a calendar entry is to a student. Every event has exactly one kind.
enum AgendaKind { lesson, test, exam, event, own }

/// The views of a day. Matching follows how UCT labels its calendars, so an
/// event may belong to more than one of them.
enum ScheduleFilter {
  all('Everything'),
  classes('Classes'),
  exams('Exams'),
  tests('Tests'),
  events('Events'),
  own('Your own entries');

  const ScheduleFilter(this.label);

  final String label;

  bool matches(StudentEvent event) => switch (this) {
    all => true,
    own => event is OwnEvent,
    _ when event is OwnEvent => false,
    classes =>
      (event.calendar.toLowerCase().contains('class') ||
              event.courseCode.isNotEmpty) &&
          !_assessed.hasMatch('${event.title} ${event.calendar}'),
    exams => isExam(event),
    tests => !isExam(event) && _isTest(event),
    events => event.courseCode.isEmpty,
  };
}

final _assessed = RegExp('test|exam|sitting', caseSensitive: false);
final _test = RegExp('test|sitting', caseSensitive: false);

bool _isTest(StudentEvent event) =>
    _test.hasMatch('${event.title} ${event.calendar}');

/// Whether UCT has listed an exam. An entry of the student's own never is one,
/// even when it is called "Exam revision".
bool isExam(StudentEvent event) => event is! OwnEvent && isExamEvent(event);

AgendaKind agendaKind(StudentEvent event) => event is OwnEvent
    ? AgendaKind.own
    : isExam(event)
    ? AgendaKind.exam
    : _isTest(event)
    ? AgendaKind.test
    : ScheduleFilter.classes.matches(event)
    ? AgendaKind.lesson
    : AgendaKind.event;

/// Tells events apart, also after the week has loaded again.
String eventId(StudentEvent event) =>
    event is OwnEvent ? event.item.id : '${event.title}-${event.start}';

DateTime dateOnly(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

/// "Lecture" from "CSC2002S/LEC". Null when UCT does not say.
String? eventKind(StudentEvent event) =>
    event is OwnEvent ? null : classKind(event);

/// What to call an event. When UCT's title is only a code and a kind, that is
/// the name of the course if one has been published, or else its code. An exam
/// goes by its subject, as it does everywhere else.
String eventTitle(StudentEvent event) =>
    isExam(event) && ExamDetails(event).subject.isNotEmpty
    ? ExamDetails(event).subject
    : eventKind(event) != null && event.courseCode.isNotEmpty
    ? CourseNames.instance.nameOf(event.courseCode) ?? event.courseCode
    : event.title.isEmpty
    ? 'Calendar event'
    : event.title;

/// What the title leaves out: "CSC2002S · Lecture".
String? eventReference(StudentEvent event) {
  final title = eventTitle(event);
  final kind = isExam(event) ? 'Exam' : eventKind(event);
  final parts = [
    if (event.courseCode.isNotEmpty && !title.contains(event.courseCode))
      event.courseCode,
    if (kind != null && kind != title) kind,
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// UCT hides an exam's venue in its description.
String eventVenue(StudentEvent event) =>
    isExam(event) ? ExamDetails(event).venue : event.location;

/// What the course hue is keyed on. Events without a course share their
/// calendar's hue.
String eventPigment(StudentEvent event) =>
    event.courseCode.isEmpty ? event.calendar : event.courseCode;

/// "45 min", "2 hr", "1 hr 15 min".
String spanLabel(Duration span) {
  final hours = span.inMinutes ~/ 60, minutes = span.inMinutes % 60;
  return [
    if (hours > 0) '$hours hr',
    if (minutes > 0) '$minutes min',
  ].join(' ');
}

String? eventLength(StudentEvent event) {
  final start = event.start, end = event.end;
  if (start == null || end == null || !end.isAfter(start)) return null;

  final label = spanLabel(end.difference(start));
  return label.isEmpty ? null : label;
}

/// "09:00 to 09:45", or only the start when UCT gives no finish time.
String eventTimes(StudentEvent event) => eventLength(event) == null
    ? hhmm(event.start!)
    : '${hhmm(event.start!)} to ${hhmm(event.end!)}';

/// Why an event stands above the day instead of in it.
String wholeDayLabel(StudentEvent event) =>
    event is OwnEvent && event.carriedOver
    ? 'Until ${hhmm(event.end)}'
    : 'All day';

/// Whether [event] belongs on the campus date [day]. An all-day event covers
/// every date it runs over.
bool occursOn(StudentEvent event, DateTime day) {
  final start = event.start;
  if (start == null) return false;
  if (dateOnly(uctTime(start)) == day) return true;

  final end = event.end;
  return event.allDay &&
      end != null &&
      uctTime(start).isBefore(day) &&
      uctTime(end).isAfter(day);
}

/// One stop in the day: an event, or several that overlap.
class AgendaStop {
  AgendaStop(StudentEvent first) : events = [first];

  final List<StudentEvent> events;

  /// Campus time, like [end].
  DateTime get start => uctTime(events.first.start!);

  DateTime get end => events
      .map((event) => uctTime(_finish(event)))
      .reduce((a, b) => a.isAfter(b) ? a : b);

  static DateTime _finish(StudentEvent event) =>
      eventLength(event) == null ? event.start! : event.end!;
}

/// A day's events in the order a student lives them.
class DayAgenda {
  factory DayAgenda(Iterable<StudentEvent> events) {
    final sorted = events.where((event) => event.start != null).toList()
      ..sort((a, b) {
        final byStart = a.start!.compareTo(b.start!);
        return byStart != 0
            ? byStart
            : AgendaStop._finish(a).compareTo(AgendaStop._finish(b));
      });
    final stops = <AgendaStop>[];
    for (final event in sorted.where((event) => !event.allDay)) {
      if (stops.isNotEmpty && uctTime(event.start!).isBefore(stops.last.end)) {
        stops.last.events.add(event);
      } else {
        stops.add(AgendaStop(event));
      }
    }
    return DayAgenda._(sorted.where((event) => event.allDay).toList(), stops);
  }

  const DayAgenda._(this.allDay, this.stops);

  final List<StudentEvent> allDay;
  final List<AgendaStop> stops;

  bool get isEmpty => allDay.isEmpty && stops.isEmpty;

  Iterable<StudentEvent> get timed => stops.expand((stop) => stop.events);

  /// Changing venues between two classes is not free time.
  static const shortestFree = Duration(minutes: 30);

  /// "3 classes and 1 exam". Null when there is nothing.
  String? get counts {
    int count(AgendaKind kind) =>
        allDay.followedBy(timed).where((e) => agendaKind(e) == kind).length;
    final parts = [
      for (final (kind, one, many) in const [
        (AgendaKind.lesson, 'class', 'classes'),
        (AgendaKind.test, 'test', 'tests'),
        (AgendaKind.exam, 'exam', 'exams'),
        (AgendaKind.event, 'event', 'events'),
        (AgendaKind.own, 'of your own', 'of your own'),
      ])
        if (count(kind) case final n when n > 0) '$n ${n == 1 ? one : many}',
    ];
    if (parts.length < 2) return parts.firstOrNull;

    return '${parts.take(parts.length - 1).join(', ')} and ${parts.last}';
  }

  /// "3 classes and 1 exam, 09:00 to 16:00".
  String get summary {
    final what = counts;
    if (what == null) return 'Nothing scheduled';
    if (stops.isEmpty) return what;

    final from = clockTime(stops.first.start);
    final until = clockTime(
      stops.map((stop) => stop.end).reduce((a, b) => a.isAfter(b) ? a : b),
    );
    return from == until ? '$what, $from' : '$what, $from to $until';
  }
}
