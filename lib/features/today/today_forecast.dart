import 'dart:math' as math;

import '../../data/campus/campus_weather.dart';
import '../../data/portal/student_models.dart' show clockTime;

/// The one thing about the next hours that a student would change a plan for:
/// rain, then strong wind, then how warm it gets. [hours] start with the one
/// that is running and are never empty.
String forecastWords(List<CampusHour> hours) {
  if (_rainWords(hours) case final words?) return words;

  final first = hours.first;
  final wind = hours.reduce((a, b) => (b.wind ?? 0) > (a.wind ?? 0) ? b : a);
  if ((wind.wind ?? 0) >= strongWind) {
    return wind == first
        ? 'Strong wind, about ${windSpeed(wind.wind!)}'
        : 'Strong wind around ${_at(wind, first)}, '
              'about ${windSpeed(wind.wind!)}';
  }

  final warm = hours.reduce((a, b) => b.temperature > a.temperature ? b : a);
  final cold = hours.reduce((a, b) => b.temperature < a.temperature ? b : a);
  final warmth = warm.temperature - first.temperature >= 1.5
      // It may get warmer still after the last of these hours.
      ? warm == hours.last
            ? 'warming to ${warm.temperature.round()}° by ${_at(warm, first)}'
            : 'up to ${warm.temperature.round()}° at ${_at(warm, first)}'
      : first.temperature - cold.temperature >= 1.5
      ? 'down to ${cold.temperature.round()}° by ${_at(cold, first)}'
      : 'staying about ${first.temperature.round()}°';
  // Without a word about the sky, nobody knows that it stays dry.
  return hours.every((hour) => hour.kind == null)
      ? '${warmth[0].toUpperCase()}${warmth.substring(1)}'
      : 'Dry, $warmth';
}

/// Says "likely" also of the hour that is running. Nobody on campus has
/// reported that rain, it is the forecast for this hour.
String? _rainWords(List<CampusHour> hours) {
  final most = hours.any((hour) => hour.rain == HourRain.rain)
      ? HourRain.rain
      : HourRain.little;
  final from = hours.indexWhere((hour) => hour.rain == most);
  if (from < 0) return null;

  final words = rainWords(hours[from])!;
  bool isDry(CampusHour hour) => hour.rain == HourRain.dry;
  if (from == 0) {
    final dry = hours.where(isDry).firstOrNull;
    return dry == null
        ? '$words until after ${_at(hours.last, hours.first)}'
        : '$words until about ${_at(dry, hours.first)}';
  }
  final at = _at(hours[from], hours.first);
  final passes = from + 1 < hours.length && isDry(hours[from + 1]);
  return '$words ${passes ? 'around' : 'from about'} $at';
}

/// The coldest and the warmest of today, or of tomorrow once the day is over.
({String day, int low, int high})? rangeAhead(
  CampusWeatherReading reading,
  DateTime now,
) {
  final over = now.hour >= 20;
  final range = reading.range(over ? now.add(const Duration(days: 1)) : now);
  return range == null
      ? null
      : (day: over ? 'tomorrow' : 'today', low: range.low, high: range.high);
}

/// The wind of these hours in one short answer. Null when nobody says.
String? windWords(List<CampusHour> hours) {
  final winds = [for (final hour in hours) ?hour.wind];
  if (winds.isEmpty) return null;

  final least = _rounded(winds.reduce(math.min));
  final most = winds.reduce(math.max);
  return _rounded(most) - least < 10
      ? 'About ${windSpeed(most)}'
      : '$least to ${windSpeed(most)}';
}

/// What falls in this hour. Null when it stays dry.
String? rainWords(CampusHour hour) => switch (hour.rain) {
  HourRain.dry => null,
  HourRain.little => 'Maybe a little rain',
  HourRain.rain => switch (hour.kind) {
    CampusWeatherKind.thunderstorm => 'Thunderstorms likely',
    CampusWeatherKind.snow => 'Snow likely',
    _ => 'Rain likely',
  },
};

/// For each hour what is new about the wind: that it turns strong, gets clearly
/// stronger still, or is over. Null while nothing changes. The first hour is
/// the one that is running, so it has nothing new.
List<String?> windChanges(List<CampusHour> hours) {
  final changes = <String?>[];
  // As strong as it was when last named. Null while it is not strong.
  int? named;
  for (final hour in hours) {
    final wind = hour.wind;
    String? change;
    if (wind != null) {
      if (named == null && wind >= strongWind) {
        change = 'strong wind';
        named = wind;
      } else if (named != null && wind >= named + 10) {
        change = 'stronger wind';
        named = wind;
      } else if (named != null && wind < strongWind - 5) {
        // A little below the limit, or it would end and begin again and again.
        change = 'less wind';
        named = null;
      }
    }
    changes.add(changes.isEmpty ? null : change);
  }
  return changes;
}

/// The forecast misses the wind by some 10 km/h, so no single ones.
int _rounded(int wind) => (wind / 5).round() * 5;

String windSpeed(int wind) => '${_rounded(wind)} km/h';

/// [words] for the eye alone: no line ends inside "45 km/h".
String unbroken(String words) => words.replaceAll(' km/h', '\u00A0km/\u2060h');

/// The small hours still belong to the night that follows [first].
String _at(CampusHour hour, CampusHour first) =>
    clockTime(hour.time) +
    (hour.time.day != first.time.day && hour.time.hour >= 6 ? ' tomorrow' : '');
