import '../../core/calendar_reminders.dart';
import '../../core/campus_clock.dart';
import '../../data/portal/student_models.dart';

/// A bell starts here. Long enough to walk across Upper Campus.
const defaultReminderLead = 10;

/// "Today", "Tomorrow", "Friday" or "2 November". Both are SAST wall-clock
/// values, like [CampusClock.value].
String reminderDay(DateTime day, DateTime now) {
  final days = DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  return switch (days) {
    0 => 'Today',
    1 => 'Tomorrow',
    > 1 && < 7 => campusDays[day.weekday - 1],
    _ => '${day.day} ${campusMonths[day.month - 1]}',
  };
}

/// [reminderDay] inside a sentence: "today", "tomorrow", "on Friday".
String reminderDayInText(DateTime day, DateTime now) =>
    switch (reminderDay(day, now)) {
      'Today' => 'today',
      'Tomorrow' => 'tomorrow',
      final other => 'on $other',
    };

/// What a lead time comes down to: "so 09:50 for your 10:00 class tomorrow".
String reminderResult(EventReminder reminder, DateTime now) {
  final start = uctTime(reminder.event.start!);
  final at = uctTime(reminder.at);
  final calendar = reminder.event.calendar.toLowerCase();
  final noun = calendar.contains('class') || calendar.contains('timetable')
      ? 'class'
      : calendar.contains('exam')
      ? 'exam'
      : 'event';
  final sameDay = start.day == at.day && start.month == at.month;
  final time = sameDay
      ? hhmm(reminder.at)
      : '${reminderDay(at, now).replaceFirst('Tom', 'tom').replaceFirst('Tod', 'tod')} at ${hhmm(reminder.at)}';
  final day = reminderDayInText(start, now);
  return 'so $time for your ${hhmm(reminder.event.start!)} $noun${day == 'today' ? '' : ' $day'}';
}
