import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/data/campus/campus_weather.dart';

/// Three days as Open-Meteo sends them for one place. [rain] is the amount in
/// millimetres that falls in the hour beginning then, by hours from the
/// midnight before [now], with a [chance] in percent and the code [wet] if it
/// is not to follow from the amount.
Map<String, Object?> forecastReply(
  DateTime now, {
  double low = 14,
  double high = 24,
  int code = 1,
  int wind = 18,
  Map<int, double> rain = const {},
  int chance = 90,
  int? wet,
  String sunset = '19:57',
}) {
  String local(DateTime time) => time.toIso8601String().substring(0, 16);
  final day = DateTime.utc(now.year, now.month, now.day);
  final hours = [for (var i = 0; i < 72; i++) day.add(Duration(hours: i))];
  double warmth(double hour) {
    // Coldest at five, warmest at two.
    final up = (hour - 5) % 24;
    final share = up <= 9 ? up / 9 : 1 - (up - 9) / 15;
    return low + (high - low) * (1 - math.cos(math.pi * share)) / 2;
  }

  // They write down what fell at the end of the hour.
  double fell(int i) => rain[i - 1] ?? 0;
  int sky(int i) => switch (fell(i)) {
    0 => code,
    _ when wet != null => wet,
    < .5 => 51,
    < 1.3 => 55,
    _ => 61,
  };
  return {
    'current': {
      'temperature_2m': warmth(now.hour + now.minute / 60),
      'weather_code': sky(now.hour + 1),
      'time': local(now.subtract(Duration(minutes: now.minute % 15))),
    },
    'hourly': {
      'time': [for (final hour in hours) local(hour)],
      'temperature_2m': [
        for (final hour in hours) warmth(hour.hour.toDouble()),
      ],
      'precipitation': [for (var i = 0; i < 72; i++) fell(i)],
      'precipitation_probability': [
        for (var i = 0; i < 72; i++) fell(i) > 0 ? chance : 3,
      ],
      'weather_code': [for (var i = 0; i < 72; i++) sky(i)],
      'wind_speed_10m': [for (var i = 0; i < 72; i++) wind],
    },
    'daily': {
      'sunset': [
        for (var i = 0; i < 3; i++)
          '${local(day.add(Duration(days: i))).substring(0, 11)}$sunset',
      ],
    },
  };
}

/// Answers for as many places as it is asked about. [reply] gets the campus.
MockClient forecastClient(Map<String, Object?> Function(Campus campus) reply) =>
    MockClient((request) async => forecastAnswer(request, reply));

http.Response forecastAnswer(
  http.Request request,
  Map<String, Object?> Function(Campus campus) reply,
) {
  final asked = campusesIn(request);
  return http.Response(
    jsonEncode(
      asked.length == 1 ? reply(asked.single) : asked.map(reply).toList(),
    ),
    200,
  );
}

List<Campus> campusesIn(http.Request request) {
  final query = request.url.queryParameters;
  final south = query['latitude']!.split(','),
      east = query['longitude']!.split(',');
  return [
    for (var i = 0; i < south.length; i++)
      Campus.values.singleWhere(
        (campus) =>
            '${campus.latitude}' == south[i] &&
            '${campus.longitude}' == east[i],
      ),
  ];
}
