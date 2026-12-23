import '../../app/campus_store.dart';
import '../../core/campus_clock.dart' show campusMonths;
import '../../data/live/public_holidays.dart';
import '../../data/portal/student_models.dart' show clockTime;
import '../../data/shuttles/shuttle_advice.dart';
import '../../data/shuttles/shuttle_departures.dart';
import '../../data/shuttles/shuttle_editions.dart';
import '../../data/shuttles/shuttle_rounds.dart';
import '../../data/shuttles/shuttle_stops.dart';
import '../../data/shuttles/shuttle_timetable.dart';

/// The student's own stops, most recent first, as [shuttleStopId] values.
const _stopsKey = 'jammieStops';

/// How far ahead to look for the next day with a published departure.
const _daysAhead = 7;

/// One published time at one stop of a trip.
class JammieCall {
  const JammieCall(this.stopId, this.at);

  final String stopId;
  final DateTime at;

  String get name => shuttleStopName(stopId);

  String get time => clockTime(at);
}

/// A published trip, seen from the stop where the student gets on.
///
/// Times are SAST wall-clock values from UCT's timetable. They never describe
/// where a bus actually is.
class JammieTrip {
  JammieTrip._(this.routes, this.departure, this._round, this._end);

  /// With the timetable that counts on the day of the trip: UCT's sheet, or one
  /// of its PDFs when [fromPdf].
  ShuttleRoute get route => routes.first;

  /// Usually one. UCT prints some trips in the timetables of two.
  final List<ShuttleRoute> routes;
  final ShuttleDeparture departure;
  final ShuttleRound _round;
  final RoundEnd _end;

  /// "5", or "1/5".
  String get numbers => shuttleNumbers(routes);

  bool get fromPdf => route.isPdf;

  DateTime get at => departure.at;

  String get time => departure.time;

  String get stopId => shuttleStopId(departure.stop);

  /// Every timed stop on this trip, in order, including those before [stopId].
  late final List<JammieCall> calls = [
    for (final call in _round.calls) JammieCall(call.stopId, _at(call.minute)),
  ];

  /// Where the student's stop is in [calls].
  late final int boardIndex = _round.calls.indexWhere(
    (call) => call.column == departure.column,
  );

  DateTime _at(int minute) =>
      at.add(Duration(minutes: minute - _round.calls[boardIndex].minute));

  List<JammieCall> get onward => calls.sublist(boardIndex + 1);

  /// The timed stop this bus is for. On its way back it can pass stops where it
  /// has already been, and nobody gets on here for those. Null without a timed
  /// stop after this one.
  late final JammieCall? arrival = () {
    final passed = {stopId};
    JammieCall? last;
    for (final call in onward) {
      if (passed.add(call.stopId)) last = call;
    }
    return last ?? onward.lastOrNull;
  }();

  /// The published stops between this one and [arrival].
  List<JammieCall> get via =>
      arrival == null ? const [] : onward.sublist(0, onward.indexOf(arrival!));

  /// Where the bus goes on to after the last of [calls], see [RoundEnd]. UCT
  /// gives no time for it. Empty when it doesn't say, and when that is where
  /// the student gets on, or a stop on the way.
  late final Set<String> goesOnTo = () {
    final here = {stopId, ...shuttleStopsBeside(stopId)};
    return _end.stopIds.any(here.contains) ||
            onward.any((call) => call.stopId == stopId) ||
            onward.any((call) => _end.stopIds.contains(call.stopId))
        ? const <String>{}
        : _end.stopIds;
  }();

  /// The next round that starts at [goesOnTo]. Its stop is null when that is
  /// one of several.
  ({String? stopId, DateTime at})? get nextRound =>
      switch (goesOnTo.isEmpty ? null : _end.next) {
        final next? => (stopId: next.stopId, at: _at(next.minute)),
        null => null,
      };

  /// Where the bus goes from here, "Upper Campus North" or "Upper Campus". Null
  /// when UCT's timetable does not say, which is common for return legs.
  String? get destination => arrival?.name ?? shuttlePlaceName(goesOnTo);

  /// Whether UCT says when it is at [destination].
  bool get arrivalTimed => arrival != null;

  /// This trip is in the timetable of [other] too, with the same times.
  bool _isAlso(JammieTrip other) =>
      calls.length > 1 &&
      calls.length == other.calls.length &&
      boardIndex == other.boardIndex &&
      calls.indexed.every(
        (call) =>
            call.$2.stopId == other.calls[call.$1].stopId &&
            call.$2.at == other.calls[call.$1].at,
      );

  JammieTrip _with(JammieTrip other) => JammieTrip._(
    [...routes, ...other.routes],
    departure,
    _round,
    _end.and(other._end),
  );
}

/// Every stop a route's timetable lists, once each, in published order.
List<String> jammieStopsOn(ShuttleRoute route) =>
    {for (final label in shuttleBoardingStops(route)) shuttleStopId(label)}
        .toList();

/// All departures from [stopId] on one route and day, earliest first.
///
/// Timetables also time the bus where it finishes, and that is no departure.
/// [shuttleRoundEnd] knows which are.
List<JammieTrip> jammieTrips(
  ShuttleRoute route,
  String stopId,
  DateTime day, {
  bool? holiday,
  String? tableGid,
}) {
  route = route.on(day);
  final rounds = tableGid == null
      ? shuttleRoundsOn(route, day, holiday: holiday)
      : [
          for (final table in route.tabs)
            if (table.gid == tableGid) ...shuttleRounds(table),
        ];
  JammieTrip? trip(ShuttleDeparture departure) {
    final round = rounds.firstWhere(
      (round) =>
          identical(round.section, departure.section) &&
          round.calls.any(
            (call) =>
                call.column == departure.column &&
                clockTime(
                      shuttleDay(day).add(Duration(minutes: call.minute)),
                    ) ==
                    departure.time,
          ),
    );
    final end = shuttleRoundEnd(route, rounds, round);
    return round.calls.last.column == departure.column && !end.leaves
        ? null
        : JammieTrip._([route], departure, round, end);
  }

  return [
    for (final label in shuttleBoardingStops(route))
      if (shuttleStopId(label) == stopId)
        for (final departure in shuttleDepartures(
          route: route,
          stop: label,
          day: day,
          holiday: holiday,
          tableGid: tableGid,
        ))
          ?trip(departure),
  ]..sort(_byTime);
}

/// Every departure from [stopId] on [day] that UCT's published dates cover,
/// earliest first. One that two timetables have is in it once.
///
/// The board, the day page, Today and the home-screen widget all start here, so
/// they cannot disagree about which services run.
///
/// [published] is what government lists, see [jammieHolidays].
List<JammieTrip> jammieDay(
  List<ShuttleRoute> routes,
  String stopId,
  DateTime day, {
  PublicHolidays? published,
}) {
  final holiday = jammieHoliday(day, published);
  final trips = <JammieTrip>[];
  for (final trip in [
    for (final route in routes)
      if (jammieRunsInPeriod(route, day))
        ...jammieTrips(route, stopId, day, holiday: holiday),
  ]..sort(_byTime)) {
    final same = trips.indexWhere(trip._isAlso);
    same < 0 ? trips.add(trip) : trips[same] = trips[same]._with(trip);
  }
  return trips;
}

/// Routes from [stopId] whose timetable says nothing about public holidays, when
/// [day] is one. "Monday – Friday" does not settle whether a bus runs on a
/// Friday that is Christmas, nor "Saturday & Sunday" on a Saturday that is the
/// Day of Goodwill, when UCT writes "Weekend & Public Holiday" for others.
List<ShuttleRoute> jammieUnlisted(
  List<ShuttleRoute> routes,
  String stopId,
  DateTime day, {
  PublicHolidays? published,
  bool? holiday,
}) => [
  if (holiday ?? jammieHoliday(day, published))
    for (final route in routes.map((route) => route.on(day)))
      if (route.covers(day) &&
          jammieStopsOn(route).contains(stopId) &&
          !route.tabs.any(
            (table) => timetableRunsOn(table.label, day, holiday: true),
          ))
        route,
];

/// Whether Jammies run their public holiday times on [day]: every yearly
/// holiday, and with [published] also a day declared once, such as an election.
bool jammieHoliday(DateTime day, [PublicHolidays? published]) =>
    published?[day] != null || isShuttleHoliday(day);

/// Government's list, from the last copy Ridge has of it. An old copy will do:
/// a day that was declared a holiday stays one. Only reads what is there; open
/// the feed where the answer is shown, as `JammieAdviceScope` does.
PublicHolidays? jammieHolidays(CampusStore store) =>
    store.live.feed(publicHolidays).value.valueOrNull;

/// Trips from one stop that head the same way.
typedef JammieDirection = ({String? destination, List<JammieTrip> trips});

/// Splits trips by where they go, for stops with buses both ways. A trip that
/// passes another's last stop on its way further is the same direction, so a
/// longer evening route is never hidden from someone going part of the way.
List<JammieDirection> jammieDirections(List<JammieTrip> trips) {
  final groups = <List<JammieTrip>>[];
  bool passes(JammieTrip trip, String? name) =>
      trip.destination == name || trip.onward.any((call) => call.name == name);
  // "Upper Campus" is the way to either end of it.
  String? place(JammieTrip a, JammieTrip b) =>
      a.arrivalTimed && b.arrivalTimed ||
          a.goesOnTo.isEmpty && b.goesOnTo.isEmpty
      ? null
      : shuttlePlaceName({..._to(a), ..._to(b)});
  for (final trip in trips) {
    final same = groups
        .where(
          (group) => group.any(
            (other) =>
                passes(other, trip.destination) ||
                passes(trip, other.destination) ||
                place(other, trip) != null,
          ),
        )
        .toList();
    groups
      ..removeWhere(same.contains)
      ..add([for (final group in same) ...group, trip]);
  }
  return [
    for (final group in groups..sort((a, b) => _byTime(a.first, b.first)))
      (
        destination:
            group
                .map((trip) => trip.destination)
                .where((name) => group.every((trip) => passes(trip, name)))
                .firstOrNull ??
            shuttlePlaceName({for (final trip in group) ..._to(trip)}) ??
            group.first.destination,
        trips: group..sort(_byTime),
      ),
  ];
}

/// The stops that [JammieTrip.destination] can be.
Set<String> _to(JammieTrip trip) => switch (trip.arrival) {
  final arrival? => {arrival.stopId},
  null => trip.goesOnTo,
};

int _byTime(JammieTrip a, JammieTrip b) {
  final time = a.at.compareTo(b.at);
  return time != 0 ? time : byShuttleNumber(a.route.number, b.route.number);
}

/// See [ShuttleEditions.covers].
bool jammieRunsInPeriod(ShuttleRoute route, DateTime day) => route.covers(day);

/// See [ShuttleEditions.datesOn].
ShuttleServicePeriod? jammieSheetDates(ShuttleRoute route, DateTime day) =>
    route.datesOn(day);

/// UCT's timetables for [day] that Ridge has no times from. Nobody can tell
/// from here which stops they have, so they concern everyone.
List<JammieSheet> jammieUnread(
  List<ShuttleRoute> routes,
  List<JammieSheet> sheets,
  DateTime day,
) => [
  for (final sheet in sheets)
    if (sheet.dates.contains(day) && !_hasTimes(routes, sheet.numbers, day))
      sheet,
];

/// Whether a timetable for [day] has all of the route [numbers].
bool _hasTimes(List<ShuttleRoute> routes, Set<String> numbers, DateTime day) =>
    routes.any(
      (route) =>
          route.covers(day) &&
          jammieNumbers(route.on(day).number.replaceAll(' ', ''))
              .containsAll(numbers),
    );

/// "14 to 20 December", or "21 December to 10 January".
String jammieDateRange(ShuttleServicePeriod dates) {
  final (start, end) = (dates.start, dates.end);
  String month(DateTime day) => campusMonths[day.month - 1];
  return start.month == end.month && start.year == end.year
      ? '${start.day} to ${end.day} ${month(end)}'
      : '${start.day} ${month(start)} to ${end.day} ${month(end)}';
}

/// True from the moment [shuttleFreshness] calls the timetable saved or
/// offline rather than updated.
///
/// A PDF is for the dates printed on it, however long ago it was read.
bool jammieTimesStale(ShuttleRoute route, DateTime now) {
  if (route.isPdf) return false;
  final checked = route.checkedAt;
  // checkedAt is an instant; now is a SAST wall-clock value.
  return checked == null ||
      now.subtract(const Duration(hours: 2)).difference(checked.toUtc()) >=
          const Duration(days: 1);
}

/// What leaves a stop next.
class JammieBoard {
  const JammieBoard({
    required this.stopId,
    required this.day,
    required this.today,
    required this.holiday,
    required this.trips,
    required this.ranToday,
    required this.servedToday,
    required this.outOfPeriod,
    this.unlisted = const [],
    this.unlistedToday = const [],
  });

  final String stopId;

  /// Today, or the next day with a published departure when none is left.
  final DateTime day;
  final bool today;

  /// Whether [trips] are public holiday times.
  final bool holiday;

  /// Still to come on [day], earliest first. Empty when nothing is published
  /// for the next week.
  final List<JammieTrip> trips;

  /// Whether anything was published from here today, even if it has gone.
  final bool ranToday;

  /// Whether Ridge has today's timetable of a route that stops here.
  final bool servedToday;

  /// Routes that stop here but whose published dates do not cover [day]. Their
  /// times are never in [trips].
  final List<ShuttleRoute> outOfPeriod;

  /// See [jammieUnlisted]. For [day], and for today when that is another day:
  /// then the times skip today without anybody knowing that no bus runs.
  final List<ShuttleRoute> unlisted, unlistedToday;

  String get stop => shuttleStopName(stopId);

  /// Whether a bus still leaves from here today.
  bool get leaving => today && trips.isNotEmpty;

  /// The next bus today from the other stop at the same place, when none leaves
  /// from here any more. [of] gives the board of a stop. See
  /// [shuttleStopsBeside].
  ///
  /// It goes somewhere for certain: nobody should walk over for a time that UCT
  /// has nothing after.
  JammieTrip? beside(JammieBoard Function(String stopId) of) => leaving
      ? null
      : shuttleStopsBeside(stopId)
            .map(of)
            .where((other) => other.today)
            .expand((other) => other.trips)
            .where((trip) => trip.destination != null)
            .firstOrNull;
}

JammieBoard jammieBoard(
  List<ShuttleRoute> routes,
  String stopId,
  DateTime now, {
  PublicHolidays? published,
}) {
  final serving = [
    for (final route in routes)
      if (jammieStopsOn(route).contains(stopId)) route,
  ];
  final minute = shuttleMinute(now);
  final today = shuttleDay(now);
  var ranToday = false;
  JammieBoard board(DateTime day, List<JammieTrip> trips) => JammieBoard(
    stopId: stopId,
    day: day,
    today: day == today,
    holiday: jammieHoliday(day, published),
    unlisted: jammieUnlisted(serving, stopId, day, published: published),
    unlistedToday: jammieUnlisted(serving, stopId, today, published: published),
    trips: trips,
    ranToday: ranToday,
    servedToday: serving.any((route) => route.covers(today)),
    outOfPeriod: [
      for (final route in serving)
        if (!route.covers(day) &&
            // 13 and 14 can have a sheet each and one PDF together.
            !_hasTimes(
              routes,
              jammieNumbers(route.number.replaceAll(' ', '')),
              day,
            ))
          route,
    ],
  );

  for (var ahead = 0; ahead <= _daysAhead; ahead++) {
    final day = today.add(Duration(days: ahead));
    final all = jammieDay(serving, stopId, day, published: published);
    if (ahead == 0) ranToday = all.isNotEmpty;
    final trips = all.where((trip) => !trip.at.isBefore(minute)).toList();
    if (trips.isNotEmpty) return board(day, trips);
  }
  return board(today, const []);
}

/// What there is to say about the student's stop, see [JammieLook].
enum JammieStanding {
  /// Ridge has no timetable at all, as for a visitor in the term.
  noTimes,

  /// The student has not said where they get on.
  noStop,

  /// Buses still leave from here today.
  leaving,

  /// The last one of today has gone.
  gone,

  /// UCT has today's times, and none are from here. On a public holiday see
  /// [JammieLook.unsaid] first.
  none,

  /// UCT has today's times for a route in a PDF that Ridge could not read, and
  /// nothing else is known from here. Never say that no bus runs. See
  /// [JammieLook.unread].
  onlyPdf,

  /// Every timetable for this stop is for other dates.
  otherDates,
}

/// The student's stop at a glance, for a tile, a pin or a picture.
///
/// All times are the ones UCT published. They never say where a bus is.
class JammieLook {
  const JammieLook._(
    this.standing, {
    this.board,
    this.beside,
    this.unread = const [],
  });

  final JammieStanding standing;

  /// Null for [JammieStanding.noTimes] and [JammieStanding.noStop].
  final JammieBoard? board;

  /// The next bus today from the other stop at the same place, its
  /// [JammieTrip.stopId], when none leaves from here any more. Null otherwise,
  /// so always when the standing is [JammieStanding.leaving].
  final JammieTrip? beside;

  /// UCT's PDFs for today that these times leave out, whatever the standing.
  final List<JammieSheet> unread;

  /// "Tugwell"
  String? get stop => board?.stop;

  /// The next ones, soonest first, all on [day]. That is today when the
  /// standing is [JammieStanding.leaving], and otherwise the next day with
  /// buses. Empty when there are none in the coming week.
  ///
  /// Each has its [JammieTrip.route], [JammieTrip.destination] (null when the
  /// timetable does not say), [JammieTrip.time] and [JammieTrip.fromPdf].
  /// Minutes are `jammieMinutes(trip.at, now)`, with zero for "due now".
  List<JammieTrip> get trips => board?.trips ?? const [];

  DateTime? get day => board?.day;

  /// Whether [trips] are public holiday times.
  bool get holiday => board?.holiday ?? false;

  /// The routes from here of which UCT does not say whether they run today, a
  /// public holiday. Unless this is empty, "none from here today" and "the last
  /// one has gone" are more than anybody knows.
  List<ShuttleRoute> get unsaid => board?.unlistedToday ?? const [];
}

/// Quick enough to call every minute, and asks nobody.
JammieLook jammieLook(CampusStore store, DateTime now) {
  final sheets =
      store.live.feed(jammieAdvice).value.valueOrNull?.sheets ??
      store.jammieSheets;
  final today = shuttleDay(now);
  final unread = jammieUnread(store.routes, sheets, today);
  if (store.routes.every((route) => jammieStopsOn(route).isEmpty)) {
    return JammieLook._(
      unread.isEmpty ? JammieStanding.noTimes : JammieStanding.onlyPdf,
      unread: unread,
    );
  }
  final stopId = jammieStop(store);
  if (stopId == null) {
    return JammieLook._(JammieStanding.noStop, unread: unread);
  }

  final published = jammieHolidays(store);
  JammieBoard of(String stopId) =>
      jammieBoard(store.routes, stopId, now, published: published);
  final board = of(stopId);
  final standing = board.leaving
      ? JammieStanding.leaving
      : board.ranToday
      ? JammieStanding.gone
      : unread.isNotEmpty
      ? JammieStanding.onlyPdf
      : board.servedToday
      ? JammieStanding.none
      : JammieStanding.otherDates;
  return JammieLook._(
    standing,
    board: board,
    beside: board.beside(of),
    unread: unread,
  );
}

/// The next published departure from the student's stop.
class NextJammie {
  const NextJammie({
    required this.trip,
    required this.today,
    required this.stale,
    required this.outOfPeriod,
  });

  final JammieTrip trip;

  /// False when today's last bus has gone and this is the next service day.
  final bool today;

  /// The timetable was last checked a day or more ago, or never.
  final bool stale;

  /// Other routes from this stop that are left out because their published
  /// dates do not cover the day. The departure here is always within its dates.
  final List<ShuttleRoute> outOfPeriod;

  ShuttleRoute get route => trip.route;

  String get stop => shuttleStopName(trip.stopId);

  DateTime get at => trip.at;

  /// Whole minutes until the published time. Zero means it is due now.
  int minutesFrom(DateTime now) => jammieMinutes(at, now);
}

int jammieMinutes(DateTime at, DateTime now) =>
    (at.difference(now).inSeconds / 60).ceil().clamp(0, 1 << 31).toInt();

/// Null when the student has no stop yet, or nothing is published from it in
/// the coming week. Synchronous and cheap enough to call every minute.
NextJammie? nextJammieFor(CampusStore store, DateTime now) {
  final stopId = jammieStop(store);
  if (stopId == null) return null;

  final board = jammieBoard(
    store.routes,
    stopId,
    now,
    published: jammieHolidays(store),
  );
  final trip = board.trips.firstOrNull;
  if (trip == null) return null;

  return NextJammie(
    trip: trip,
    today: board.today,
    stale: jammieTimesStale(trip.route, now),
    outOfPeriod: board.outOfPeriod,
  );
}

/// The stop the student catches the Jammie from. One stop, shared by the
/// board, the routes, the planner and Today.
String? jammieStop(CampusStore store) => recentJammieStops(store).firstOrNull;

/// The student's stops that still appear in a timetable, most recent first.
List<String> recentJammieStops(CampusStore store) {
  final routes = store.routes;
  final served = {for (final route in routes) ...jammieStopsOn(route)};
  final chosen = store.preferences.getStringList(_stopsKey);
  final favorites = store.favorites;
  final candidates =
      chosen ??
      [
        // Remembered by earlier versions of Ridge, before there was one stop.
        for (final saved in [true, false])
          for (final route in routes)
            if (favorites.contains(route.favoriteId) == saved)
              ?store.boardingStop(route.id),
        ?store.preferences.getString('journeyOriginStop'),
      ];
  return {
    for (final stop in candidates.map(shuttleStopId))
      if (served.contains(stop)) stop,
  }.toList();
}

Future<void> setJammieStop(CampusStore store, String stopId) async {
  final recent = [
    stopId,
    ...recentJammieStops(store).where((stop) => stop != stopId),
  ].take(4).toList();
  await store.preferences.setStringList(_stopsKey, recent);
  // Keeps each route's own memory in step, and tells listeners.
  for (final route in store.routes) {
    final label = shuttleBoardingStops(route)
        .where((label) => shuttleStopId(label) == stopId)
        .firstOrNull;
    if (label != null) await store.setBoardingStop(route.id, label);
  }
}

/// Where the student would board [route]: their stop when it is on the route,
/// then the last one used on it. Null when they have never chosen one there.
String? jammieStopOn(CampusStore store, ShuttleRoute route) {
  final stops = jammieStopsOn(route);
  return [
    ?jammieStop(store),
    if (store.boardingStop(route.id) case final label?) shuttleStopId(label),
  ].where(stops.contains).firstOrNull;
}

/// A stop that a bus reaches: the trip, where to get off, and when it is there.
/// UCT does not give a time for all of them. [stopId] is one of the two when it
/// does not say which, and then [name] is that of both.
typedef JammieReach = ({
  JammieTrip trip,
  String stopId,
  String name,
  DateTime? at,
});

/// Where buses from [stopId] still go on the day of [from], soonest first.
List<JammieReach> jammieReach(
  List<ShuttleRoute> routes,
  String stopId,
  DateTime from, {
  bool? holiday,
}) {
  final timed = <String, JammieReach>{}, untimed = <String, JammieReach>{};
  for (final route in routes) {
    if (!jammieRunsInPeriod(route, from)) continue;
    for (final trip in jammieTrips(
      route,
      stopId,
      shuttleDay(from),
      holiday: holiday,
    )) {
      if (trip.at.isBefore(shuttleMinute(from))) continue;
      for (final call in trip.onward) {
        final known = timed[call.stopId];
        if (call.stopId != stopId &&
            (known == null || call.at.isBefore(known.at!))) {
          timed[call.stopId] = (
            trip: trip,
            stopId: call.stopId,
            name: call.name,
            at: call.at,
          );
        }
      }
      if (shuttlePlaceName(trip.goesOnTo) case final name?) {
        final known = untimed[name];
        if (known == null || trip.at.isBefore(known.trip.at)) {
          untimed[name] = (
            trip: trip,
            stopId: trip.nextRound?.stopId ?? trip.goesOnTo.first,
            name: name,
            at: null,
          );
        }
      }
    }
  }
  final reach = {for (final stop in timed.values) stop.name: stop};
  for (final MapEntry(key: name, value: stop) in untimed.entries) {
    // Both ends together say less than one of them.
    final known = stop.trip.goesOnTo.length > 1
        ? stop.trip.goesOnTo
              .map(shuttleStopName)
              .map((end) => reach[end] ?? untimed[end])
              .nonNulls
              .firstOrNull
        : reach[name];
    if (known == null ||
        stop.trip.goesOnTo.length == 1 &&
            stop.trip.at.isBefore(known.trip.at)) {
      reach[name] = stop;
    }
  }
  return reach.values.toList()
    ..sort((a, b) => (a.at ?? a.trip.at).compareTo(b.at ?? b.trip.at));
}
