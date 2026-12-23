import 'package:flutter/foundation.dart';

import '../freshness.dart';
import '../portal/student_models.dart' show uctTime;
import '../trouble.dart';

/// Why the newest answer of a source could not be used.
enum LiveProblem {
  /// The server could not be reached: no connection, most of the time.
  offline(Trouble.offline),

  /// The server says it cannot help right now, or takes too long to answer.
  down(Trouble.noAnswer),

  /// The page answered and Ridge cannot read what it says, or it is gone from
  /// its address. Trying again rarely helps; the official page does.
  changed(Trouble.changed);

  const LiveProblem(this.trouble);

  /// What a page says about it.
  final Trouble trouble;
}

/// Where a [LiveFeed] stands. Pages `switch` over it.
@immutable
sealed class LiveState<T extends Object> {
  const LiveState();

  /// The copy to show, if there is one.
  T? get valueOrNull => null;
}

/// Nothing to show yet, and an answer is on its way.
final class LiveWaiting<T extends Object> extends LiveState<T> {
  const LiveWaiting();
}

/// The last copy that could be read, however old it is.
final class LiveCopy<T extends Object> extends LiveState<T> {
  const LiveCopy(
    this.value, {
    required this.checkedAt,
    required this.goodFor,
    this.checking = false,
    this.problem,
  });

  final T value;

  /// When the source last said this, in UTC.
  final DateTime checkedAt;

  /// See `LiveSource.goodFor`.
  final Duration goodFor;

  /// A newer answer is on its way.
  final bool checking;

  /// Why the newest attempt did not replace this copy.
  final LiveProblem? problem;

  /// Whether a student may act on this today: "Open until 22:00", "Be at the
  /// stop by 08:05". That takes a copy of the last day, however long the source
  /// may be shown without its age, and one whose page does not say something
  /// else by now. That the last attempt found no connection changes nothing.
  ///
  /// [now] is what the clocks at UCT show, as `ClockScope.now` gives it.
  bool isCurrent(DateTime now) =>
      problem != LiveProblem.changed &&
      !isOld(
        uctTime(checkedAt),
        now,
        goodFor < GoodFor.today ? goodFor : GoodFor.today,
      );

  /// Whether this is too old to show without saying so.
  bool saysItsAge(DateTime now) =>
      !checking && isOld(uctTime(checkedAt), now, goodFor);

  @override
  T get valueOrNull => value;
}

/// Nothing to show, and no copy from before.
final class LiveMissing<T extends Object> extends LiveState<T> {
  const LiveMissing(this.problem);

  final LiveProblem problem;
}
