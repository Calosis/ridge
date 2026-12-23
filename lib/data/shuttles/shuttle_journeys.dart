import 'dart:math' as math;

import 'shuttle_departures.dart';
import 'shuttle_editions.dart';
import 'shuttle_rounds.dart';
import 'shuttle_stops.dart';
import 'shuttle_timetable.dart';

export 'shuttle_stops.dart' show shuttleStopId, shuttleStopsBeside;

class ShuttlePoint {
  const ShuttlePoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  double distanceTo(ShuttlePoint other) {
    const radians = math.pi / 180;
    final a = (other.latitude - latitude) * radians;
    final b = (other.longitude - longitude) * radians;
    final h =
        math.pow(math.sin(a / 2), 2) +
        math.cos(latitude * radians) *
            math.cos(other.latitude * radians) *
            math.pow(math.sin(b / 2), 2);
    return 6371000 * 2 * math.asin(math.sqrt(h.clamp(0, 1)));
  }

  String get coordinates => '$latitude,$longitude';
}

class JourneyStop {
  const JourneyStop({
    required this.id,
    required this.name,
    this.point,
    this.sourceUrl,
    this.locationNote,
    this.landmark = false,
  });

  final String id;
  final String name;
  final ShuttlePoint? point;
  final String? sourceUrl;
  final String? locationNote;
  final bool landmark;
}

List<JourneyStop> journeyStops(
  List<ShuttleRoute> routes, {
  List<JourneyStop> mapped = const [],
}) {
  final known = {for (final stop in mapped) stop.id: stop};
  final ids = {
    for (final route in routes)
      for (final stop in shuttleBoardingStops(route)) shuttleStopId(stop),
  };
  final stops = ids
      .map((id) => known[id] ?? JourneyStop(id: id, name: shuttleStopName(id)))
      .toList();
  return stops..sort((a, b) => a.name.compareTo(b.name));
}

class JourneyCall {
  const JourneyCall(this.stop, this.at);

  final String stop;
  final DateTime at;
}

class JourneyRun {
  const JourneyRun({
    required this.id,
    required this.routes,
    required this.table,
    required this.calls,
  });

  final String id;

  /// Usually one. UCT prints some trips in the timetables of two.
  final List<ShuttleRoute> routes;
  final Timetable table;
  final List<JourneyCall> calls;

  ShuttleRoute get route => routes.first;

  /// "5", or "1/5".
  String get numbers => shuttleNumbers(routes);

  bool _isOf(JourneyRun other) =>
      routes.any((route) => other.routes.any((same) => same.id == route.id));
}

/// Only published time cells on the same trip row establish a connection.
/// Header order alone never implies a return trip, and blank/no-service cells
/// never create a boarding or alighting call. Midnight stays on that trip.
List<JourneyRun> journeyRuns(List<ShuttleRoute> routes, DateTime day) => [
  for (final (:run, end: _, day: _) in _runs(routes, day))
    if (run.calls.length > 1) run,
];

typedef _Run = ({JourneyRun run, RoundEnd end, DateTime day});

/// Every trip on [day], and what becomes of its bus. One that is in two
/// timetables is one trip.
List<_Run> _runs(List<ShuttleRoute> routes, DateTime day, {bool? holiday}) {
  final start = shuttleDay(day);
  final runs = <String, _Run>{};
  for (final route in routes.map((route) => route.on(day))) {
    if (!route.covers(day)) continue;
    final rounds = shuttleRoundsOn(route, day, holiday: holiday);
    for (final round in rounds) {
      final id =
          '${route.id}:${round.table.gid}:${round.place}:'
          '${start.toIso8601String()}';
      final end = shuttleRoundEnd(route, rounds, round);
      final same = round.calls.length == 1
          ? id
          : round.calls.map((call) => '${call.stopId}@${call.minute}').join();
      final other = runs[same];
      runs[same] = (
        run: JourneyRun(
          id: other?.run.id ?? id,
          routes: [
            ...?other?.run.routes,
            if (other == null || !other.run.routes.contains(route)) route,
          ],
          table: round.table,
          calls: [
            for (final call in round.calls)
              JourneyCall(
                call.stopId,
                start.add(Duration(minutes: call.minute)),
              ),
          ],
        ),
        end: other?.end.and(end) ?? end,
        day: start,
      );
    }
  }
  return runs.values.toList();
}

class JourneyLeg {
  const JourneyLeg(this.run, this.boardIndex, this.alightIndex)
    : stopIds = const {},
      next = null;

  /// Stays on the bus after the last time in its row, see [RoundEnd].
  const JourneyLeg.untimed(
    this.run,
    this.boardIndex, {
    required this.stopIds,
    required this.next,
  }) : alightIndex = null;

  final JourneyRun run;
  final int boardIndex;

  /// Null when UCT gives no time for where the student gets off.
  final int? alightIndex;

  /// Then it is one of these, at one place.
  final Set<String> stopIds;

  /// And there the next round starts at this time. The stop is null when that
  /// is one of several.
  final ({String? stopId, DateTime at})? next;

  JourneyCall get board => run.calls[boardIndex];

  JourneyCall? get alight =>
      alightIndex == null ? null : run.calls[alightIndex!];

  /// The calls of the ride that have a time.
  List<JourneyCall> get calls =>
      run.calls.sublist(boardIndex, (alightIndex ?? run.calls.length - 1) + 1);

  /// Where the student gets off, or null when UCT leaves open at which of two
  /// stops that is.
  String? get alightStop => alight?.stop ?? stopIds.singleOrNull;

  /// "Upper Campus North", or "Upper Campus".
  String get to => switch (alight) {
    final alight? => shuttleStopName(alight.stop),
    null => shuttlePlaceName(stopIds)!,
  };
}

class ShuttleJourney {
  const ShuttleJourney(this.legs);

  final List<JourneyLeg> legs;

  DateTime get departure => legs.first.board.at;

  /// Null when UCT gives no time for it.
  DateTime? get arrival => legs.last.alight?.at;

  int get changes => legs.length - 1;

  String get signature => legs
      .map(
        (leg) =>
            '${leg.run.route.id}:${leg.board.stop}:${leg.to}:${leg.board.at}',
      )
      .join('|');
}

typedef UntimedShuttleOption = ({
  ShuttleRoute route,
  String origin,
  String destination,
});

/// Coverage is useful when a return leg is not timed in the sheet. It is not a
/// confirmed journey and is never used to manufacture a timed connection.
List<UntimedShuttleOption> untimedShuttleCoverage({
  required List<ShuttleRoute> routes,
  required Set<String> origins,
  required Set<String> destinations,
  required DateTime after,
  bool? holiday,
}) {
  final result = <UntimedShuttleOption>[];
  final seen = <String>{};
  for (final route in routes.map((route) => route.on(after))) {
    if (!route.covers(after)) continue;
    for (final table in route.tabs) {
      if (!timetableRunsOn(table.label, after, holiday: holiday)) continue;
      for (final section in table.sections) {
        for (final column in section.stopColumns) {
          final origin = shuttleStopId(section.headers[column]);
          if (!origins.contains(origin)) continue;
          final hasDeparture = section.departures(column).any((time) {
            final parts = time.split(':').map(int.parse).toList();
            return !shuttleDay(after)
                .add(Duration(hours: parts[0], minutes: parts[1]))
                .isBefore(shuttleMinute(after));
          });
          if (!hasDeparture) continue;
          for (final other in section.stopColumns) {
            final destination = shuttleStopId(section.headers[other]);
            if (destination == origin ||
                !destinations.contains(destination) ||
                section.departures(other).isEmpty) {
              continue;
            }
            if (seen.add('${route.id}:$origin:$destination')) {
              result.add((
                route: route,
                origin: origin,
                destination: destination,
              ));
            }
          }
        }
      }
    }
  }
  return result.take(3).toList();
}

/// Finds direct trips or one same-stop transfer, with a real published arrival
/// and at least ten minutes to change buses. Dates are SAST wall-clock values.
///
/// A direct trip can also end where UCT does not time the bus any more, see
/// [shuttleRoundEnd]. Nobody can say when that arrives, so there is no change
/// after it.
List<ShuttleJourney> planShuttleJourneys({
  required List<ShuttleRoute> routes,
  required Set<String> origins,
  required Set<String> destinations,
  required DateTime after,
  bool? holiday,
  int limit = 6,
}) {
  if (origins.isEmpty || destinations.isEmpty) return [];

  final day = shuttleDay(after);
  final all = [
    ..._runs(routes, day.subtract(const Duration(days: 1))),
    ..._runs(routes, day, holiday: holiday),
    ..._runs(routes, day.add(const Duration(days: 1))),
  ];
  final lastDeparture = day.add(const Duration(days: 1));
  bool isInTime(JourneyCall board) =>
      !board.at.isBefore(shuttleMinute(after)) &&
      board.at.isBefore(lastDeparture);
  final boards = <String, List<({JourneyRun run, int index})>>{};
  for (final (:run, end: _, day: _) in all) {
    for (var i = 0; i < run.calls.length - 1; i++) {
      boards.putIfAbsent(run.calls[i].stop, () => []).add((run: run, index: i));
    }
  }
  final found = <String, ShuttleJourney>{};
  void add(List<JourneyLeg> legs) {
    final journey = ShuttleJourney(legs);
    if (journey.arrival!.difference(journey.departure) >
        const Duration(hours: 3)) {
      return;
    }

    found[journey.signature] = journey;
  }

  for (final origin in origins) {
    for (final first in boards[origin] ?? <({JourneyRun run, int index})>[]) {
      final board = first.run.calls[first.index];
      if (!isInTime(board)) continue;
      for (var to = first.index + 1; to < first.run.calls.length; to++) {
        final alight = first.run.calls[to];
        if (!alight.at.isAfter(board.at) || alight.stop == origin) continue;
        final firstLeg = JourneyLeg(first.run, first.index, to);
        if (destinations.contains(alight.stop)) {
          add([firstLeg]);
          continue;
        }
        for (final second
            in boards[alight.stop] ?? <({JourneyRun run, int index})>[]) {
          if (second.run._isOf(first.run)) continue;
          final transfer = second.run.calls[second.index];
          final wait = transfer.at.difference(alight.at);
          if (wait < const Duration(minutes: 10) ||
              wait > const Duration(minutes: 90)) {
            continue;
          }
          for (
            var end = second.index + 1;
            end < second.run.calls.length;
            end++
          ) {
            final destination = second.run.calls[end];
            if (!destinations.contains(destination.stop) ||
                !destination.at.isAfter(transfer.at) ||
                destination.stop == origin) {
              continue;
            }
            add([firstLeg, JourneyLeg(second.run, second.index, end)]);
          }
        }
      }
    }
  }
  final timed = found.values.toList()
    ..sort((a, b) {
      final arrival = a.arrival!.compareTo(b.arrival!);
      if (arrival != 0) return arrival;
      final changes = a.changes.compareTo(b.changes);
      return changes != 0 ? changes : a.departure.compareTo(b.departure);
    });
  // Keep useful alternatives, rather than six variations of the same first bus.
  final departures = <String>{};
  final journeys = timed
      .where(
        (j) => departures.add(
          '${j.legs.first.run.id}:${j.legs.first.board.stop}:${j.legs.last.alight!.stop}',
        ),
      )
      .toList();

  // Without an arrival, a trip goes before those that leave later.
  final untimed = [
    for (final run in all)
      for (final origin in origins)
        if (_goingOn(run, origin, destinations) case final leg?)
          if (isInTime(leg.board)) ShuttleJourney([leg]),
  ]..sort((a, b) => a.departure.compareTo(b.departure));
  // Nobody needs to change when a bus that leaves no earlier goes all the way,
  // and begins its next round there before they would arrive.
  journeys.removeWhere(
    (journey) =>
        journey.changes > 0 &&
        untimed.any((other) {
          final there = other.legs.single.next?.at;
          return there != null &&
              !there.isAfter(journey.arrival!) &&
              !other.departure.isBefore(journey.departure);
        }),
  );
  // Nor to go the long way round, when another bus leaves for there while the
  // first one is still elsewhere.
  DateTime lastSeen(ShuttleJourney journey) => journey.legs.last.calls.last.at;
  final others = [...journeys, ...untimed];
  untimed.removeWhere(
    (journey) => others.any(
      (other) =>
          !other.departure.isBefore(journey.departure) &&
          !lastSeen(other).isAfter(lastSeen(journey)) &&
          (other.departure != journey.departure ||
              lastSeen(other) != lastSeen(journey)),
    ),
  );
  for (final journey in untimed.reversed) {
    final index = journeys.indexWhere(
      (other) => other.departure.isAfter(journey.departure),
    );
    journeys.insert(index < 0 ? journeys.length : index, journey);
  }
  return journeys.take(limit).toList();
}

/// The way from [origin] to where the bus goes on to, when that is one of
/// [destinations] and has no time.
JourneyLeg? _goingOn(_Run run, String origin, Set<String> destinations) {
  final (run: JourneyRun(:calls), :end, :day) = run;
  // At the last call from there: whoever gets on before that goes round first.
  final board = calls.lastIndexWhere((call) => call.stop == origin);
  if (board < 0 ||
      !end.stopIds.any(destinations.contains) ||
      end.stopIds.contains(origin) ||
      shuttleStopsBeside(origin).any(end.stopIds.contains) ||
      calls.skip(board + 1).any((call) => destinations.contains(call.stop))) {
    return null;
  }
  final next = end.next;
  return JourneyLeg.untimed(
    run.run,
    board,
    stopIds: end.stopIds,
    next: next == null
        ? null
        : (stopId: next.stopId, at: day.add(Duration(minutes: next.minute))),
  );
}
