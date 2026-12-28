import 'package:flutter/foundation.dart';

import '../shuttles/shuttle_departures.dart' show shuttleBoardingStops;
import '../shuttles/shuttle_journeys.dart';
import '../shuttles/shuttle_places.dart';
import '../shuttles/shuttle_timetable.dart';

/// How long before the start Ridge plans to be there. It is no rule of UCT's:
/// only enough time to find the room and the desk without running.
const examAir = Duration(minutes: 30);

/// How to be at an exam in good time, from one place. Every time is campus
/// time. The buses are published times, and the walks are estimates: Ridge
/// knows the straight line, and people go round buildings.
@immutable
class ExamWay {
  const ExamWay({
    required this.from,
    required this.leave,
    required this.arrive,
    required this.aim,
    required this.walk,
    this.journey,
    this.earlier,
  });

  final JourneyPlace from;

  /// On the five minutes, and never later than it has to be.
  final DateTime leave;
  final DateTime arrive;

  /// When it is good to be there: [examAir] before the start.
  final DateTime aim;

  /// Minutes on foot, all of them.
  final int walk;

  /// Null when it is a walk.
  final ShuttleJourney? journey;

  /// The bus before that one, in case it does not come.
  final ShuttleJourney? earlier;

  /// Whether [aim] is kept. False when the day is further on than that.
  bool get isInTime => !arrive.isAfter(aim);

  /// Whether the bus goes from [from] itself, so that [leave] is when to stand
  /// there.
  bool get isFromStop =>
      from.stopId != null && journey?.legs.first.board.stop == from.stopId;

  /// Whole minutes on foot for a straight line of [metres].
  static int walkMinutes(double metres) => (metres * 1.4 / 70).ceil();

  /// Further than this nobody is sent on foot when a Jammie goes.
  static const _walkable = 30;

  /// To stand at the stop before the published time.
  static const _early = Duration(minutes: 5);

  /// The last good moment to leave [from] for an exam that starts at [start].
  /// When that has gone, the way that is there first from [now] on. Null when
  /// Ridge knows none: a place that is on no map, or no published bus.
  static ExamWay? plan({
    required DateTime start,
    required DateTime now,
    required JourneyPlace from,
    required ShuttlePoint venue,
    required List<JourneyStop> stops,
    required List<ShuttleRoute> routes,
    bool? holiday,
  }) {
    final aim = start.subtract(examAir);
    final point =
        from.point ??
        stops.where((stop) => stop.id == from.stopId).firstOrNull?.point;
    final onFoot = point == null ? null : walkMinutes(point.distanceTo(venue));
    if (onFoot != null && onFoot <= _walkable) {
      final last = _onFives(aim.subtract(Duration(minutes: onFoot)));
      final leave = last.isBefore(now) ? _minute(now) : last;
      return ExamWay(
        from: from,
        leave: leave,
        arrive: leave.add(Duration(minutes: onFoot)),
        aim: aim,
        walk: onFoot,
      );
    }

    final origins = nearbyJourneyStops(from, stops, maxDistance: _toStop);
    final destinations = nearbyJourneyStops(
      JourneyPlace(id: 'venue', name: '', detail: '', point: venue),
      stops,
      maxDistance: _toStop,
    )..removeWhere((stop, _) => origins.containsKey(stop));
    List<_Bus> buses(List<ShuttleRoute> routes, DateTime after) => [
      for (final journey in planShuttleJourneys(
        routes: routes,
        origins: origins.keys.toSet(),
        destinations: destinations.keys.toSet(),
        after: after,
        holiday: holiday,
        limit: 1 << 20,
      ))
        // Without a listed arrival nobody can say when it is there.
        if (journey.legs.last.alight case final off?)
          _bus(
            from: from,
            aim: aim,
            now: now,
            journey: journey,
            toStop: walkMinutes(origins[journey.legs.first.board.stop]!),
            arrive: off.at,
            fromStop: walkMinutes(destinations[off.stop]!),
          ),
    ];

    final midnight = DateTime.utc(start.year, start.month, start.day);
    // One route after the other, so that nobody has to change.
    final direct = [
      for (final route in routes)
        if (_goes(route, origins.keys, destinations.keys))
          ...buses([route], midnight),
    ];
    if (_best(direct, now) case final best?) return best;

    // All of them together are a lot of work, so only for the hours before.
    final earliest = aim.subtract(_longest);
    final changing = buses(
      routes,
      earliest.isAfter(midnight) ? earliest : midnight,
    );
    if (_best(changing, now) case final best?) return best;

    final next =
        [...direct, ...changing].where((bus) => bus.canBeReached(now)).toList()
          ..sort((a, b) => a.way.arrive.compareTo(b.way.arrive));
    final first = next.firstOrNull?.way;
    return first != null && first.arrive.isBefore(start.add(_tooLate))
        ? first
        : null;
  }

  static bool _goes(
    ShuttleRoute route,
    Iterable<String> from,
    Iterable<String> to,
  ) {
    final stops = {
      for (final stop in shuttleBoardingStops(route)) shuttleStopId(stop),
    };
    return from.any(stops.contains) && to.any(stops.contains);
  }

  static _Bus _bus({
    required JourneyPlace from,
    required DateTime aim,
    required DateTime now,
    required ShuttleJourney journey,
    required int toStop,
    required DateTime arrive,
    required int fromStop,
  }) {
    final latest = _onFives(
      journey.departure.subtract(Duration(minutes: toStop)).subtract(_early),
    );
    return _Bus(
      ExamWay(
        from: from,
        leave: latest.isBefore(now) ? _minute(now) : latest,
        arrive: arrive.add(Duration(minutes: fromStop)),
        aim: aim,
        walk: toStop + fromStop,
        journey: journey,
      ),
      journey.departure,
      toStop,
    );
  }

  /// As late as it can be, and of two that leave together the shorter.
  static ExamWay? _best(List<_Bus> buses, DateTime now) {
    final good =
        buses.where((bus) => bus.way.isInTime && bus.canBeReached(now)).toList()
          ..sort((a, b) {
            final leave = b.departure.compareTo(a.departure);
            return leave != 0 ? leave : a.way.arrive.compareTo(b.way.arrive);
          });
    final best = good.firstOrNull;
    if (best == null) return null;
    final before = good
        .where((bus) => bus.departure.isBefore(best.departure))
        .firstOrNull;
    return best.way._after(before?.way.journey);
  }

  /// No trip of the planner's takes longer.
  static const _longest = Duration(hours: 3);

  /// As far as people walk to a stop, in metres.
  static const _toStop = 800.0;

  /// After that a way there is of no use to anybody.
  static const _tooLate = Duration(hours: 1);

  ExamWay _after(ShuttleJourney? earlier) => ExamWay(
    from: from,
    leave: leave,
    arrive: arrive,
    aim: aim,
    walk: walk,
    journey: journey,
    earlier: earlier,
  );
}

class _Bus {
  const _Bus(this.way, this.departure, this.toStop);

  final ExamWay way;
  final DateTime departure;

  /// Minutes on foot.
  final int toStop;

  /// Whoever leaves now has to reach the stop.
  bool canBeReached(DateTime now) =>
      !departure.subtract(Duration(minutes: toStop)).isBefore(_minute(now));
}

DateTime _minute(DateTime time) =>
    DateTime.utc(time.year, time.month, time.day, time.hour, time.minute);

DateTime _onFives(DateTime time) =>
    _minute(time).subtract(Duration(minutes: time.minute % 5));
