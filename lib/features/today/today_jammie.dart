import '../../app/campus_store.dart';
import '../../core/campus_clock.dart' show campusDays, campusMonths;
import '../../data/campus_info/campus_words.dart' show daysFrom;
import '../../data/shuttles/shuttle_advice.dart';
import '../../data/shuttles/shuttle_departures.dart';
import '../../ui/landscape/jammie_scene.dart';
import '../shuttles/next_jammie.dart';
import '../shuttles/shuttle_components.dart';

/// The student's stop in a few words, and what to paint over them.
///
/// Every time is one that UCT published for that day. None of it says where a
/// bus is.
class JammieToday {
  const JammieToday({
    required this.scene,
    required this.title,
    this.name = 'Jammie',
    this.detail = '',
    this.time,
    this.when = '',
    this.at,
    this.minutes,
  });

  /// Null when there is nothing to say about any bus. In a [vacation] the times
  /// that Ridge could not read are UCT's holiday times.
  static JammieToday? of(
    CampusStore store,
    DateTime now, {
    bool vacation = false,
  }) {
    final look = jammieLook(store, now);
    // A timetable without dates may be about any week, unless it is fresh.
    final trips = [
      for (final trip in look.trips)
        if (!jammieTimesStale(trip.route, now) ||
            jammieSheetDates(trip.route, trip.at) != null)
          trip,
    ];
    final day = shuttleDay(now);
    switch (look.standing) {
      case JammieStanding.noTimes || JammieStanding.noStop
          when store.routes.any((route) => jammieRunsInPeriod(route, day)):
        return const JammieToday(
          scene: JammieStopState.stops,
          title: 'Where do you get on?',
          detail: 'See your next bus here',
        );
      case JammieStanding.noTimes ||
              JammieStanding.noStop ||
              JammieStanding.onlyPdf
          when look.unread.isNotEmpty:
        return _unread(look.unread, vacation);
      case JammieStanding.noTimes || JammieStanding.noStop:
        return null;
      case JammieStanding.leaving when trips.isNotEmpty:
        final minutes = jammieMinutes(trips.first.at, now);
        return _next(
          look,
          trips,
          scene: JammieStopState.coming,
          when: minutes == 0 ? 'now' : 'in ${jammieWait(minutes)}',
          minutes: minutes,
          then: _after(look, trips),
        );
      case _ when trips.isNotEmpty:
        final gone = look.standing == JammieStanding.gone;
        return _next(
          look,
          trips,
          scene: gone ? JammieStopState.empty : JammieStopState.parked,
          when: switch (daysFrom(now, trips.first.at)) {
            1 => 'tomorrow',
            _ => 'on ${campusDays[trips.first.at.weekday - 1]}',
          },
          then: switch (look.standing) {
            // On a public holiday UCT may not have said what else runs.
            JammieStanding.gone when look.unsaid.isNotEmpty =>
              'the last listed one has gone',
            JammieStanding.gone => 'today’s last one has gone',
            JammieStanding.none when look.unsaid.isNotEmpty =>
              'public holiday today',
            JammieStanding.none => 'none from here today',
            _ => '',
          },
        );
      case _ when look.unread.isNotEmpty:
        return _unread(look.unread, vacation);
      default:
        return _none(store, look, day);
    }
  }

  static JammieToday _next(
    JammieLook look,
    List<JammieTrip> trips, {
    required JammieStopState scene,
    required String when,
    required String then,
    int? minutes,
  }) {
    final trip = trips.first;
    return JammieToday(
      scene: scene,
      name: 'Jammie from ${look.stop}',
      time: trip.time,
      title: _to(trip),
      when: when,
      detail:
          _beside(look) ??
          [
            if (trip.destination != null) ?_route(trip),
            if (then.isNotEmpty) then,
          ].join(' · '),
      at: trip.at,
      minutes: minutes,
    );
  }

  /// The other stop at the same place still has one today, and this one has not.
  static String? _beside(JammieLook look) => switch (look.beside) {
    final trip? => 'From ${shuttleStopName(trip.stopId)} today at ${trip.time}',
    null => null,
  };

  /// Without a direction in UCT's table only the route, by its number. Its name
  /// is a place as well, and would be read as where the bus goes.
  static String _to(JammieTrip trip) => switch (trip.destination) {
    final destination? => 'to $destination',
    null => _route(trip) ?? 'Jammie',
  };

  static String? _route(JammieTrip trip) {
    final number = trip.numbers.replaceAll(' ', '');
    return number.isEmpty ? null : 'Route $number';
  }

  /// "then 13:35 and 13:50": the next two that go the same way, or else the
  /// next one that goes another.
  static String _after(JammieLook look, List<JammieTrip> trips) {
    final first = trips.first;
    final later = {
      for (final trip in trips)
        if (trip.at.isAfter(first.at) && _to(trip) == _to(first)) trip.time,
    }.take(2);
    if (later.isNotEmpty) return 'then ${later.join(' and ')}';

    final other = trips.where((trip) => _to(trip) != _to(first)).firstOrNull;
    if (other != null) return 'then ${other.time} ${_to(other)}';
    // Only when no timetable for today is missing.
    return look.unread.isEmpty &&
            look.board!.outOfPeriod.isEmpty &&
            look.board!.unlisted.isEmpty
        ? 'the last one today'
        : '';
  }

  static JammieToday _unread(List<JammieSheet> sheets, bool vacation) {
    final ranges = {for (final sheet in sheets) jammieDateRange(sheet.dates)};
    final where = sheets.length == 1 ? 'in UCT’s PDF' : 'in UCT’s PDFs';
    return JammieToday(
      scene: JammieStopState.parked,
      title: vacation ? 'Holiday times' : 'UCT has new times',
      detail: ranges.length == 1
          ? '${ranges.single}, $where'
          : 'Open them $where',
    );
  }

  /// Why no time is printed for the stop the student has.
  static JammieToday _none(CampusStore store, JammieLook look, DateTime day) {
    final stop = look.board!.stopId;
    final sheets = [
      for (final route in store.routes)
        if (jammieStopsOn(route).contains(stop))
          // The last evening of a timetable counts as well.
          if (!jammieRunsInPeriod(route, day) ||
              !jammieRunsInPeriod(route, day.add(const Duration(days: 7))))
            ?jammieSheetDates(route, day),
    ]..sort((a, b) => a.end.compareTo(b.end));
    String date(DateTime day) => '${day.day} ${campusMonths[day.month - 1]}';
    final (title, detail) = switch (sheets.lastOrNull) {
      null => ('No times this week', 'From ${shuttleStopName(stop)}'),
      final sheet when sheet.start.isAfter(day) => (
        'No times yet',
        'They start on ${date(sheet.start)}',
      ),
      final sheet => (
        'No times now',
        'The timetable ${sheet.end.isBefore(day) ? 'ended' : 'ends'} '
            'on ${date(sheet.end)}',
      ),
    };
    return JammieToday(
      scene: JammieStopState.parked,
      title: title,
      detail: _beside(look) ?? detail,
    );
  }

  final JammieStopState scene;

  /// "Jammie from Tugwell"
  final String name;

  /// "to Upper Campus", or what there is to say without a bus.
  final String title;
  final String detail;

  /// The published time of the next one: "13:20".
  final String? time;

  /// After the time: "in 12 min", "now", "tomorrow", "on Monday".
  final String when;
  final DateTime? at;

  /// Whole minutes until then. Null unless it is today.
  final int? minutes;

  String get spoken => [
    if (time != null) '$time $when, $title' else title,
    if (detail.isNotEmpty) detail,
  ].join('. ');
}
