import '../exams/exam_details.dart';
import '../personal/personal_calendar.dart';
import '../portal/student_models.dart';

/// Something to study for: an exam from UCT's timetable, or one that the
/// student typed in.
class StudyExam {
  const StudyExam({
    required this.start,
    this.course = '',
    this.title = '',
    this.paper = '',
    this.end,
    this.entryId,
  });

  /// [event] needs a start.
  factory StudyExam.of(StudentEvent event) {
    final info = ExamDetails(event);
    return StudyExam(
      course: event.courseCode,
      title: info.subject,
      paper: info.paper ?? '',
      start: event.start!.toUtc(),
      end: event.end?.toUtc(),
    );
  }

  final String course;
  final String title;
  final String paper;

  /// Instants in UTC.
  final DateTime start;
  final DateTime? end;

  /// The calendar entry it was typed into, if it was.
  final String? entryId;

  String get name => title.isEmpty ? course : title;
  String get seed => course.isEmpty ? title : course;

  /// The campus date it is on.
  DateTime get day => campusDay(uctTime(start));

  /// Finds the study sessions for this exam among the calendar entries. The
  /// month is enough to tell June from November, and survives a new date in
  /// the same exam period.
  String get link => _linkOf('study-plan', this);

  static String _linkOf(String kind, StudyExam exam) {
    final day = exam.day;
    return [
      kind,
      exam.seed.trim().toUpperCase(),
      if (exam.paper.isNotEmpty) exam.paper.toUpperCase(),
      '${day.year}-${'${day.month}'.padLeft(2, '0')}',
    ].join(':');
  }

  static const _typed = 'study-exam:';

  /// Exams that were typed in here. They are ordinary calendar entries, so
  /// they also show in the schedule.
  static List<StudyExam> typedIn(PersonalCalendar calendar) => [
    for (final entry in calendar.entries)
      if ((entry.link ?? '').startsWith(_typed) && !entry.allDay)
        StudyExam(
          course: entry.courseCode,
          title: entry.title,
          start: PersonalOccurrence(entry, entry.day).start,
          end: PersonalOccurrence(entry, entry.day).end,
          entryId: entry.id,
        ),
  ];

  /// This exam as a calendar entry.
  PersonalEntry toEntry(PersonalCalendar calendar) => PersonalEntry.between(
    id: entryId ?? calendar.newId(),
    title: title.isEmpty ? '$course exam' : title,
    start: start,
    end: end ?? start.add(const Duration(hours: 2)),
    courseCode: course,
    link: '$_typed${seed.trim().toUpperCase()}',
  );

  /// Whether it has begun by the instant [now].
  bool begun(DateTime now) => !start.isAfter(now);
}

/// The next exams, from UCT's timetable and the ones typed in, soonest first.
List<StudyExam> examsAhead({
  required Iterable<StudentEvent> published,
  required PersonalCalendar personal,
  required DateTime now,
}) {
  final official = [
    for (final event in upcomingExams(published, now)) StudyExam.of(event),
  ];
  return [
      ...official,
      for (final exam in StudyExam.typedIn(personal))
        if (!official.any(
          (known) => known.course == exam.course && known.day == exam.day,
        ))
          exam,
    ].where((exam) => !exam.begun(now)).toList()
    ..sort((a, b) => a.start.compareTo(b.start));
}
