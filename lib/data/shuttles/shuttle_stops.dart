import 'shuttle_departures.dart' show shuttleStopName;

/// One id for a stop, however a timetable writes its name.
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
    // Short in UCT's PDFs, and less so in its sheets.
    'GROOTE SCHUUR RES' || 'GROOTE SCHUUR RESIDENCE' => 'GSR',
    _ => value,
  };
}

/// The other stops at the place where [stopId] is, for when no bus calls at
/// this one: UCT moves a route from one end of Upper Campus to the other.
///
/// Only stops that Ridge knows by name to be one place. How near any others are
/// to each other is not for Ridge to guess.
Set<String> shuttleStopsBeside(String? stopId) => {
  for (final place in _places.values)
    if (place.contains(stopId)) ...place.where((id) => id != stopId),
};

const _places = {
  'Upper Campus': {'UC NORTH', 'UC SOUTH'},
};

/// "Upper Campus North", or "Upper Campus" for both of its ends. Null when
/// [stopIds] are not one place.
String? shuttlePlaceName(Set<String> stopIds) => switch (stopIds.length) {
  0 => null,
  1 => shuttleStopName(stopIds.single),
  _ =>
    _places.entries
        .where((place) => place.value.containsAll(stopIds))
        .firstOrNull
        ?.key,
};

/// UCT's stops by their name in its timetables, with the other ways it writes
/// them there. A name that is not here, and not in a timetable Ridge has, may be
/// a new stop or a slip, and Ridge does not guess which.
/// https://uct.ac.za/students/services-transport-parking-uct-shuttle/route-maps-timetables
const _named = {
  'UC NORTH': {'UPPER CAMPUS NORTH', 'NORTH STOP', 'UPPER CAMPUS NORTH STOP'},
  'UC SOUTH': {'UPPER CAMPUS SOUTH', 'SOUTH STOP', 'UPPER CAMPUS SOUTH STOP'},
  'CLAREMONT': <String>{},
  'FHS': {'HEALTH SCIENCES'},
  'FOREST HILL': <String>{},
  'GSR': <String>{},
  'HIDDINGH': {'HIDDINGH HALL'},
  'KRAMER': <String>{},
  'LIESBEECK': <String>{},
  'MOWBRAY': <String>{},
  'OBZ SQUARE': <String>{},
  'ROSCOMMON HOUSE': <String>{},
  'TUGWELL': <String>{},
};

/// The [shuttleStopId] of the stop called [name], or null. [live] are the stops
/// in the timetables that Ridge has.
String? shuttleStopNamed(String name, [Set<String> live = const {}]) {
  final id = shuttleStopId(name);
  if (_named.containsKey(id) || live.contains(id)) return id;
  return _named.entries
      .where((stop) => stop.value.contains(id))
      .firstOrNull
      ?.key;
}

/// The two stops between which a route goes, from what UCT writes above its
/// timetable: "Forest Hill via Mowbray – North Stop". Empty unless that names
/// exactly two stops Ridge knows.
Set<String> shuttleEnds(String title, [Set<String> live = const {}]) {
  final parts = title.split(RegExp(r'\s+[-–—]\s+'));
  final ends = {
    for (final part in parts)
      ?shuttleStopNamed(
        part.replaceFirst(RegExp(r'\s+via\s.*$', caseSensitive: false), ''),
        live,
      ),
  };
  return parts.length == 2 && ends.length == 2 ? ends : const {};
}
