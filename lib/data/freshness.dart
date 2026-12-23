import 'campus_info/campus_words.dart' show dateName;
import 'portal/student_models.dart' show clockTime;

/// How long a copy stays good enough to show without a word about its age.
///
/// Every kind of information names its limit where Ridge declares the source
/// of it: `LiveSource.goodFor`, `StudentTimetable.goodFor` and so on. Ask how
/// long it takes until an old copy sends a student to the wrong place.
abstract final class GoodFor {
  /// Today depends on it: buses, opening hours, deadlines.
  static const today = Duration(days: 1);

  /// It moves now and then: classes and exams.
  static const plans = Duration(days: 2);

  /// It grows, and what was there stays true: notices, marks, fees, events.
  static const days = Duration(days: 5);

  /// It hardly moves: guides, buildings, maps, rules.
  static const weeks = Duration(days: 28);
}

/// What is worth saying about the state of what a page shows.
enum Standing {
  /// Nothing to show yet, and it is on its way. A skeleton.
  waiting,

  /// Nothing to show, and it is not coming. The one message that says so.
  missing,

  /// Something good to show: "Updated 14:14", and no more. Also when the last
  /// quiet attempt failed, because nobody needs to do anything.
  fine,

  /// Something good to show, and the student asked for something newer in vain.
  /// A toast, because they are waiting for an answer.
  notNewer,

  /// What is shown is so old that it could mislead. One quiet line with its
  /// date, next to it.
  old,
}

/// The one rule for when a page says something about its own state.
///
/// [readAt] is when they last said what is on the page, or null when there is
/// nothing to show. [asked] when the student pulled down or tapped "Try again",
/// and not when a page opened or Ridge looked by itself. [readAt] and [now] are
/// two instants, or both what the clocks at UCT show.
Standing standingOf({
  required DateTime? readAt,
  required DateTime now,
  required Duration goodFor,
  bool loading = false,
  bool failed = false,
  bool asked = false,
}) {
  if (readAt == null) {
    return failed && !loading ? Standing.missing : Standing.waiting;
  }
  if (loading) return Standing.fine;
  if (asked && failed) return Standing.notNewer;
  return isOld(readAt, now, goodFor) ? Standing.old : Standing.fine;
}

/// Whether what was read at [readAt] could mislead by now.
bool isOld(DateTime readAt, DateTime now, Duration goodFor) =>
    now.difference(readAt) > goodFor;

/// When something was read, in the fewest words that are true: "14:14",
/// "yesterday", "3 days ago", "12 December".
///
/// Both are what the clocks at UCT show, as `uctTime` and `ClockScope.now` give
/// them.
String readWhen(DateTime readAt, DateTime now) {
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(readAt.year, readAt.month, readAt.day)).inDays;
  return switch (days) {
    <= 0 => clockTime(readAt),
    1 => 'yesterday',
    < 7 => '$days days ago',
    _ => dateName(readAt, now),
  };
}

/// The calm line under something that was read earlier.
String updatedWords(DateTime readAt, DateTime now) =>
    'Updated ${readWhen(readAt, now)}';

/// The line for a copy that is too old to pass over in silence.
String oldWords(DateTime readAt, DateTime now) =>
    'Last updated ${readWhen(readAt, now)}. It may have changed since.';
