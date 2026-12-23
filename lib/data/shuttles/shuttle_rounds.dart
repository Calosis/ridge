import 'shuttle_advice.dart' show jammieNumbers;
import 'shuttle_departures.dart';
import 'shuttle_editions.dart';
import 'shuttle_stops.dart';
import 'shuttle_timetable.dart';

/// One published time of a round, in minutes since the day began. Past midnight
/// they go on counting.
typedef RoundCall = ({int column, String stopId, int minute});

/// One trip of a bus as UCT prints it: the times in a row that follow on each
/// other. What the row leaves out has no time, and Ridge gives it none.
class ShuttleRound {
  const ShuttleRound({
    required this.table,
    required this.section,
    required this.place,
    required this.calls,
  });

  final Timetable table;
  final TimetableSection section;

  /// Where in [table] it is printed.
  final String place;
  final List<RoundCall> calls;

  int get start => calls.first.minute;

  int get end => calls.last.minute;

  /// Its only time is at the first stop: when it leaves there, and no more.
  bool get _leavesOnly =>
      calls.length == 1 && calls.single.column == section.stopColumns.first;

  /// Its only time is at a later stop: where the bus is on its way to the next
  /// round, such as the first one of the morning.
  bool get _passesOnly => calls.length == 1 && !_leavesOnly;
}

/// Every round in [table], from top to bottom.
///
/// A time that goes backwards during the day starts another round: some sheets
/// print the two directions side by side. Around midnight it is the next
/// morning, on the same row and on the rows after it.
List<ShuttleRound> shuttleRounds(Timetable table) =>
    _read[table] ??= _roundsOf(table);

final _read = Expando<List<ShuttleRound>>();

List<ShuttleRound> _roundsOf(Timetable table) {
  final rounds = <ShuttleRound>[];
  for (final (sectionIndex, section) in table.sections.indexed) {
    var nights = 0;
    int? previousStart;
    for (final (rowIndex, row) in section.rows.indexed) {
      final times = <({int column, int minute})>[];
      for (final column in section.stopColumns) {
        if (column >= row.length || !isDeparture(row[column])) continue;
        final parts = row[column].split(':').map(int.parse).toList();
        times.add((column: column, minute: parts[0] * 60 + parts[1]));
      }
      if (times.isEmpty) continue;

      bool pastMidnight(int before, int after) =>
          before >= _late && after < _early;
      final start = times.first.minute;
      if (previousStart != null && pastMidnight(previousStart, start)) nights++;
      previousStart = start;
      var days = nights;
      int? previous;
      var calls = <RoundCall>[];
      void finish() {
        if (calls.isEmpty) return;
        rounds.add(
          ShuttleRound(
            table: table,
            section: section,
            place: '$sectionIndex:$rowIndex:${calls.first.column}',
            calls: calls,
          ),
        );
        calls = [];
      }

      for (final time in times) {
        if (previous != null && time.minute < previous) {
          pastMidnight(previous, time.minute) ? days++ : finish();
        }
        calls.add((
          column: time.column,
          stopId: shuttleStopId(section.headers[time.column]),
          minute: days * _day + time.minute,
        ));
        previous = time.minute;
      }
      finish();
    }
  }
  return rounds;
}

const _day = 24 * 60, _late = 20 * 60, _early = 5 * 60;

/// Every round of [route] on [day], which may be of several tables.
List<ShuttleRound> shuttleRoundsOn(
  ShuttleRoute route,
  DateTime day, {
  bool? holiday,
}) => [
  for (final table in route.on(day).tabs)
    if (timetableRunsOn(table.label, day, holiday: holiday))
      ...shuttleRounds(table),
];

/// What becomes of a bus after the last time in its row.
class RoundEnd {
  const RoundEnd._(this.leaves, {this.stopIds = const {}, this.next});

  /// Its service is over, or it waits for a round that begins here.
  static const finished = RoundEnd._(false);

  /// It goes on, as far as anybody can tell, and UCT does not say where to.
  static const untold = RoundEnd._(true);

  /// Whether anyone can get on.
  final bool leaves;

  /// Where it goes on to: one stop, or several at one place when UCT is not
  /// clear about which. Empty when it does not say. Nobody knows when it is
  /// there.
  final Set<String> stopIds;

  /// The round that starts there next. Without a stop when that is one of
  /// several.
  final ({String? stopId, int minute})? next;

  /// For a trip that UCT prints in two timetables, with an end in each. What
  /// one of them leaves open stays open.
  RoundEnd and(RoundEnd other) {
    if (!leaves) return other;
    if (!other.leaves) return this;
    final both = {...stopIds, ...other.stopIds};
    if (stopIds.isEmpty ||
        other.stopIds.isEmpty ||
        shuttlePlaceName(both) == null) {
      return untold;
    }
    return RoundEnd._(
      true,
      stopIds: both,
      next: next?.minute != other.next?.minute
          ? null
          : (
              stopId: next?.stopId == other.next?.stopId ? next?.stopId : null,
              minute: next!.minute,
            ),
    );
  }
}

/// How long a bus may be on its way to its next round, or wait for it. After
/// that it has had a break, and nobody knows where.
const _turn = 60;

/// Where the bus of [round] goes after its last time. [day] has every round of
/// [route] that day.
///
/// UCT's tables stop at the far end of a route, or at the last stop before
/// campus, while the bus goes on to where the next row starts. That is where
/// this says it goes, as long as UCT leaves no doubt:
///
/// * the timetable is for one route, and one bus at a time;
/// * the next round starts within [_turn], at a stop that the bus has not been
///   at in between;
/// * UCT's title has that stop as an end of the route. When it has the other
///   stop at the same place, it is one of the two.
RoundEnd shuttleRoundEnd(
  ShuttleRoute route,
  List<ShuttleRound> day,
  ShuttleRound round,
) {
  final stopId = round.calls.last.stopId;
  // The rest of its own row is where it goes, and that has no times.
  if (round._leavesOnly) return RoundEnd.untold;
  // Back where it began.
  if (round.calls.length > 1 && round.calls.first.stopId == stopId) {
    return RoundEnd.finished;
  }

  final later = [
    for (final other in day)
      if (!identical(other, round) && other.start >= round.end)
        (round: other, start: other.start)
      else if (round.end >= _late && other.start < _early)
        // In a table of its own, for the night after this day.
        (round: other, start: other.start + _day),
  ]..sort((a, b) => a.start.compareTo(b.start));
  if (later.isEmpty) {
    return round._passesOnly &&
            round.calls.single.column != round.section.stopColumns.last
        ? RoundEnd.untold
        : RoundEnd.finished;
  }

  final here = {stopId, ...shuttleStopsBeside(stopId)};
  final rounds = later.where((other) => !other.round._passesOnly).toList();
  if (rounds.indexed.any(
    (other) =>
        here.contains(other.$2.round.calls.first.stopId) &&
        // The next one, or with several buses any that this one can be.
        (other.$1 == 0 || other.$2.start - round.end <= _turn),
  )) {
    return RoundEnd.finished;
  }

  if (jammieNumbers(route.number.replaceAll(' ', '')).length != 1) {
    return RoundEnd.untold;
  }
  final passed = <ShuttleRound>{round};
  var from = round.end;
  for (final (index, other) in later.indexed) {
    final next = other.round;
    if (other.start <= from ||
        other.start - from > _turn ||
        other.start != next.start ||
        index + 1 < later.length && later[index + 1].start == other.start) {
      return RoundEnd.untold;
    }
    passed.add(next);
    from = other.start;
    if (next._passesOnly) continue;

    final target = next.calls.first.stopId;
    final alone = day.every(
      (other) =>
          passed.contains(other) ||
          other.start > next.start ||
          other.end < round.start,
    );
    final first = round.calls.first.stopId;
    final between =
        first != target &&
        !shuttleStopsBeside(target).contains(first) &&
        round.calls.any((call) => call.stopId == target);
    final ends = _endsOf(route);
    final stopIds = ends.contains(target)
        ? {target}
        : {target, ...shuttleStopsBeside(target).where(ends.contains)};
    if (!alone || between || !ends.any(stopIds.contains)) {
      return RoundEnd.untold;
    }
    return RoundEnd._(
      true,
      stopIds: stopIds,
      next: (stopId: target, minute: next.start),
    );
  }
  return RoundEnd.untold;
}

/// The ends of [route] in UCT's own words. Those of a PDF came with it; a sheet
/// can have them in its name or above a table.
Set<String> _endsOf(ShuttleRoute route) {
  if (route.isPdf) return route.ends;

  final live = {
    for (final table in route.tabs)
      for (final section in table.sections)
        for (final column in section.stopColumns)
          shuttleStopId(section.headers[column]),
  };
  Set<String>? found;
  for (final title in [
    route.name,
    for (final table in route.tabs) ...table.notes,
  ]) {
    final ends = shuttleEnds(
      title.replaceFirst(RegExp(r'^route [^:]*:\s*', caseSensitive: false), ''),
      live,
    );
    if (ends.isEmpty) continue;
    // Two titles that disagree leave it open.
    if (found != null && !found.containsAll(ends)) return const {};
    found = ends;
  }
  return found ?? const {};
}

/// 5 before 10, and those without a number last.
int byShuttleNumber(String a, String b) {
  int? digits(String number) =>
      int.tryParse(RegExp(r'\d+').stringMatch(number) ?? '');
  final first = digits(a), second = digits(b);
  if (first == second) return a.compareTo(b);
  return first == null || second != null && first > second ? 1 : -1;
}

/// "5", or "1/5" for a trip that is in the timetables of both.
String shuttleNumbers(List<ShuttleRoute> routes) {
  if (routes.length == 1) return routes.single.number;

  final numbers = <String>{};
  for (final route in routes) {
    final own = jammieNumbers(route.number.replaceAll(' ', ''));
    numbers.addAll(own.isEmpty ? {route.number} : own);
  }
  return (numbers.toList()..sort(byShuttleNumber)).join('/');
}
