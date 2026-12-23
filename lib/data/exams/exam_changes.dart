import 'package:flutter/foundation.dart';

import '../portal/student_models.dart';
import 'exam_details.dart';

/// What UCT moved after a student already had it in Ridge.
enum ExamPart {
  day('Date'),
  time('Time'),
  venue('Venue'),
  seat('Seat');

  const ExamPart(this.label);

  final String label;
}

/// One part of one exam that is no longer what it was.
@immutable
class ExamChange {
  const ExamChange({
    required this.exam,
    required this.part,
    required this.before,
    required this.noticed,
  });

  /// [keyOf] the exam it is about.
  final String exam;
  final ExamPart part;

  /// What the student saw before: a venue, a seat, or an instant written as
  /// UTC. Empty when UCT had not said.
  final String before;

  /// When Ridge saw it.
  final DateTime noticed;

  /// The same exam before and after it was moved: its course and paper.
  static String keyOf(StudentEvent event) =>
      '${event.courseCode} ${ExamDetails(event).paper ?? ''}'.trim();

  Map<String, Object?> toJson() => {
    'exam': exam,
    'part': part.name,
    'before': before,
    'noticed': noticed.toUtc().toIso8601String(),
  };

  static ExamChange? fromJson(Object? json) {
    if (json case {
      'exam': final String exam,
      'part': final String part,
      'before': final String before,
      'noticed': final String noticed,
    }) {
      final kind = ExamPart.values.asNameMap()[part];
      final at = DateTime.tryParse(noticed);
      if (kind != null && at != null) {
        return ExamChange(exam: exam, part: kind, before: before, noticed: at);
      }
    }
    return null;
  }
}

/// What is different in [after], an answer of UCT's, from the exams that were
/// saved [before]. A first timetable is no change, and neither is an exam that
/// is over by [now].
List<ExamChange> examChanges(
  List<StudentEvent> before,
  List<StudentEvent> after,
  DateTime now,
) {
  final known = <String, StudentEvent?>{};
  for (final event in before) {
    final key = ExamChange.keyOf(event);
    // Twice the same paper: nobody can tell which of them moved.
    known[key] = known.containsKey(key) ? null : event;
  }
  final changes = <ExamChange>[];
  for (final event in upcomingExams(after, now)) {
    final key = ExamChange.keyOf(event);
    final old = known[key];
    if (old == null || old.start == null) continue;
    if (after.where((other) => ExamChange.keyOf(other) == key).length > 1) {
      continue;
    }

    void note(ExamPart part, String was) => changes.add(
      ExamChange(exam: key, part: part, before: was, noticed: now),
    );
    final then = uctTime(old.start!), next = uctTime(event.start!);
    final sameDay =
        then.year == next.year &&
        then.month == next.month &&
        then.day == next.day;
    final was = old.start!.toUtc().toIso8601String();
    if (!sameDay) {
      note(ExamPart.day, was);
    } else if (old.start != event.start) {
      note(ExamPart.time, was);
    }
    final a = ExamDetails(old), b = ExamDetails(event);
    // Something UCT added is news too, and what it left out is not.
    if (b.venue.isNotEmpty && a.venue != b.venue) note(ExamPart.venue, a.venue);
    if (b.seat != null && a.seat != b.seat) note(ExamPart.seat, a.seat ?? '');
  }
  return changes;
}

/// [old] changes that still matter, with what is [fresh]. The value a student
/// saw first stays, however often UCT changes its mind.
List<ExamChange> mergeExamChanges(
  List<ExamChange> old,
  List<ExamChange> fresh,
  List<StudentEvent> exams,
  DateTime now,
) {
  final ahead = {
    for (final e in upcomingExams(exams, now)) ExamChange.keyOf(e),
  };
  final kept = <(String, ExamPart), ExamChange>{
    for (final change in fresh) (change.exam, change.part): change,
  };
  for (final change in old) {
    if (!ahead.contains(change.exam)) continue;
    final newer = kept[(change.exam, change.part)];
    if (newer == null) {
      if (now.difference(change.noticed) < _shownFor) {
        kept[(change.exam, change.part)] = change;
      }
    } else {
      kept[(change.exam, change.part)] = ExamChange(
        exam: change.exam,
        part: change.part,
        before: change.before,
        noticed: newer.noticed,
      );
    }
  }
  return kept.values.toList();
}

const _shownFor = Duration(days: 7);

/// "Venue and seat", for [changes] of one exam or of several.
String changedParts(List<ExamChange> changes) {
  final parts = {for (final change in changes) change.part.label}.toList();
  final words = [parts.first, for (final p in parts.skip(1)) p.toLowerCase()];
  return words.length == 1
      ? words.single
      : '${words.take(words.length - 1).join(', ')} and ${words.last}';
}
