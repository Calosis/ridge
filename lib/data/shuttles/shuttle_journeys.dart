import 'dart:math' as math;

import 'shuttle_departures.dart';
import 'shuttle_timetable.dart';

String shuttleStopId(String label) {
  final value = label
      .split(' · ')
      .first
      .trim()
      .toUpperCase()
      .replaceAll(RegExp(r'\s+'), ' ');
  return switch (value) {
    'CLARINUS' => 'CARINUS',
    'ROSCOMMON' => 'ROSCOMMON HOUSE',
    'LIESBEECK VIA MOWBRAY' => 'LIESBEECK',
    _ => value,
  };
}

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
    required this.route,
    required this.table,
    required this.calls,
  });

  final String id;
  final ShuttleRoute route;
  final Timetable table;
  final List<JourneyCall> calls;
}

/// Only published time cells on the same trip row establish a connection.
/// Header order alone never implies a return trip, and blank/no-service cells
/// never create a boarding or alighting call. Midnight stays on that trip.
List<JourneyRun> journeyRuns(
  List<ShuttleRoute> routes,
  DateTime day, {
  bool? holiday,
}) {
  final runs = <JourneyRun>[];
  for (final route in routes) {
    final period = ShuttleServicePeriod.parse(route.notice);
    if (period != null && !period.contains(day)) continue;
    for (final table in route.tabs) {
      if (!timetableRunsOn(table.label, day, holiday: holiday)) continue;
      for (final (sectionIndex, section) in table.sections.indexed) {
        var dayOffset = 0;
        int? previousStart;
        for (final (rowIndex, row) in section.rows.indexed) {
          final times = <({int column, int minute})>[];
          for (final column in section.stopColumns) {
            if (column >= row.length || !isDeparture(row[column])) continue;
            final parts = row[column].split(':').map(int.parse).toList();
            times.add((column: column, minute: parts[0] * 60 + parts[1]));
          }
          if (times.isEmpty) continue;
          final start = times.first.minute;
          if (previousStart != null &&
              previousStart >= 20 * 60 &&
              start < 5 * 60) {
            dayOffset++;
          }
          previousStart = start;
          var offset = dayOffset;
          int? previousMinute;
          var calls = <JourneyCall>[];
          var part = 0;
          void commit() {
            if (calls.length > 1) {
              runs.add(
                JourneyRun(
                  id: '${route.id}:${table.gid}:$sectionIndex:$rowIndex:${shuttleDay(day).toIso8601String()}:${part++}',
                  route: route,
                  table: table,
                  calls: calls,
                ),
              );
            }
            calls = [];
          }

          for (final time in times) {
            if (previousMinute != null && time.minute < previousMinute) {
              if (previousMinute >= 20 * 60 && time.minute < 5 * 60) {
                offset++;
              } else {
                // Some sheets place opposite directions side by side. A time
                // going backwards during the day is not a through journey.
                commit();
              }
            }
            calls.add(
              JourneyCall(
                shuttleStopId(section.headers[time.column]),
                shuttleDay(day)
                    .add(Duration(days: offset, minutes: time.minute)),
              ),
            );
            previousMinute = time.minute;
          }
          commit();
        }
      }
    }
  }
  return runs;
}

class JourneyLeg {
  const JourneyLeg(this.run, this.boardIndex, this.alightIndex);

  final JourneyRun run;
  final int boardIndex;
  final int alightIndex;

  JourneyCall get board => run.calls[boardIndex];

  JourneyCall get alight => run.calls[alightIndex];
}

class ShuttleJourney {
  const ShuttleJourney(this.legs);

  final List<JourneyLeg> legs;

  DateTime get departure => legs.first.board.at;

  DateTime get arrival => legs.last.alight.at;

  int get changes => legs.length - 1;

  String get signature => legs
      .map(
        (leg) =>
            '${leg.run.route.id}:${leg.board.stop}:${leg.alight.stop}:${leg.board.at}',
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
  for (final route in routes) {
    final period = ShuttleServicePeriod.parse(route.notice);
    if (period != null && !period.contains(after)) continue;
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
  final runs = [
    ...journeyRuns(routes, day.subtract(const Duration(days: 1))),
    ...journeyRuns(routes, day, holiday: holiday),
    ...journeyRuns(routes, day.add(const Duration(days: 1))),
  ];
  final lastDeparture = day.add(const Duration(days: 1));
  final boards = <String, List<({JourneyRun run, int index})>>{};
  for (final run in runs) {
    for (var i = 0; i < run.calls.length - 1; i++) {
      boards.putIfAbsent(run.calls[i].stop, () => []).add((run: run, index: i));
    }
  }
  final found = <String, ShuttleJourney>{};
  void add(List<JourneyLeg> legs) {
    final journey = ShuttleJourney(legs);
    if (journey.arrival.difference(journey.departure) >
        const Duration(hours: 3)) {
      return;
    }

    found[journey.signature] = journey;
  }

  for (final origin in origins) {
    for (final first in boards[origin] ?? <({JourneyRun run, int index})>[]) {
      final board = first.run.calls[first.index];
      if (board.at.isBefore(shuttleMinute(after)) ||
          !board.at.isBefore(lastDeparture)) {
        continue;
      }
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
          if (second.run.route.id == first.run.route.id) continue;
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
  final journeys = found.values.toList()
    ..sort((a, b) {
      final arrival = a.arrival.compareTo(b.arrival);
      if (arrival != 0) return arrival;
      final changes = a.changes.compareTo(b.changes);
      return changes != 0 ? changes : a.departure.compareTo(b.departure);
    });
  // Keep useful alternatives, rather than six variations of the same first bus.
  final departures = <String>{};
  return journeys
      .where(
        (j) => departures.add(
          '${j.legs.first.run.id}:${j.legs.first.board.stop}:${j.legs.last.alight.stop}',
        ),
      )
      .take(limit)
      .toList();
}
