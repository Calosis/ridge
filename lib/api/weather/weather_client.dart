import 'dart:convert';

import 'package:http/http.dart' as http;

import '../transport/public_http_client.dart';

/// Open-Meteo, whose terms ask to be named, with a link, where its forecast is
/// shown. Free without a key for an app without advertisements or payment.
///
/// It chooses the weather model itself. For Cape Town that is the 9 km model of
/// ECMWF, the one that Yr uses here too. Against the reports of the airport
/// from May to December 2026, no other single model was better by an amount
/// that anybody would notice.
class WeatherClient {
  WeatherClient({http.Client? client})
    : _http = PublicHttpClient(client: client);

  final PublicHttpClient _http;

  /// One forecast for each of [places], in the same order, with one request.
  Future<List<Map<String, dynamic>>> forecasts(
    List<({double latitude, double longitude})> places,
  ) async {
    final bytes = await _http.get(
      Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': [for (final place in places) place.latitude].join(','),
        'longitude': [for (final place in places) place.longitude].join(','),
        'current': 'temperature_2m,weather_code',
        'hourly':
            'temperature_2m,precipitation,precipitation_probability,'
            'weather_code,wind_speed_10m',
        'daily': 'sunset',
        // The next 24 hours, also late in the evening.
        'forecast_days': '3',
        'timezone': 'Africa/Johannesburg',
      }),
      timeout: const Duration(seconds: 10),
      unavailableMessage: 'No answer about the weather',
    );
    // A list for several places, and the forecast itself for one.
    final reply = jsonDecode(utf8.decode(bytes));
    final found = (reply is List ? reply : [reply])
        .cast<Map<String, dynamic>>();
    if (found.length != places.length) {
      throw const FormatException('Not a forecast for every place');
    }
    return found;
  }

  void close() => _http.close();
}
