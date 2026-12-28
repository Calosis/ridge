import '../../data/amathuba/amathuba_activity.dart';
import '../../data/exams/exam_day.dart';
import '../../data/exams/exam_details.dart';
import '../../data/personal/personal_models.dart';
import '../../data/portal/student_models.dart';

/// An exam this many calendar days away, or fewer, is on the page as a card.
const closeExamDays = 7;

/// What a student needs to know about today, worked out from the synced
/// timetable. [now] and every time in here is campus time (SAST).
class TodayPlan {
  TodayPlan({
    required Iterable<StudentEvent> events,
    required this.now,
    Iterable<StudentEvent> exams = const [],
    Iterable<PersonalOccurrence> own = const [],
    String? Function(String courseCode)? nameOf,
  }) {
    // Exams come from their own timetable, so a copy of one in the class feed
    // would only show it twice.
    final instant = now.subtract(const Duration(hours: 2));
    this.exams = upcomingExams(exams, instant);
    final examStarts = {for (final e in this.exams) (e.courseCode, e.start)};
    examDay = ExamDay.near(now, exams: exams, own: own);
    final items = <TodayItem>[
      for (final entry in own)
        // An exam the student typed in is on the card of its day.
        if (!(examDay?.hasOwn(entry) ?? false)) TodayOwn(entry),
    ];
    for (final event in events) {
      if (event.start == null) continue;
      if (isExamEvent(event) &&
          examStarts.contains((event.courseCode, event.start))) {
        continue;
      }
      items.add(TodayClass(event, name: nameOf?.call(event.courseCode)));
    }
    items.sort((a, b) => a.start.compareTo(b.start));
    for (final item in items) {
      if (item.allDay) {
        if (item.day == today) allDay.add(item);
        if (item.day.isAfter(today)) allDayLater ??= item;
      } else if (item.day == today) {
        item.over(now) ? done++ : ahead.add(item);
      } else if (item.day.isAfter(today)) {
        next ??= item;
        if (item.day == next!.day) nextDay.add(item);
      }
    }
  }

  final DateTime now;

  /// On now or still to come today, earliest first.
  final List<TodayItem> ahead = [];

  /// Marked for the whole day, such as a public holiday.
  final List<TodayItem> allDay = [];

  /// The first of those on a later day.
  TodayItem? allDayLater;

  /// How much has already finished today.
  int done = 0;

  /// The first thing on a later day, when the timetable reaches that far.
  TodayItem? next;

  /// [next] and everything else on its day.
  final List<TodayItem> nextDay = [];

  /// Every exam that has not finished yet, earliest first.
  late final List<StudentEvent> exams;

  DateTime get today => DateTime.utc(now.year, now.month, now.day);

  bool get nextIsTomorrow => next?.day == today.add(const Duration(days: 1));

  /// The exams of today, or from the evening before those of tomorrow.
  late final ExamDay? examDay;

  /// The next exam, once it is close enough to keep in sight.
  StudentEvent? get closeExam {
    if (examDay case final day?) return day.lead.isOwn ? null : day.lead.event;
    final exam = exams.firstOrNull;
    return exam == null || daysTo(exam) > closeExamDays ? null : exam;
  }

  /// The close exam comes before everything else: it is its day or the evening
  /// before, or nothing on the timetable comes before it.
  bool get examFirst {
    if (examDay != null) return true;
    final exam = closeExam;
    if (exam == null) return false;
    final before = ahead.firstOrNull ?? next;
    return daysTo(exam) <= 0 ||
        before == null ||
        !before.start.isBefore(uctTime(exam.start!));
  }

  int daysTo(StudentEvent event) =>
      campusDaysBetween(now, uctTime(event.start!));
}

/// "CSC2002S", or the subject when UCT gave no code.
String examName(StudentEvent exam) =>
    exam.courseCode.isEmpty ? ExamDetails(exam).subject : exam.courseCode;

/// Time to change venues is not free time.
bool isFreeTime(Duration gap) => gap.inMinutes > 20;

/// One thing in the day, with its campus times and the words Today uses.
abstract class TodayItem {
  DateTime get start;

  /// Null when UCT did not publish a finish time.
  DateTime? get publishedEnd;

  /// For layout and for deciding when something is over. Never shown when it
  /// was not published.
  DateTime get end => publishedEnd ?? start.add(const Duration(minutes: 45));

  bool get allDay;
  String get title;
  String? get kind;
  String get venue;
  String get courseCode;

  /// The course code, unless [title] already says it.
  String? get code =>
      courseCode.isEmpty || title.contains(courseCode) ? null : courseCode;

  /// "CSC2002S · Lecture · 45 min".
  String? get detail {
    final parts = [
      ?code,
      ?kind,
      if (publishedEnd case final end?) todaySpan(end.difference(start)),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  DateTime get day => DateTime.utc(start.year, start.month, start.day);

  bool over(DateTime now) => !end.isAfter(now);

  String get time => clockTime(start);
}

/// Something the student put in their own calendar.
class TodayOwn extends TodayItem {
  TodayOwn(this.entry);

  final PersonalOccurrence entry;

  @override
  DateTime get start => entry.campusStart;
  @override
  DateTime get publishedEnd => entry.campusEnd;
  @override
  bool get allDay => entry.allDay;
  @override
  String get title => entry.title;
  @override
  String get venue => entry.place;
  @override
  String get courseCode => entry.courseCode;
  @override
  String? get kind => switch (entry.kind) {
    PersonalKind.event => null,
    PersonalKind.tutorial => 'Tutorial',
    PersonalKind.work => 'Work',
    PersonalKind.sport => 'Sport',
    PersonalKind.study => 'Study',
  };
}

/// An entry in the timetable from UCT, which only knows courses by code.
class TodayClass extends TodayItem {
  TodayClass(this.event, {this.name})
    : start = uctTime(event.start!),
      publishedEnd = event.end != null && event.end!.isAfter(event.start!)
          ? uctTime(event.end!)
          : null;

  final StudentEvent event;

  /// What the course is called, when somebody has published that.
  final String? name;

  @override
  final DateTime start;
  @override
  final DateTime? publishedEnd;
  @override
  bool get allDay => event.allDay;
  @override
  String get venue => event.location;
  @override
  String get courseCode => event.courseCode;

  /// UCT publishes most classes as "CSC2002S/LEC".
  static final _suffix = RegExp(r'/([A-Z]+)\s*$', caseSensitive: false);

  @override
  String? get kind =>
      switch ((_suffix.firstMatch(event.title)?.group(1) ?? event.details)
          .trim()
          .toUpperCase()) {
        'LEC' || 'LECTURE' => 'Lecture',
        'WKS' || 'WORKSHOP' => 'Workshop',
        'TUT' || 'TUTORIAL' => 'Tutorial',
        'PRA' || 'PRAC' || 'PRACTICAL' => 'Practical',
        'LAB' => 'Lab',
        'SEM' || 'SEMINAR' => 'Seminar',
        'EXAM' => 'Exam',
        'TEST' => 'Test',
        _ => null,
      };

  @override
  String get title {
    final code = event.courseCode;
    if (code.isNotEmpty && _suffix.hasMatch(event.title)) return name ?? code;
    if (event.title.isNotEmpty) return event.title;
    return code.isEmpty ? 'Calendar event' : code;
  }
}

/// Work with a date: coursework in Amathuba, or a task of the student's own.
class DueItem {
  DueItem.work(AmathubaActivity this.work)
    : task = null,
      id = work.id,
      title = work.title,
      course = work.course,
      at = uctTime(work.due!),
      timed = true,
      late = false;

  DueItem.task(PersonalTask this.task, DateTime now)
    : work = null,
      id = task.id,
      title = task.title,
      course = task.courseCode,
      // The end of a day is midnight after it, which reads as the next day.
      at = task.dueTime == null ? task.dueDay! : uctTime(task.due!),
      timed = task.dueTime != null,
      late = !uctTime(task.due!).isAfter(now);

  final AmathubaActivity? work;
  final PersonalTask? task;
  final String id;
  final String title;

  /// A course name from Amathuba, or the code on a task. May be empty.
  final String course;

  /// Campus time, or midnight at its start when only the day matters.
  final DateTime at;
  final bool timed;

  /// Only ever true for a task. Ridge cannot tell whether coursework that is
  /// past its date was handed in, so that comes as a notice instead.
  final bool late;
}

/// What is still open and due within three calendar days, soonest first, with
/// the student's own late tasks before it.
List<DueItem> dueSoon(
  DateTime now, {
  Iterable<AmathubaActivity> work = const [],
  Iterable<PersonalTask> tasks = const [],
}) =>
    [
        for (final item in work)
          if (item.due case final due?)
            if (!item.completed && uctTime(due).isAfter(now))
              DueItem.work(item),
        for (final task in tasks)
          if (!task.isDone && task.due != null) DueItem.task(task, now),
      ]
      ..removeWhere((item) => campusDaysBetween(now, item.at) > 3)
      ..sort((a, b) {
        if (a.late != b.late) return a.late ? -1 : 1;
        // Work for "today" is due by the end of it.
        DateTime by(DueItem item) =>
            item.timed ? item.at : item.at.add(const Duration(days: 1));
        return by(a).compareTo(by(b));
      });

/// Calendar days from one campus time to another.
int campusDaysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

String todaySpan(Duration span) {
  final hours = span.inMinutes ~/ 60, minutes = span.inMinutes % 60;
  return [
    if (hours > 0) '$hours hr',
    if (minutes > 0 || hours == 0) '$minutes min',
  ].join(' ');
}
