import 'package:flutter/foundation.dart';

import '../personal/personal_models.dart';
import '../portal/student_models.dart';
import 'exam_details.dart';

/// One exam on the day it is written, with campus times.
@immutable
class ExamPaper {
  ExamPaper.uct(this.event) : own = null, info = ExamDetails(event);

  /// One that the student typed in themselves.
  ExamPaper.typed(PersonalOccurrence this.own)
    : event = StudentEvent.fromJson({
        'desc1': own.title,
        'courseCode': own.courseCode,
        'start': own.start.toIso8601String(),
        'end': own.end.toIso8601String(),
        'locCode': own.place,
      }, calendar: 'Exams'),
      info = ExamDetails(
        StudentEvent.fromJson({
          'desc1': own.title,
          'courseCode': own.courseCode,
          'locCode': own.place,
        }, calendar: 'Exams'),
      );

  final StudentEvent event;
  final PersonalOccurrence? own;
  final ExamDetails info;

  bool get isOwn => own != null;

  DateTime get start => uctTime(event.start!);

  /// Null when UCT gives none.
  DateTime? get end => switch (event.end) {
    final end? when end.isAfter(event.start!) => uctTime(end),
    _ => null,
  };

  /// Without a published end nobody knows when it is over, so it stays for as
  /// long as most papers take. Never shown.
  DateTime get _until => end ?? start.add(const Duration(hours: 3));

  bool begunBy(DateTime now) => !start.isAfter(now);
  bool overBy(DateTime now) => !_until.isAfter(now);

  /// "Online" is what UCT writes where a venue would be.
  bool get isOnline =>
      RegExp(r'\bonline\b', caseSensitive: false).hasMatch(info.venue);

  /// Somewhere to go to. False while UCT has not said where.
  bool get hasVenue => info.venue.isNotEmpty && !isOnline;

  /// Whether it is in one of the large halls with rows of desks, as far as its
  /// name says.
  bool get isInHall =>
      _hall.hasMatch(info.venue) && !_otherRoom.hasMatch(info.venue);

  static final _hall = RegExp(
    r'\b(hall|sports? cent(re|er))\b',
    caseSensitive: false,
  );
  static final _otherRoom = RegExp(
    r'\b(lecture|theatre|lab|labs|laboratory|online|room)\b',
    caseSensitive: false,
  );

  /// Whether UCT gives out a seat for it and has not done so yet.
  bool get waitsForSeat => !isOwn && !isOnline && info.seat == null;

  /// Whether the rules for exams in a UCT venue are about this one.
  bool get isAtUct => !isOnline && (!isOwn || event.courseCode.isNotEmpty);
}

/// The day of one exam or more, and which of them matters now.
@immutable
class ExamDay {
  const ExamDay._(this.day, this.now, this.papers);

  /// The day for Home: today until the last exam of it is over, and tomorrow
  /// from [eveFrom] in the evening. Null on every other day. [now] is campus
  /// time.
  static ExamDay? near(
    DateTime now, {
    required Iterable<StudentEvent> exams,
    Iterable<PersonalOccurrence> own = const [],
  }) {
    final today = campusDay(now);
    final day = ExamDay.on(today, now, exams: exams, own: own);
    if (day != null && !day.isOver) return day;
    return now.hour < eveFrom
        ? null
        : ExamDay.on(
            today.add(const Duration(days: 1)),
            now,
            exams: exams,
            own: own,
          );
  }

  /// Everything that is written on [day], a campus date. Null for nothing.
  static ExamDay? on(
    DateTime day,
    DateTime now, {
    required Iterable<StudentEvent> exams,
    Iterable<PersonalOccurrence> own = const [],
  }) {
    final papers = [
      for (final event in exams)
        if (event.start != null && campusDay(uctTime(event.start!)) == day)
          if (isExamEvent(event)) ExamPaper.uct(event),
    ];
    // What UCT says about an exam counts, and is there once.
    final typed = [
      for (final item in own)
        if (item.day == day && isTypedExam(item))
          if (!papers.any((paper) => _isSame(paper, item)))
            ExamPaper.typed(item),
    ];
    if (papers.isEmpty && typed.isEmpty) return null;
    return ExamDay._(
      day,
      now,
      List.unmodifiable(
        [...papers, ...typed]..sort((a, b) => a.start.compareTo(b.start)),
      ),
    );
  }

  /// The hour of the evening before from which it is there.
  static const eveFrom = 17;

  /// A campus date.
  final DateTime day;
  final DateTime now;

  /// In the order they are written. Never empty.
  final List<ExamPaper> papers;

  int get daysAway => day.difference(campusDay(now)).inDays;
  bool get isToday => daysAway == 0;
  bool get isOver => papers.last.overBy(now);

  /// The one that is on, or the next one. The last one when all are over.
  ExamPaper get lead =>
      papers.where((paper) => !paper.overBy(now)).firstOrNull ?? papers.last;

  /// What comes after [lead] on the same day.
  List<ExamPaper> get later =>
      papers.sublist(papers.indexOf(lead) + 1, papers.length);

  bool has(StudentEvent exam) => papers.any(
    (paper) =>
        !paper.isOwn &&
        paper.event.courseCode == exam.courseCode &&
        paper.event.start == exam.start,
  );

  bool hasOwn(PersonalOccurrence item) =>
      papers.any((paper) => paper.own?.id == item.id);
}

final _exam = RegExp(r'\b(?:exam|examination)\b', caseSensitive: false);

/// "Study for the exam" and "Exam results" are about one, and are none.
final _about = RegExp(
  r'\b(?:stud(?:y|ying)|revis(?:e|ion|ing)|prep\w*|practi[cs]e|past|mock|'
  r'results?|marks?|after|before|for|until|till|timetable|regist\w*|book\w*|'
  r'fees?|pay\w*|appl\w*|pack|party|celebrat\w*|query|remark|week|period|'
  r'season|starts?|ends?|over|no)\b',
  caseSensitive: false,
);

/// Whether the student means an exam of their own by it. In doubt it is not,
/// and stays what it is in their calendar.
bool isTypedExam(PersonalOccurrence item) =>
    !item.allDay &&
    item.kind == PersonalKind.event &&
    _exam.hasMatch(item.title) &&
    !_about.hasMatch(item.title);

bool _isSame(ExamPaper paper, PersonalOccurrence item) {
  final code = paper.event.courseCode;
  final sameCourse =
      code.isNotEmpty &&
      (item.courseCode == code ||
          item.title.toUpperCase().replaceAll(' ', '').contains(code));
  return sameCourse ||
      paper.start.difference(item.campusStart).abs() <
          const Duration(minutes: 45);
}
