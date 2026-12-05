import 'dart:convert';

import '../campus/uct_content.dart';
import 'shuttle_journeys.dart';

class JourneyPlace {
  const JourneyPlace({
    required this.id,
    required this.name,
    required this.detail,
    this.point,
    this.stopId,
    this.positionId,
  });

  final String id;
  final String name;
  final String detail;
  final ShuttlePoint? point;
  final String? stopId;
  final String? positionId;
}

List<JourneyStop> parseJourneyStops(String source) {
  final data = jsonDecode(source) as Map<String, dynamic>;
  return (data['stops'] as List).map((value) {
    final row = Map<String, dynamic>.from(value as Map);
    final id = shuttleStopId(row['stop'] as String);
    return JourneyStop(
      id: id,
      name: row['name'] as String,
      point: ShuttlePoint(
        (row['latitude'] as num).toDouble(),
        (row['longitude'] as num).toDouble(),
      ),
      sourceUrl: row['source'] as String,
      locationNote: row['note'] as String?,
      landmark: row['landmark'] == true,
    );
  }).toList();
}

List<JourneyPlace> localJourneyPlaces({
  required List<JourneyStop> stops,
  required UctContent content,
  String query = '',
}) {
  final values = [
    for (final stop in stops)
      JourneyPlace(
        id: 'stop:${stop.id}',
        name: stop.name,
        detail: 'Jammie boarding stop',
        stopId: stop.id,
        point: stop.point,
      ),
    for (final place in content.positions.values)
      JourneyPlace(
        id: 'campus:${place.id}',
        name: place.name,
        detail:
            content.maps
                .where((m) => m.positionIds.contains(place.id))
                .firstOrNull
                ?.name ??
            'UCT place',
        point: place.mapped
            ? ShuttlePoint(place.latitude!, place.longitude!)
            : null,
        positionId: place.id,
      ),
  ];
  String normal(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  final terms = normal(query).split(' ').where((s) => s.isNotEmpty).toList();
  final seen = <String>{};
  return values
      .where(
        (p) => terms.every(
          normal('${p.name} ${p.detail} ${p.stopId ?? ''}').contains,
        ),
      )
      .where((p) => seen.add('${normal(p.name)}:${p.point?.coordinates}'))
      .toList()
    ..sort((a, b) {
      int rank(JourneyPlace p) => normal(p.name) == normal(query)
          ? 0
          : normal(p.name).startsWith(normal(query))
          ? 1
          : p.stopId != null
          ? 2
          : 3;
      final order = rank(a).compareTo(rank(b));
      return order != 0 ? order : a.name.compareTo(b.name);
    });
}

Map<String, double> nearbyJourneyStops(
  JourneyPlace place,
  List<JourneyStop> stops, {
  double maxDistance = 1000,
}) {
  if (place.stopId case final stopId?) return {stopId: 0};
  final origin = place.point;
  if (origin == null) return {};

  final distances = <String, double>{};
  for (final stop in stops) {
    final point = stop.point;
    if (point == null) continue;
    final distance = origin.distanceTo(point);
    if (distance <= maxDistance) distances[stop.id] = distance;
  }
  return distances;
}
