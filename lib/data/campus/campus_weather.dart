import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/weather/weather_client.dart';
import '../freshness.dart';
import '../portal/student_models.dart' show uctTime;
import 'campus.dart';

export 'campus.dart';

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

  /// A sky without clouds is sunny by day and clear at night.
  String describe({required bool light}) => switch (this) {
    clear => light ? 'Sunny' : 'Clear',
    partlyCloudy => 'Partly cloudy',
    overcast => 'Cloudy',
    fog => 'Foggy',
    drizzle => 'Drizzle',
    rain => 'Rain',
    snow => 'Snow',
    thunderstorm => 'Thunderstorms',
  };

  /// Something falls from the sky.
  bool get isWet => switch (this) {
    drizzle || rain || snow || thunderstorm => true,
    _ => false,
  };

  double get cloudCover => switch (this) {
    clear => 0,
    partlyCloudy => .35,
    fog => .7,
    _ => 1,
  };
}

/// Wind in km/h that is worth a warning on the open steps of Upper Campus: a
/// strong breeze, 6 on the Beaufort scale.
const strongWind = 39;

/// How wet an hour will be, in the only steps the forecast is good for.
enum HourRain { dry, little, rain }

/// The forecast for one hour. [time] is its beginning, in campus time.
@immutable
class CampusHour {
  const CampusHour({
    required this.time,
    required this.temperature,
    this.kind,
    this.rain = HourRain.dry,
    this.wind,
    this.mostlyClear = false,
    this.millimetres,
  });

  /// Rain counts when it is more likely than not, and half a millimetre in the
  /// hour separates "Rain likely" from "Maybe a little rain". At the airport
  /// four in five of the first kind had rain, and every second one of the
  /// others (May to December 2026).
  ///
  /// The chance itself is never shown. "90 %" came true in 85 of 100 hours in
  /// winter, and only in 51 in spring.
  factory CampusHour.forecast({
    required DateTime time,
    required double temperature,
    CampusWeatherKind? kind,
    double? millimetres,
    num? chance,
    int? wind,
    bool mostlyClear = false,
  }) {
    final showers = kind?.isWet ?? false;
    final likely = showers && (chance ?? 100) >= 50;
    final much = millimetres == null
        ? kind != CampusWeatherKind.drizzle
        : millimetres >= .5;
    return CampusHour(
      time: time,
      temperature: temperature,
      wind: wind,
      mostlyClear: mostlyClear,
      millimetres: likely ? millimetres : null,
      // A shower that will probably not come is a cloud.
      kind: showers && !likely ? CampusWeatherKind.overcast : kind,
      rain: !likely
          ? HourRain.dry
          : much || kind == CampusWeatherKind.thunderstorm
          ? HourRain.rain
          : HourRain.little,
    );
  }

  final DateTime time;
  final double temperature;

  /// Null when the forecast does not say.
  final CampusWeatherKind? kind;
  final HourRain rain;

  /// In km/h. Null when the forecast does not say.
  final int? wind;

  /// Only a cloud or two in a [CampusWeatherKind.partlyCloudy] sky.
  final bool mostlyClear;

  /// How much falls, when it is likely that something does. For the picture
  /// only: nobody can plan by a millimetre of a forecast.
  final double? millimetres;
}

@immutable
class CampusWeatherReading {
  const CampusWeatherReading({
    required this.temperature,
    required this.kind,
    required this.observedAt,
    this.hours = const [],
    this.sunsets = const [],
  });

  final int temperature;
  final CampusWeatherKind? kind;

  /// Campus time, like everything that `ClockScope.now` is compared with.
  final DateTime observedAt;

  /// The hours of today and tomorrow as they were forecast, those behind us
  /// too. Pages use [ahead]. Empty when the reply had none.
  final List<CampusHour> hours;
  final List<DateTime> sunsets;

  /// The coldest and the warmest hour of the campus day of [now]. Null when not
  /// all of its hours are here.
  ({int low, int high})? range(DateTime now) {
    final day = [
      for (final CampusHour(:time, :temperature) in hours)
        if (time.day == now.day && time.month == now.month) temperature,
    ];
    return day.length < 24
        ? null
        : (
            low: day.reduce(math.min).round(),
            high: day.reduce(math.max).round(),
          );
  }

  DateTime? sunsetAfter(DateTime now) =>
      sunsets.where((time) => time.isAfter(now)).firstOrNull;

  /// The same forecast, opened again at [now]: what it said about this hour.
  /// Null when it did not reach that far.
  CampusWeatherReading? openedAt(DateTime now) {
    final hour = ahead(now, count: 1).firstOrNull;
    return hour == null || hour.time.isAfter(now)
        ? null
        : CampusWeatherReading(
            temperature: hour.temperature.round(),
            kind: hour.kind,
            observedAt: observedAt,
            hours: hours,
            sunsets: sunsets,
          );
  }

  /// The next [count] hours at the campus time [now], from the one that is
  /// running. Empty once this reading is too old to plan a day by.
  List<CampusHour> ahead(DateTime now, {int count = 12}) =>
      isOld(observedAt, now, GoodFor.today)
      ? const []
      : hours
            .where(
              (hour) => hour.time.add(const Duration(hours: 1)).isAfter(now),
            )
            .take(count)
            .toList();

  factory CampusWeatherReading.fromJson(Map<String, dynamic> json) {
    final current = json['current'] as Map<String, dynamic>;
    final at = _campusTime(current['time'])!;
    final hours = _hours(json['hourly']);
    final kind = CampusWeatherKind.fromCode(
      (current['weather_code'] as num).toInt(),
    );
    final hour = hours.where((hour) => !hour.time.isAfter(at)).lastOrNull;
    return CampusWeatherReading(
      temperature: (current['temperature_2m'] as num).round(),
      // No rain over the mountain while the hour under it is called dry.
      kind: switch (hour?.kind) {
        final dry? when (kind?.isWet ?? false) && !dry.isWet => dry,
        _ => kind,
      },
      observedAt: at,
      hours: hours,
      sunsets: _sunsets(json['daily']),
    );
  }

  /// Open-Meteo sends what the clocks in Cape Town show, without an offset.
  /// Read as they stand, they mean the same on a phone in another timezone.
  static DateTime? _campusTime(Object? time) =>
      time is String ? DateTime.tryParse('${time}Z') : null;

  /// Without a forecast that makes sense there is still the weather now.
  static List<CampusHour> _hours(Object? hourly) {
    if (hourly is! Map || hourly['time'] is! List) return const [];

    final times = hourly['time'] as List;
    num? value(String name, int index) {
      final values = hourly[name];
      final value = values is List && index < values.length
          ? values[index]
          : null;
      return value is num && value.isFinite ? value : null;
    }

    // Rain, its chance and the code tell what falls in the hour before their
    // time. An hour finds its own rain at its end.
    return [
      for (var i = 0; i < times.length; i++)
        if ((_campusTime(times[i]), value('temperature_2m', i)) case (
          final time?,
          final temperature?,
        ))
          CampusHour.forecast(
            time: time,
            temperature: temperature.toDouble(),
            millimetres: value('precipitation', i + 1)?.toDouble(),
            chance: value('precipitation_probability', i + 1),
            kind: switch (value('weather_code', i + 1)) {
              final code? => CampusWeatherKind.fromCode(code.toInt()),
              null => null,
            },
            wind: value('wind_speed_10m', i)?.round(),
            mostlyClear: value('weather_code', i + 1) == 1,
          ),
    ]..sort((a, b) => a.time.compareTo(b.time));
  }

  static List<DateTime> _sunsets(Object? daily) => [
    if (daily is Map && daily['sunset'] is List)
      for (final time in daily['sunset'] as List) ?_campusTime(time),
  ];
}

/// The weather on the campus the student chose: for the mountain, the header and
/// the tile on Today. It never asks where the phone is.
class CampusWeatherController extends ChangeNotifier {
  CampusWeatherController({http.Client? client, this._preferences})
    : _client = WeatherClient(client: client);

  static const _key = 'weatherCampus';

  /// The forecast changes every six hours, and all phones on the campus Wi-Fi
  /// share one limit of questions.
  static const _refreshInterval = Duration(minutes: 30);

  final WeatherClient _client;
  final SharedPreferences? _preferences;
  late Campus _campus =
      Campus.values.asNameMap()[_preferences?.getString(_key)] ?? Campus.upper;
  Timer? _timer;
  bool _disposed = false;

  // All of it by campus. An answer that comes late lands with its own campus,
  // and never under the name of another.
  final _readings = <Campus, CampusWeatherReading>{};
  final _receivedAt = <Campus, DateTime>{};
  final _troubles = <Campus, Object>{};
  final _asking = <Campus>{};

  Campus get campus => _campus;
  CampusWeatherReading? get reading => _readings[_campus];

  @visibleForTesting
  set reading(CampusWeatherReading value) => _readings[_campus] = value;

  /// What went wrong the last time, until there is an answer again.
  Object? get trouble => _troubles[_campus];
  bool get failed => trouble != null;
  bool get busy => _asking.contains(_campus);

  /// The last answer for any campus, for the list to choose from.
  CampusWeatherReading? readingAt(Campus campus) => _readings[campus];

  /// Whether the tile has its place: some campus had its hours. It then stays,
  /// so that who chose a campus without them can choose again.
  bool get known => _readings.values.any((reading) => reading.hours.isNotEmpty);

  void choose(Campus campus) {
    if (campus == _campus || _disposed) return;

    _campus = campus;
    unawaited(_preferences?.setString(_key, campus.name));
    notifyListeners();
    refreshIfNeeded();
  }

  void start() {
    if (_disposed || _timer != null) return;

    final remaining = _timeUntilRefresh(_campus);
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

  Duration _timeUntilRefresh(Campus campus) {
    final receivedAt = _receivedAt[campus];
    if (receivedAt == null) return Duration.zero;

    return _refreshInterval - DateTime.now().difference(receivedAt);
  }

  void refreshIfNeeded() {
    if (_timeUntilRefresh(_campus) <= Duration.zero) unawaited(refresh());
  }

  Future<void> refresh() => _ask([_campus]);

  /// Every campus without a recent answer, in one request. The list to choose
  /// from shows them, and a choice then changes the page at once.
  Future<void> refreshAll() => _ask([
    for (final campus in Campus.values)
      if (_timeUntilRefresh(campus) <= Duration.zero) campus,
  ]);

  Future<void> _ask(List<Campus> wanted) async {
    final campuses = [
      for (final campus in wanted)
        if (!_asking.contains(campus)) campus,
    ];
    if (campuses.isEmpty || _disposed) return;

    _asking.addAll(campuses);
    notifyListeners();
    try {
      final forecasts = await _client.forecasts([
        for (final campus in campuses)
          (latitude: campus.latitude, longitude: campus.longitude),
      ]);
      final next = forecasts.map(CampusWeatherReading.fromJson).toList();
      if (_disposed) return;
      for (final (i, campus) in campuses.indexed) {
        _readings[campus] = next[i];
        _receivedAt[campus] = DateTime.now();
        _troubles.remove(campus);
      }
    } catch (error) {
      if (_disposed) return;
      for (final campus in campuses) {
        _troubles[campus] = error;
        _keep(campus);
      }
    } finally {
      _asking.removeAll(campuses);
      if (!_disposed) notifyListeners();
    }
  }

  /// A short outage does not replace the last known scene with sunshine. After
  /// an hour the last forecast is asked what it said about now.
  void _keep(Campus campus) {
    final receivedAt = _receivedAt[campus];
    if (receivedAt != null &&
        DateTime.now().difference(receivedAt) < const Duration(hours: 1)) {
      return;
    }

    final again = _readings[campus]?.openedAt(uctTime(DateTime.now()));
    if (again == null) {
      _readings.remove(campus);
    } else {
      _readings[campus] = again;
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
