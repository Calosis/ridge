import '../../core/campus_clock.dart' show campusDays, campusMonths;
import '../portal/student_models.dart';
import 'course_tools_models.dart';

/// What Amathuba's records say about one assignment. A failed check stays
/// [unavailable] so it never reads as "not submitted".
enum ReceiptState {
  checking,
  submitted,
  completed,
  none,
  unavailable,

  /// Amathuba keeps it from Ridge, so asking again brings nothing.
  refused,
}

class AssignmentReceipt {
  const AssignmentReceipt(this.state, {this.date, this.score});

  factory AssignmentReceipt.of(List<AmathubaAssignmentRecord> records) {
    DateTime? latest(Iterable<DateTime?> dates) => dates
        .whereType<DateTime>()
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);

    final score = records.map((r) => r.score).nonNulls.firstOrNull;
    if (records.any((record) => record.submitted)) {
      return AssignmentReceipt(
        ReceiptState.submitted,
        score: score,
        date: latest([
          for (final record in records)
            for (final submission in record.submissions) submission.date,
        ]),
      );
    }
    final completed = latest(records.map((record) => record.completed));
    return AssignmentReceipt(
      completed == null ? ReceiptState.none : ReceiptState.completed,
      date: completed,
      score: score,
    );
  }

  final ReceiptState state;
  final DateTime? date;
  final num? score;

  /// Nothing more is expected from the student.
  bool get settled =>
      state == ReceiptState.submitted || state == ReceiptState.completed;

  bool get known => !const {
    ReceiptState.checking,
    ReceiptState.unavailable,
    ReceiptState.refused,
  }.contains(state);
}

/// The order of the list: what needs the student first.
enum AssignmentStage {
  /// Past its due date, with a published closing time still ahead.
  overdue('Overdue, but still open'),
  soon('Next 7 days'),
  later('Later'),
  undated('No due date'),
  done('Handed in'),
  past('Past deadlines');

  const AssignmentStage(this.title);

  final String title;

  /// Work the student can still do something about.
  bool get open => index <= undated.index;
}

/// [now] is campus time, as [ClockScope] gives it.
AssignmentStage assignmentStage(
  AmathubaAssignment assignment,
  AssignmentReceipt? receipt,
  DateTime now,
) {
  if (receipt?.settled ?? false) return AssignmentStage.done;

  final due = assignment.due == null ? null : uctTime(assignment.due!);
  final close = assignment.close == null ? null : uctTime(assignment.close!);
  if (close != null && close.isBefore(now)) return AssignmentStage.past;
  if (due == null) return AssignmentStage.undated;
  if (due.isBefore(now)) {
    // Without a closing time Amathuba does not say whether late work is taken.
    return close == null ? AssignmentStage.past : AssignmentStage.overdue;
  }
  return due.isBefore(now.add(const Duration(days: 7)))
      ? AssignmentStage.soon
      : AssignmentStage.later;
}

/// Upcoming work by the nearest deadline, past work by the most recent one.
int compareDeadlines(AmathubaAssignment a, AmathubaAssignment b, DateTime now) {
  final first = a.due, second = b.due;
  if (first == null && second == null) return a.name.compareTo(b.name);
  if (first == null) return 1;
  if (second == null) return -1;

  final past = uctTime(first).isBefore(now);
  if (past != uctTime(second).isBefore(now)) return past ? 1 : -1;

  return past ? second.compareTo(first) : first.compareTo(second);
}

int _daysApart(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// "15 Nov", with the year only when it is not this one.
String shortDay(DateTime date, DateTime now) {
  final local = uctTime(date);
  final day = '${local.day} ${campusMonths[local.month - 1].substring(0, 3)}';
  return local.year == now.year ? day : '$day ${local.year}';
}

/// "Tomorrow, 23:59", "Friday, 17:00", "15 Nov, 12:00".
String plainDeadline(DateTime date, DateTime now) {
  final local = uctTime(date);
  final time = hhmm(date);
  return switch (_daysApart(now, local)) {
    0 => 'Today, $time',
    1 => 'Tomorrow, $time',
    -1 => 'Yesterday, $time',
    > 1 && < 7 => '${campusDays[local.weekday - 1]}, $time',
    _ => '${shortDay(date, now)}, $time',
  };
}

/// "Tomorrow" inside a sentence, without touching weekday or month names.
String inSentence(String deadline) =>
    RegExp('^(Today|Tomorrow|Yesterday)').hasMatch(deadline)
    ? deadline[0].toLowerCase() + deadline.substring(1)
    : deadline;

/// "Friday 16 October", with the year only when it is not this one.
String plainDay(DateTime date, DateTime now) {
  final local = uctTime(date);
  return '${campusDays[local.weekday - 1]} ${local.day} '
      '${campusMonths[local.month - 1]}'
      '${local.year == now.year ? '' : ' ${local.year}'}';
}

/// "Sunday 15 November, 14:00 SAST", with the year only when it is not this
/// one. The time and its zone never end up on different lines.
String fullDeadline(DateTime date, DateTime now) {
  return '${plainDay(date, now)}, ${hhmm(date)}';
}

/// How long until [date], as a figure and its unit. Whole units are rounded
/// down, so the dial never promises more time than there is.
({int value, String unit}) timeLeft(DateTime date, DateTime now) {
  final left = uctTime(date).difference(now);
  final (value, unit) = left.inHours >= 48
      ? (left.inDays, 'day')
      : left.inMinutes >= 120
      ? (left.inHours, 'hour')
      : (left.inMinutes.clamp(0, 119), 'min');
  return (value: value, unit: unit == 'min' || value == 1 ? unit : '${unit}s');
}

/// "78", "21.5". Whole marks lose their decimal point.
String markText(num mark) =>
    mark == mark.roundToDouble() ? '${mark.round()}' : '$mark';
