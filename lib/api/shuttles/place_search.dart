import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../data/shuttles/shuttle_journeys.dart';
import '../../data/shuttles/shuttle_places.dart';
import '../transport/public_http_client.dart';

/// Explicit submitted searches only. Campus search works locally; this public
/// Photon client has no student session/cookies and caches results in memory.
class ShuttlePlaceSearch {
  ShuttlePlaceSearch({http.Client? client, Uri? endpoint})
    : _client = PublicHttpClient(client: client),
      _endpoint =
          endpoint ??
          Uri.parse(
            const String.fromEnvironment(
              'RIDGE_PLACE_SEARCH_URL',
              defaultValue: 'https://photon.komoot.io/api/',
            ),
          );

  final PublicHttpClient _client;
  final Uri _endpoint;
  final _cache = <String, List<JourneyPlace>>{};
  final _pending = <String, Future<List<JourneyPlace>>>{};
  DateTime? _lastRequest;

  Future<List<JourneyPlace>> search(String query) {
    final key = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (key.length < 3 || key.length > 160) {
      return Future.error(
        const FormatException(
          'Enter a place name between 3 and 160 characters.',
        ),
      );
    }
    if (_cache.containsKey(key.toLowerCase())) {
      return Future.value(_cache[key.toLowerCase()]);
    }

    return _pending[key.toLowerCase()] ??= _search(key).whenComplete(() {
      _pending.remove(key.toLowerCase());
    });
  }

  Future<List<JourneyPlace>> _search(String query) async {
    if (_endpoint.scheme != 'https') {
      throw const FormatException('Place search needs a secure service.');
    }
    if (_lastRequest != null &&
        DateTime.now().difference(_lastRequest!) < const Duration(seconds: 1)) {
      throw const FormatException(
        'Please wait a moment before searching again.',
      );
    }

    _lastRequest = DateTime.now();
    final bytes = await _client.get(
      _endpoint.replace(
        queryParameters: {
          'q': query,
          'lat': '-33.96',
          'lon': '18.46',
          'limit': '6',
          'lang': 'en',
          'bbox': '18.30,-34.15,18.70,-33.80',
        },
      ),
      headers: const {
        'Accept': 'application/json',
        'User-Agent': 'RidgeUCTCampus/1.0 (Jammie trip planner)',
      },
      timeout: const Duration(seconds: 12),
      maxBytes: 750000,
      unavailableMessage:
          'Place search is unavailable. Try a campus place or shuttle stop.',
    );
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map || data['features'] is! List) {
      throw const FormatException(
        'Place search returned an unreadable response.',
      );
    }

    final result = <JourneyPlace>[];
    for (final feature in data['features']) {
      if (feature is! Map ||
          feature['properties'] is! Map ||
          feature['geometry'] is! Map) {
        continue;
      }
      final properties = feature['properties'] as Map;
      final geometry = feature['geometry'] as Map;
      final coords = geometry['coordinates'];
      if (geometry['type'] != 'Point' ||
          coords is! List ||
          coords.length != 2 ||
          coords.any((n) => n is! num)) {
        continue;
      }
      final lat = (coords[1] as num).toDouble(),
          lon = (coords[0] as num).toDouble();
      if (!lat.isFinite ||
          !lon.isFinite ||
          lat < -34.15 ||
          lat > -33.80 ||
          lon < 18.30 ||
          lon > 18.70) {
        continue;
      }
      String text(dynamic value) => value is String ? value.trim() : '';
      final name = text(properties['name']).isNotEmpty
          ? text(properties['name'])
          : '${text(properties['housenumber'])} ${text(properties['street'])}'
                .trim();
      if (name.isEmpty) continue;
      final detail = [
        text(properties['street']),
        text(properties['district']),
        text(properties['city']),
      ].where((s) => s.isNotEmpty).toSet().join(' · ');
      result.add(
        JourneyPlace(
          id: 'osm:${properties['osm_type']}:${properties['osm_id']}:$lat:$lon',
          name: name,
          detail: detail,
          point: ShuttlePoint(lat, lon),
        ),
      );
    }
    if (_cache.length >= 32) _cache.remove(_cache.keys.first);
    _cache[query.toLowerCase()] = result;
    return result;
  }

  void dispose() => _client.close();
}
