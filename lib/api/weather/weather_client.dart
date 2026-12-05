import 'dart:convert';

import 'package:http/http.dart' as http;

import '../transport/public_http_client.dart';

class WeatherClient {
  WeatherClient({http.Client? client})
    : _http = PublicHttpClient(client: client);

  final PublicHttpClient _http;

  Future<Map<String, dynamic>> upperCampusForecast() async {
    final bytes = await _http.get(
      Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': '-33.9577',
        'longitude': '18.4606',
        'current': 'temperature_2m,weather_code',
        'timezone': 'Africa/Johannesburg',
      }),
      timeout: const Duration(seconds: 10),
      unavailableMessage: 'Weather unavailable',
    );
    return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  }

  void close() => _http.close();
}
