import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/freshness.dart';
import '../../data/portal/student_models.dart';
import '../../ui/ridge_components.dart' show ridgeCountdown;

/// "Mon 13 Dec", or "Monday 13 December" in full.
String examDate(StudentEvent event, {bool full = false}) {
  final d = uctTime(event.start!);
  final day = campusDays[d.weekday - 1], month = campusMonths[d.month - 1];
  return full
      ? '$day ${d.day} $month'
      : '${day.substring(0, 3)} ${d.day} ${month.substring(0, 3)}';
}

/// Where an exam stands, in the words every screen uses for it: "Exam in
/// 3 days · Mon 13 Dec", "Exam now · 27 min left", "Completed · Wed 8 Dec".
///
/// Leave out the date with [dated] where the screen already shows the day, and
/// the word "Exam" with [named] where every item is one.
String examStatus(
  StudentEvent event,
  DateTime now, {
  bool dated = true,
  bool named = true,
}) {
  final instant = now.subtract(const Duration(hours: 2));
  final date = dated ? ' · ${examDate(event)}' : '';
  if (!(event.end ?? event.start)!.isAfter(instant)) {
    return '${isExamComplete(event, instant) ? 'Done' : 'Past exam'}$date';
  }

  String lower(String text) => text[0].toLowerCase() + text.substring(1);
  final end = event.end;
  final clock = ridgeCountdown(
    uctTime(event.start!),
    end == null ? null : uctTime(end),
    now,
  );
  final countdown = examCountdown(event, now);
  final when = countdown == 'In progress' ? 'Now' : countdown;
  final status = named ? 'Exam ${lower(when)}' : when;
  return switch (countdown) {
    'In progress' ||
    'Today' => clock == null ? status : '$status · ${lower(clock)}',
    _ => '$status$date',
  };
}

/// "09:00", or "Monday 11 January, 09:00" [withDay]. [at] is an instant.
String examMoment(DateTime at, {required bool withDay}) {
  final d = uctTime(at);
  return withDay
      ? '${campusDays[d.weekday - 1]} ${d.day} ${campusMonths[d.month - 1]}, '
            '${clockTime(d)}'
      : clockTime(d);
}

/// "Updated 14:14". [localNow] is campus time.
String examCheckedAt(DateTime at, DateTime localNow) =>
    updatedWords(uctTime(at), localNow);
