import '../../../data/shuttles/shuttle_journeys.dart';

String walkingUrl(ShuttlePoint from, ShuttlePoint to) =>
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'origin': from.coordinates,
      'destination': to.coordinates,
      'travelmode': 'walking',
    }).toString();

String directDistance(double meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(1)} km';
