import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../api/weather/weather_client.dart';

/// WMO conditions used by the illustration, independent of the temperature.
enum CampusWeatherKind {
  clear,
  partlyCloudy,
  overcast,
  fog,
  drizzle,
  rain,
  snow,
  thunderstorm;

  static CampusWeatherKind? fromCode(int code) => switch (code) {
    0 => clear,
    1 || 2 => partlyCloudy,
    3 => overcast,
    45 || 48 => fog,
    51 || 53 || 55 || 56 || 57 => drizzle,
    61 || 63 || 65 || 66 || 67 || 80 || 81 || 82 => rain,
    71 || 73 || 75 || 77 || 85 || 86 => snow,
    95 || 96 || 99 => thunderstorm,
    _ => null,
  };

  String get description => switch (this) {
    clear => 'Clear',
    partlyCloudy => 'Partly cloudy',
    overcast => 'Overcast',
    fog => 'Foggy',
    drizzle => 'Drizzle',
    rain => 'Rain',
    snow => 'Snow',
    thunderstorm => 'Thunderstorms',
  };

  double get cloudCover => switch (this) {
    clear => 0,
    partlyCloudy => .35,
    fog => .7,
    _ => 1,
  };
}

@immutable
class CampusWeatherReading {
  const CampusWeatherReading({
    required this.temperature,
    required this.kind,
    required this.observedAt,
  });

  final int temperature;
  final CampusWeatherKind? kind;

  // Open-Meteo returns a local Cape Town wall-clock time (without an offset).
  final DateTime observedAt;

  factory CampusWeatherReading.fromJson(Map<String, dynamic> json) {
    final current = json['current'] as Map<String, dynamic>;
    return CampusWeatherReading(
      temperature: (current['temperature_2m'] as num).round(),
      kind: CampusWeatherKind.fromCode(
        (current['weather_code'] as num).toInt(),
      ),
      observedAt: DateTime.parse(current['time'] as String),
    );
  }
}

/// One request feeds both the temperature and mountain scene. No location access.
class CampusWeatherController extends ChangeNotifier {
  CampusWeatherController({http.Client? client})
    : _client = WeatherClient(client: client);

  final WeatherClient _client;
  static const _refreshInterval = Duration(minutes: 15);
  Timer? _timer;
  DateTime? _receivedAt;
  CampusWeatherReading? reading;
  bool failed = false;
  bool busy = false;
  bool _disposed = false;

  void start() {
    if (_disposed || _timer != null) return;

    final remaining = _timeUntilRefresh;
    final delay = remaining > Duration.zero && remaining < _refreshInterval
        ? remaining
        : _refreshInterval;
    _timer = Timer(delay, () {
      _timer = Timer.periodic(_refreshInterval, (_) => refresh());
      unawaited(refresh());
    });
    if (remaining <= Duration.zero) unawaited(refresh());
  }

  void pause() {
    _timer?.cancel();
    _timer = null;
  }

  Duration get _timeUntilRefresh {
    final receivedAt = _receivedAt;
    if (receivedAt == null) return Duration.zero;

    return _refreshInterval - DateTime.now().difference(receivedAt);
  }

  void refreshIfNeeded() {
    if (_timeUntilRefresh <= Duration.zero) unawaited(refresh());
  }

  Future<void> refresh() async {
    if (busy || _disposed) return;

    busy = true;
    notifyListeners();
    try {
      final forecast = await _client.upperCampusForecast();
      final next = CampusWeatherReading.fromJson(forecast);
      if (_disposed) return;
      reading = next;
      _receivedAt = DateTime.now();
      failed = false;
    } catch (_) {
      if (_disposed) return;
      failed = true;
      // A short outage should not replace the last known scene with sunshine.
      if (_receivedAt == null ||
          DateTime.now().difference(_receivedAt!) >= const Duration(hours: 1)) {
        reading = null;
      }
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    pause();
    _client.close();
    super.dispose();
  }
}
