import '../../../app/campus_store.dart';
import '../../../data/campus/uct_content_models.dart' show CampusPosition;
import '../../../data/exams/exam_day.dart';
import '../../../data/exams/exam_way.dart';
import '../../../data/personal/personal_models.dart';
import '../../../data/shuttles/shuttle_departures.dart' show shuttleStopName;
import '../../../data/shuttles/shuttle_journeys.dart';
import '../../../data/shuttles/shuttle_places.dart';
import '../../campus/campus_explorer.dart';
import '../../shuttles/journeys/published_stops.dart';
import '../../shuttles/next_jammie.dart';

/// The exam day that Home shows now, from what is saved on the phone. [now] is
/// campus time.
ExamDay? examDayNear(CampusStore store, DateTime now) => ExamDay.near(
  now,
  exams: store.studentPortal.examEvents,
  own: _own(store, DateTime.utc(now.year, now.month, now.day), 2),
);

/// Everything the student writes on [day], a campus date.
ExamDay? examDayOn(CampusStore store, DateTime day, DateTime now) => ExamDay.on(
  day,
  now,
  exams: store.studentPortal.examEvents,
  own: _own(store, day, 1),
);

Iterable<PersonalOccurrence> _own(CampusStore store, DateTime day, int days) {
  final midnight = campusInstant(day);
  return store.personal.between(midnight, midnight.add(Duration(days: days)));
}

/// Where a venue is on UCT's map. For "Sports Centre Hall 2" and "Kramer LT 3"
/// that is the building, whose name has to be there exactly.
CampusPosition? examBuilding(CampusExplorer map, String venue) =>
    map.matchVenue(venue) ??
    switch (venue.replaceFirst(_partOfBuilding, '')) {
      final building when building != venue => map.matchVenue(building),
      _ => null,
    };

final _partOfBuilding = RegExp(
  r',?\s+(?:(?:hall|venue|lab|lt|lecture theatre)\s+)?(?:\d+[a-z]?|[a-z]\d?)$',
  caseSensitive: false,
);

/// Every stop in the timetables, with its place where UCT's map has it.
List<JourneyStop> examStops(CampusStore store) => journeyStops(
  store.routes,
  mapped: publishedStops(store.content, routes: store.routes),
);

/// What Ridge can say about getting to an exam.
class ExamTrip {
  const ExamTrip._({this.from, this.located = false, this.way});

  /// The place the student chose, or else the stop where they always get on.
  final JourneyPlace? from;

  /// Whether the venue is on UCT's map. Without it nothing can be worked out.
  final bool located;

  /// Null when no way is known.
  final ExamWay? way;

  static final _last = Expando<_Kept>();

  /// Quick enough for every minute: the plan is made again only when something
  /// it depends on changed, or when the time to leave has gone by.
  static ExamTrip of(CampusStore store, ExamPaper paper, DateTime now) {
    final from = _from(store);
    final venue = paper.hasVenue
        ? examBuilding(CampusExplorer(store.content), paper.info.venue)
        : null;
    if (venue == null) return ExamTrip._(from: from);
    if (from == null) return const ExamTrip._(located: true);

    final day = DateTime.utc(
      paper.start.year,
      paper.start.month,
      paper.start.day,
    );
    final key = (
      paper.start,
      venue,
      from.id,
      from.point?.coordinates,
      store.routes,
      store.content.positions,
      jammieHoliday(day, jammieHolidays(store)),
    );
    final kept = _last[store];
    if (kept != null && kept.key == key) {
      final leave = kept.trip.way?.leave;
      if (leave == null || !now.isAfter(leave)) return kept.trip;
    }
    final trip = ExamTrip._(
      from: from,
      located: true,
      way: paper.begunBy(now)
          ? null
          : ExamWay.plan(
              start: paper.start,
              now: now,
              from: from,
              venue: ShuttlePoint(venue.latitude!, venue.longitude!),
              stops: examStops(store),
              routes: store.routes,
              holiday: key.$7,
            ),
    );
    _last[store] = _Kept(key, trip);
    return trip;
  }

  static JourneyPlace? _from(CampusStore store) {
    if (store.examWatch.start.place case final place?) return place;
    final stop = jammieStop(store);
    return stop == null
        ? null
        : JourneyPlace(
            id: 'stop:$stop',
            name: shuttleStopName(stop),
            detail: 'Jammie stop',
            stopId: stop,
          );
  }
}

class _Kept {
  const _Kept(this.key, this.trip);

  final Object key;
  final ExamTrip trip;
}

/// When the bus times of [way] were read, if that is too long ago to lean on:
/// an instant, or null.
({DateTime? readAt})? oldTimes(ExamWay way, DateTime now) {
  final old = [
    for (final leg in way.journey?.legs ?? const <JourneyLeg>[])
      for (final route in leg.run.routes)
        if (jammieTimesStale(route, now)) route.checkedAt,
  ];
  if (old.isEmpty) return null;
  return (
    readAt: old.contains(null)
        ? null
        : old.nonNulls.reduce((a, b) => a.isBefore(b) ? a : b),
  );
}

/// "Jammie 9A", for the first bus of a trip.
String busName(ShuttleJourney journey) =>
    'Jammie ${journey.legs.first.run.numbers}';
