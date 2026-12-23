import '../../core/campus_clock.dart' show campusDays, campusMonths;
import '../../data/portal/student_models.dart' show hhmm, uctTime;

int _daysAgo(DateTime day, DateTime now) => DateTime.utc(
  now.year,
  now.month,
  now.day,
).difference(DateTime.utc(day.year, day.month, day.day)).inDays;

String _month(DateTime day) => campusMonths[day.month - 1].substring(0, 3);

String _weekday(DateTime day) => campusDays[day.weekday - 1];

/// The heading a message is filed under. [now] is campus time.
String mailGroup(DateTime? value, DateTime now) {
  if (value == null) return 'No date';

  final day = uctTime(value);
  final ago = _daysAgo(day, now);
  if (ago <= 0) return 'Today';
  if (ago == 1) return 'Yesterday';
  if (ago < now.weekday) return 'This week';
  final month = campusMonths[day.month - 1];
  if (day.year != now.year) return '$month ${day.year}';
  return day.month == now.month ? 'Earlier in $month' : month;
}

/// As short as the heading above it allows: a time, a weekday or a date.
String mailRowTime(DateTime? value, DateTime now) {
  if (value == null) return '';

  final day = uctTime(value);
  final ago = _daysAgo(day, now);
  if (ago <= 1) return hhmm(value);
  if (ago < now.weekday) return _weekday(day).substring(0, 3);
  return '${day.day} ${_month(day)}';
}

/// When a message arrived, for the top of the reader.
String mailWhen(DateTime? value, DateTime now) {
  if (value == null) return '';

  final day = uctTime(value);
  final ago = _daysAgo(day, now);
  final date = switch (ago) {
    <= 0 => 'Today',
    1 => 'Yesterday',
    _ when day.year == now.year =>
      '${_weekday(day).substring(0, 3)} ${day.day} ${_month(day)}',
    _ => '${day.day} ${_month(day)} ${day.year}',
  };
  return '$date, ${hhmm(value)}';
}

/// The complete date, for the sender details.
String mailFullDate(DateTime? value) {
  if (value == null) return 'Unknown';

  final day = uctTime(value);
  return '${_weekday(day)}, ${day.day} ${campusMonths[day.month - 1]} '
      '${day.year} at ${hhmm(value)}';
}
