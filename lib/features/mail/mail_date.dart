import '../../data/portal/student_models.dart' show uctTime, hhmm;

String mailDate(DateTime? value, {bool compact = false}) {
  if (value == null) return '';

  final d = uctTime(value), today = uctTime(DateTime.now());
  if (compact &&
      !(d.year == today.year && d.month == today.month && d.day == today.day)) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return d.year == today.year
        ? '${d.day} ${months[d.month - 1]}'
        : '${d.day}/${d.month}/${d.year.toString().substring(2)}';
  }

  return d.year == today.year && d.month == today.month && d.day == today.day
      ? hhmm(value)
      : '${d.day}/${d.month}/${d.year}';
}
