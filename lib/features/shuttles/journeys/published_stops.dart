import '../../../data/campus/uct_content.dart';
import '../../../data/live/official_pages.dart';
import '../../../data/portal/student_models.dart' show plainText;
import '../../../data/shuttles/shuttle_departures.dart' show shuttleStopName;
import '../../../data/shuttles/shuttle_journeys.dart';
import '../../../data/shuttles/shuttle_timetable.dart';
import '../next_jammie.dart';

/// Where UCT Mobile's own map puts the Jammie stops. Empty when UCT publishes
/// no such map category; then nobody knows where a stop is, and nothing may
/// say what is near one.
///
/// With [routes] a stop also gets the id its timetable uses, where the map
/// writes the name out and the timetable shortens it.
List<JourneyStop> publishedStops(
  UctContent content, {
  List<ShuttleRoute> routes = const [],
}) {
  final known = {
    for (final route in routes)
      for (final id in jammieStopsOn(route)) _plain(shuttleStopName(id)): id,
  };
  final stops = <String, JourneyStop>{};
  for (final map in content.maps) {
    for (final category in map.categories) {
      // A live category shows where the buses are, not the stops.
      if (category.live ||
          !_jammie.hasMatch(category.name) && !_jammie.hasMatch(map.name)) {
        continue;
      }
      for (final position in category.positionIds.map(
        (id) => content.positions[id],
      )) {
        if (position == null || !position.mapped || position.name.isEmpty) {
          continue;
        }
        final id = known[_plain(position.name)] ?? shuttleStopId(position.name);
        // Notes are HTML in UCT's directory.
        final note = plainText(position.note);
        stops[id] ??= JourneyStop(
          id: id,
          name: position.name,
          point: ShuttlePoint(position.latitude!, position.longitude!),
          sourceUrl: OfficialPage.uctMobile.address,
          locationNote: note.isEmpty ? null : note,
        );
      }
    }
  }
  return stops.values.toList();
}

final _jammie = RegExp('shuttle|jammie', caseSensitive: false);

String _plain(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
