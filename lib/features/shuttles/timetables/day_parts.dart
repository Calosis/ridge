/// How the times of one day stand on a page: in parts of the day, in columns
/// that keep the same minute, and with what is regular about them in words.
/// Plain Dart.
library;

import 'dart:math' as math;

import '../../../data/portal/student_models.dart' show clockTime;

enum DayPart {
  /// Published on this day, so before its first bus of the morning.
  night('After midnight', 0),
  morning('Morning', 4),
  afternoon('Afternoon', 12),
  evening('Evening', 18);

  const DayPart(this.label, this.from);

  final String label;

  /// The hour it starts.
  final int from;

  static DayPart of(DateTime at) =>
      values.lastWhere((part) => at.hour >= part.from);
}

/// Splits what is sorted by time into the parts of its day. A part without
/// anything is not there.
Map<DayPart, List<T>> byDayPart<T>(
  Iterable<T> all,
  DateTime Function(T item) at,
) {
  final parts = <DayPart, List<T>>{};
  for (final item in all) {
    (parts[DayPart.of(at(item))] ??= []).add(item);
  }
  return parts;
}

/// What is regular about [times]: "Every 20 min", "Every hour, at 5 past" or
/// "Every 20 min until 17:01" only if that is exactly so, and "About every hour"
/// when no gap is far from it. Null when there are too few of them to speak of a
/// rhythm, or when there is none.
String? dayRhythm(List<DateTime> times) {
  final all = times.toSet().toList();
  final gaps = [
    for (var i = 1; i < all.length; i++)
      all[i].difference(all[i - 1]).inMinutes,
  ];
  if (gaps.length < 2) return null;

  // The longest stretch with the same gap, from the time at [start].
  var start = 0, length = 0;
  for (var from = 0; from < gaps.length; from++) {
    var to = from;
    while (to < gaps.length && gaps[to] == gaps[from]) {
      to++;
    }
    if (to - from > length) (start, length) = (from, to - from);
  }
  if (length == gaps.length) return _every(gaps.first, all.first);
  if (length >= 4 && length >= gaps.length * .6) {
    return [
      'Every ${_span(gaps[start])}',
      if (start > 0) 'from ${clockTime(all[start])}',
      if (start + length < gaps.length)
        '${start > 0 ? 'to' : 'until'} ${clockTime(all[start + length])}',
    ].join(' ');
  }

  // Nearly regular, in a round number that no gap is far from.
  final least = gaps.reduce(math.min), most = gaps.reduce(math.max);
  for (final round in const [60, 30, 15, 20, 10, 40, 45, 90, 120]) {
    final off = math.max(most - round, round - least);
    if (off <= round * .15) return 'About every ${_span(round)}';
  }
  return null;
}

String _every(int gap, DateTime first) => gap != 60
    ? 'Every ${_span(gap)}'
    : switch (first.minute) {
        0 => 'Every hour, on the hour',
        30 => 'Every hour, at half past',
        final minute => 'Every hour, at $minute past',
      };

String _span(int gap) => gap == 60
    ? 'hour'
    : gap % 60 == 0
    ? '${gap ~/ 60} hr'
    : '$gap min';

/// How many columns the [times] of a day stand in, where [fit] have room.
///
/// A bus every 15 minutes gets four, one every ten minutes six: then a row is
/// an hour and every column keeps its minute. With three, the ten minutes
/// still make half an hour. Without such a rhythm there are four.
int dayColumns(List<DateTime> times, int fit) {
  final most = math.min(fit, 6);
  if (most < 3) return math.max(1, most);

  double kept(int columns) {
    if (times.length <= columns) return 0;
    var same = 0.0;
    for (var i = columns; i < times.length; i++) {
      same += switch ((times[i].minute - times[i - columns].minute) % 60) {
        0 => 1,
        30 => .8,
        _ => 0,
      };
    }
    return same / (times.length - columns);
  }

  var best = math.min(most, 4);
  // An hourly bus keeps its minute in any number of columns.
  var share = math.max(.6, kept(best));
  for (var columns = 3; columns <= most; columns++) {
    // More of them are smaller, so they have to be worth it.
    if (kept(columns) case final found when found > share + .1) {
      best = columns;
      share = found;
    }
  }
  return best;
}
