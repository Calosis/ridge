import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/personal/free_time.dart';
import '../../data/personal/personal_models.dart';
import '../../data/portal/student_models.dart';
import '../schedule/schedule_agenda.dart' show eventKind, eventTitle, spanLabel;

/// "14:00" for minutes after midnight, also past the next one.
String clockOf(int minutes) =>
    '${(minutes ~/ 60 % 24).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

/// "Thursday 22 October", with the year when it is not this one.
String dayWords(DateTime day, DateTime now) =>
    '${campusDays[day.weekday - 1]} ${dateWords(day, now)}';

/// "22 October", with the year when it is not this one.
String dateWords(DateTime day, DateTime now) =>
    '${day.day} ${campusMonths[day.month - 1]}'
    '${day.year == now.year ? '' : ' ${day.year}'}';

/// "today", "tomorrow", "yesterday", "on Thursday" within the week ahead, or
/// "on 22 October".
String dayInSentence(DateTime day, DateTime now) {
  final away = day.difference(campusDay(now)).inDays;
  return switch (away) {
    0 => 'today',
    1 => 'tomorrow',
    -1 => 'yesterday',
    > 1 && < 7 => 'on ${campusDays[day.weekday - 1]}',
    _ => 'on ${dateWords(day, now)}',
  };
}

String kindWords(PersonalKind kind) => switch (kind) {
  PersonalKind.event => 'Event',
  PersonalKind.tutorial => 'Tutorial',
  PersonalKind.work => 'Work shift',
  PersonalKind.sport => 'Sport',
  PersonalKind.study => 'Study',
};

String _list(List<String> words) => words.length < 2
    ? words.join()
    : '${words.take(words.length - 1).join(', ')} and ${words.last}';

/// "Every Tuesday and Thursday", "Every weekday", "Every day".
String weekdayWords(Set<int> weekdays) {
  if (weekdays.length == 7) return 'Every day';
  if (weekdays.length == 5 && weekdays.every((day) => day < 6)) {
    return 'Every weekday';
  }
  return 'Every ${_list([for (final day in weekdays) campusDays[day - 1]])}';
}

String repeatWords(WeeklyRepeat repeat, DateTime now) =>
    '${weekdayWords(repeat.weekdays)} until ${dateWords(repeat.until, now)}';

/// The choices for a reminder. Null is none.
List<int?> leadChoices({required bool wholeDay}) => wholeDay
    ? const [null, 0, 1440, 10080]
    : const [null, 0, 5, 10, 15, 30, 60, 120, 1440, 10080];

String leadWords(int? lead, {required bool wholeDay}) {
  if (lead == null) return 'No reminder';
  if (wholeDay) {
    const at = '0$wholeDayReminderHour:00';
    return switch (lead) {
      0 => 'On the day, at $at',
      1440 => 'The day before, at $at',
      10080 => 'A week before, at $at',
      _ => '${spanLabel(Duration(minutes: lead))} before $at',
    };
  }
  return switch (lead) {
    0 => 'When it starts',
    1440 => '1 day before',
    10080 => '1 week before',
    _ => '${spanLabel(Duration(minutes: lead))} before',
  };
}

/// "CSC2042S lab" for a class, "MAM1000W exam", or the student's own title.
String busyWords(BusyTime busy) {
  final source = busy.source;
  if (source is! StudentEvent) return busy.title;
  if (isExamEvent(source) && source.courseCode.isNotEmpty) {
    return '${source.courseCode} exam';
  }
  final kind = eventKind(source);
  final title = eventTitle(source);
  return kind == null || title.toLowerCase().contains(kind.toLowerCase())
      ? title
      : '$title ${kind.toLowerCase()}';
}

/// "14:00 to 17:00", or the start alone when UCT gives no finish.
String busyTimesWords(BusyTime busy) => busy.endKnown
    ? '${hhmm(busy.start)} to ${hhmm(busy.end)}'
    : 'from ${hhmm(busy.start)}';

/// What an entry overlaps, in one or two sentences. Null when it is nothing.
/// [happens] is how many times the entry occurs.
String? clashWords(List<Clash> clashes, DateTime now, {required int happens}) {
  if (clashes.isEmpty) return null;

  String describe(Clash clash) =>
      '${busyWords(clash.other)}, ${busyTimesWords(clash.other)}';
  final first = clashes.first;
  final when = dayInSentence(first.occurrence.day, now);
  final days = {for (final clash in clashes) clash.occurrence.day}.length;
  if (days > 1) {
    return 'Overlaps on $days of $happens days. '
        'The first is $when: ${describe(first)}.';
  }
  final shown = clashes.take(2).map(describe).join(' and ');
  final more = clashes.length > 2 ? ', and ${clashes.length - 2} more' : '';
  return happens == 1
      ? 'Overlaps $shown$more.'
      : '${when[0].toUpperCase()}${when.substring(1)} it overlaps $shown$more.';
}

/// "Today", "Tomorrow", "Yesterday", "Friday" within a week, or a date.
String dueDayWords(DateTime day, DateTime now) =>
    switch (day.difference(campusDay(now)).inDays) {
      0 => 'Today',
      1 => 'Tomorrow',
      -1 => 'Yesterday',
      > 1 && < 7 => campusDays[day.weekday - 1],
      _ => dateWords(day, now),
    };

/// When a task is due: "Today, 14:00", "Tomorrow", "23 October".
String dueWords(PersonalTask task, DateTime now) {
  final day = task.dueDay;
  if (day == null) return 'No date';
  return [
    dueDayWords(day, now),
    if (task.dueTime case final time?) clockOf(time),
  ].join(', ');
}
