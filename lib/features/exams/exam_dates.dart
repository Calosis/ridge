import '../../core/campus_clock.dart';
import '../../data/portal/student_models.dart';

String examDate(
  StudentEvent event, {
  bool weekday = true,
  bool shortMonth = false,
}) {
  final d = uctTime(event.start!);
  final month = campusMonths[d.month - 1];
  final day = weekday ? '${campusDays[d.weekday - 1].substring(0, 3)}, ' : '';
  return '$day${d.day} ${shortMonth ? month.substring(0, 3) : month}';
}

String examCheckedAt(DateTime at, DateTime localNow) {
  final minutes = localNow
      .subtract(const Duration(hours: 2))
      .difference(at.toUtc())
      .inMinutes;
  if (minutes < 1) return 'Checked just now';
  if (minutes < 60) return 'Checked $minutes min ago';
  if (minutes < 1440) return 'Checked ${minutes ~/ 60} hr ago';

  return 'Checked ${uctTime(at).day} ${campusMonths[uctTime(at).month - 1]}';
}
