import 'dart:math' as math;

import 'mark_plan.dart';
import 'uct_marks.dart';

/// Where a number on the screen came from.
enum MarkOrigin {
  none,

  /// Released in Amathuba.
  amathuba,

  /// Typed by the student.
  typed,

  /// Several marks, from both.
  mixed,
}

/// A part of the course with the mark it has so far.
class PartOutlook {
  const PartOutlook._({
    required this.part,
    required this.mark,
    required this.origin,
    required this.counted,
    required this.dropped,
    required this.unread,
    required this.share,
  });

  factory PartOutlook._of(
    CoursePart part,
    Map<String, double?> released,
    double scale,
  ) {
    final marks = <double>[];
    var typed = 0, amathuba = 0, unread = 0;
    for (final mark in part.marks) {
      final value = mark.typed ?? released[mark.gradeId];
      if (value == null) {
        if (mark.gradeId != null && !released.containsKey(mark.gradeId)) {
          unread++;
        }
        continue;
      }
      marks.add(value);
      mark.typed != null ? typed++ : amathuba++;
    }
    marks.sort();
    // At least one mark always counts, however many are dropped.
    final dropped = marks.isEmpty
        ? 0
        : part.dropLowest.clamp(0, marks.length - 1);
    final counted = marks.skip(dropped).toList();
    return PartOutlook._(
      part: part,
      mark: counted.isEmpty
          ? null
          : counted.fold(0.0, (sum, mark) => sum + mark) / counted.length,
      origin: typed > 0 && amathuba > 0
          ? MarkOrigin.mixed
          : typed > 0
          ? MarkOrigin.typed
          : amathuba > 0
          ? MarkOrigin.amathuba
          : MarkOrigin.none,
      counted: counted.length,
      dropped: dropped,
      unread: unread,
      share: part.counts ? (part.weight ?? 0) * scale : 0,
    );
  }

  final CoursePart part;

  /// The average of the marks that count, in percent. Null when there is none.
  final double? mark;
  final MarkOrigin origin;
  final int counted;
  final int dropped;

  /// Linked Amathuba marks whose value is not loaded.
  final int unread;

  /// Its share of the final mark, in percentage points of 100.
  final double share;

  bool get hasShare => share > 0;
  bool get pending => hasShare && mark == null;

  /// Its mark is below the minimum the student entered.
  bool get short =>
      part.minimum != null && mark != null && !reaches(mark!, part.minimum!);
}

/// What it takes to finish on a target.
sealed class Need {
  const Need({required this.settled});

  /// Every part has its mark, so nothing can change any more.
  final bool settled;
}

/// Reached, even with zero in whatever is left.
class NeedReached extends Need {
  const NeedReached({required super.settled});
}

/// The average needed in what is left, in percent.
class NeedMark extends Need {
  const NeedMark(this.percent) : super(settled: false);

  final double percent;
}

/// Not even full marks in the rest are enough. [best] is the most that is
/// still possible.
class NeedOutOfReach extends Need {
  const NeedOutOfReach(this.best, {required super.settled});

  final double best;
}

enum DpStanding {
  /// Done, or reached whatever happens in the rest.
  met,

  /// Above the minimum so far, with parts still to come.
  onTrack,

  /// Still possible.
  open,

  /// Not even full marks in the rest reach it.
  outOfReach,

  /// Marks or weights are missing, so nothing can be said.
  unknown,
}

class DpOutlook {
  const DpOutlook(this.rule, this.standing, {this.average, this.needed});

  final DpRequirement rule;
  final DpStanding standing;

  /// The average of its parts so far.
  final double? average;

  /// The average needed in its parts that are still to come.
  final double? needed;
}

/// Weights such as 33.33 three times are meant to be everything.
const _weightSlack = .05;

/// The arithmetic behind "What do I need?". An estimate from the student's own
/// numbers, never a result.
class MarkOutlook {
  MarkOutlook._(this.plan, this.parts, this.total);

  /// [released] maps the id of an Amathuba mark to its percentage, or to null
  /// when it was released without one, such as "Complete". An id that is not in
  /// it has not been loaded.
  factory MarkOutlook(
    MarkPlan plan, {
    Map<String, double?> released = const {},
  }) {
    final total = plan.parts.fold(
      0.0,
      (sum, part) => sum + (part.counts ? part.weight ?? 0 : 0),
    );
    // Three times 33.33 is a whole course too, not 99.99 of one.
    final scale = total >= 100 - _weightSlack ? 100 / total : 1.0;
    return MarkOutlook._(plan, [
      for (final part in plan.parts) PartOutlook._of(part, released, scale),
    ], total);
  }

  final MarkPlan plan;
  final List<PartOutlook> parts;

  /// What the weights add up to. Ideally 100.
  final double total;

  bool get addsUp => (total - 100).abs() <= _weightSlack;

  /// More than 100 in total: weights are then taken as shares of the total.
  bool get over => total > 100 + _weightSlack;

  /// Percentage points nobody has described yet. They count as still to come.
  double get missing => over || addsUp ? 0 : 100 - total;

  /// Parts that count but have no weight, and so are left out.
  late final List<PartOutlook> unweighted = [
    for (final part in parts)
      if (part.part.counts && !part.hasShare) part,
  ];

  late final List<PartOutlook> pending = [
    for (final part in parts)
      if (part.pending) part,
  ];

  /// Linked Amathuba marks that are not loaded make every figure wrong.
  bool get waiting => parts.any((part) => part.part.counts && part.unread > 0);

  /// Enough is known to estimate anything.
  bool get ready => total > 0 && !waiting;

  /// Percentage points already earned.
  late final double earned = parts.fold(
    0,
    (sum, part) => sum + (part.mark ?? 0) * part.share / 100,
  );

  /// The share of the course that is marked.
  late final double marked = parts.fold(
    0,
    (sum, part) => sum + (part.mark == null ? 0 : part.share),
  );

  /// The share still to come, including what is [missing].
  late final double ahead = () {
    final left = 100 - marked;
    return left <= _weightSlack ? 0.0 : left;
  }();

  bool get settled => ahead == 0;

  /// The average of the marks so far, by weight. It is also the final mark if
  /// the rest goes the same way. Null before the first mark.
  late final double? soFar = marked <= 0 ? null : earned / marked * 100;

  double get best => earned + ahead;

  /// The final mark with [marks] for some parts and [rest] for everything else
  /// that is still to come.
  double finish({required double rest, Map<String, double> marks = const {}}) {
    var sum = earned, left = ahead;
    for (final part in pending) {
      final mark = marks[part.part.id];
      if (mark == null) continue;
      sum += mark * part.share / 100;
      left -= part.share;
    }
    return sum + rest * math.max(0, left) / 100;
  }

  Need need(num target) {
    if (reaches(earned, target)) return NeedReached(settled: settled);
    if (settled || !reaches(best, target)) {
      return NeedOutOfReach(best, settled: settled);
    }
    return NeedMark(math.min(100, (target - earned) / ahead * 100));
  }

  /// Parts to come whose own minimum asks for more than [target] does.
  List<PartOutlook> heldByMinimum(num target) {
    final asked = switch (need(target)) {
      NeedMark(:final percent) => percent,
      NeedReached() => 0.0,
      NeedOutOfReach() => double.infinity,
    };
    return [
      for (final part in pending)
        if (part.part.minimum case final minimum? when !reaches(asked, minimum))
          part,
    ];
  }

  /// Marked parts below the minimum the student entered for them.
  late final List<PartOutlook> belowMinimum = [
    for (final part in parts)
      if (part.short && part.part.counts) part,
  ];

  late final List<DpOutlook> requirements = [
    for (final rule in plan.requirements) _requirement(rule),
  ];

  DpOutlook _requirement(DpRequirement rule) {
    final minimum = rule.minimum;
    if (minimum == null) {
      return DpOutlook(rule, rule.met ? DpStanding.met : DpStanding.open);
    }

    final chosen = [
      for (final part in parts)
        if (rule.partIds.contains(part.part.id) && part.part.counts) part,
    ];
    // One part is its own average, whatever it weighs.
    final alone = chosen.length == 1;
    if (chosen.isEmpty ||
        chosen.any((part) => part.unread > 0) ||
        !alone && chosen.any((part) => !part.hasShare)) {
      return DpOutlook(rule, DpStanding.unknown);
    }

    double weigh(PartOutlook part) => alone ? 1 : part.share;
    var points = 0.0, done = 0.0, open = 0.0;
    for (final part in chosen) {
      final mark = part.mark;
      if (mark == null) {
        open += weigh(part);
      } else {
        done += weigh(part);
        points += mark * weigh(part);
      }
    }
    final average = done == 0 ? null : points / done;
    if (open == 0) {
      return DpOutlook(
        rule,
        reaches(average!, minimum) ? DpStanding.met : DpStanding.outOfReach,
        average: average,
      );
    }
    final needed = (minimum * (done + open) - points) / open;
    if (reaches(0, needed)) {
      return DpOutlook(rule, DpStanding.met, average: average);
    }
    if (!reaches(100, needed)) {
      return DpOutlook(rule, DpStanding.outOfReach, average: average);
    }
    return DpOutlook(
      rule,
      average != null && reaches(average, minimum)
          ? DpStanding.onTrack
          : DpStanding.open,
      average: average,
      needed: needed,
    );
  }
}
