import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/campus/campus_weather.dart';
import '../../data/campus_info/campus_words.dart' show daysFrom;
import '../../data/portal/student_models.dart' show clockTime;
import '../../theme/ridge_theme.dart';
import '../../ui/campus_weather.dart' show isLight, skyWords;
import '../../ui/landscape/celestial.dart';
import '../../ui/landscape/weather_sky.dart';
import '../../ui/ridge_components.dart';
import 'today_forecast.dart';

/// A stretch of the coming hours from one sunrise or sunset to the next.
@immutable
class DayPart {
  const DayPart({
    required this.title,
    required this.hours,
    required this.winds,
    required this.light,
    this.begins,
  });

  final String title;
  final List<CampusHour> hours;

  /// What is new about the wind in each of them.
  final List<String?> winds;

  /// Whether the sun is up.
  final bool light;

  /// The sunrise or the sunset it begins with. Null when that is over.
  final DateTime? begins;
}

/// Splits [hours] where the sun rises and sets, without the first, which is
/// running. A night keeps the name of its evening until the morning.
List<DayPart> dayParts(
  List<CampusHour> hours,
  DateTime now, {
  List<DateTime> sunsets = const [],
}) {
  final parts = <DayPart>[];
  final winds = windChanges(hours);
  var from = 1;
  for (var i = 2; i <= hours.length; i++) {
    final light = isLight(hours[from].time);
    if (i < hours.length && isLight(hours[i].time) == light) continue;

    final first = hours[from].time;
    // The hours after midnight belong to the evening before.
    final evening = !light && first.hour < 12
        ? first.subtract(const Duration(days: 1))
        : first;
    final begins =
        (light
            ? null
            : sunsets
                  .where((time) => daysFrom(evening, time) == 0)
                  .firstOrNull) ??
        _sunTime(evening, light: light);
    parts.add(
      DayPart(
        title: switch ((light, daysFrom(now, evening))) {
          (true, 0) => 'Today',
          (true, _) => 'Tomorrow',
          (false, < 0) => 'Early morning',
          (false, 0) => 'Tonight',
          (false, _) => 'Tomorrow night',
        },
        hours: hours.sublist(from, i),
        winds: winds.sublist(from, i),
        light: light,
        begins: begins.isAfter(now) ? begins : null,
      ),
    );
    from = i;
  }
  return parts;
}

DateTime _sunTime(DateTime day, {required bool light}) {
  final sun = capeTownSun(day);
  return DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).add(Duration(minutes: ((light ? sun.rise : sun.set) * 60).round()));
}

/// One stretch of the day: its sky as the picture, and its hours below on the
/// plain card, where they are easy to read.
class DayPartCard extends StatelessWidget {
  const DayPartCard(this.part, {super.key});

  final DayPart part;

  static const _lane = 40.0;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final first = part.hours.first;
    final scene = SkyScene(
      first,
      // The middle of the hour says more about it than its beginning.
      first.time.add(const Duration(minutes: 30)),
      Theme.of(context).brightness,
    );
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Positioned.fill(
                child: WeatherSky(scene: scene, lane: _lane),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, _lane, 16, 12),
                child: SkyInk(
                  scene.ink,
                  builder: (context, ink) => SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: RidgeSpace.m,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            part.title,
                            style: type.heading.copyWith(color: ink),
                          ),
                        ),
                        if (part.begins case final begins?)
                          Text(
                            '${part.light ? 'Sunrise' : 'Sunset'} '
                            '${clockTime(begins)}',
                            style: type.label.copyWith(color: ink),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          HourRows(part),
        ],
      ),
    );
  }
}

/// Time, weather and warmth of each hour, in three straight columns.
class HourRows extends StatelessWidget {
  const HourRows(this.part, {super.key});

  final DayPart part;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: Column(
      children: [
        for (final (i, hour) in part.hours.indexed) ...[
          if (i > 0) Divider(height: 1, thickness: 1, color: context.rc.line),
          _HourRow(hour, wind: part.winds[i]),
        ],
      ],
    ),
  );
}

class _HourRow extends StatelessWidget {
  const _HourRow(this.hour, {required this.wind});

  final CampusHour hour;

  /// What the wind does from this hour on. Null while it stays as it was.
  final String? wind;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final scaler = MediaQuery.textScalerOf(context);
    final words = Text(
      [?rainWords(hour) ?? skyWords(hour.kind, hour.time), ?wind].join(', '),
      style: type.label,
    );
    // Large text leaves no room for them between the other columns.
    final below = scaler.scale(1) > 1.4;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: scaler.scale(54),
                  child: Text(
                    clockTime(hour.time),
                    style: type.figure(17, tabular: true),
                  ),
                ),
                WeatherIcon(hour, size: 26),
                const SizedBox(width: RidgeSpace.m),
                Expanded(child: below ? const SizedBox.shrink() : words),
                const SizedBox(width: RidgeSpace.m),
                Text(
                  '${hour.temperature.round()}°',
                  semanticsLabel: '${hour.temperature.round()} degrees',
                  style: type.figure(20, tabular: true),
                ),
              ],
            ),
            if (below) words,
          ],
        ),
      ),
    );
  }
}

/// The weather of [hour] in the colour of what one sees: the sun warm, the
/// night and the rain blue, clouds grey.
class WeatherIcon extends StatelessWidget {
  const WeatherIcon(this.hour, {super.key, required this.size});

  final CampusHour hour;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final light = isLight(hour.time);
    return Icon(
      weatherIcon(hour.kind, hour.time),
      size: size,
      color: switch (hour.kind) {
        CampusWeatherKind.clear ||
        CampusWeatherKind.partlyCloudy => light ? c.amber : c.atlantic,
        CampusWeatherKind.drizzle ||
        CampusWeatherKind.rain ||
        CampusWeatherKind.snow ||
        CampusWeatherKind.thunderstorm => c.atlantic,
        _ => c.ink3,
      },
    );
  }
}

IconData weatherIcon(CampusWeatherKind? kind, DateTime time) {
  final light = isLight(time);
  return switch (kind) {
    CampusWeatherKind.clear =>
      light ? PhosphorIconsDuotone.sun : PhosphorIconsDuotone.moonStars,
    CampusWeatherKind.partlyCloudy =>
      light ? PhosphorIconsDuotone.cloudSun : PhosphorIconsDuotone.cloudMoon,
    CampusWeatherKind.fog => PhosphorIconsDuotone.cloudFog,
    CampusWeatherKind.drizzle ||
    CampusWeatherKind.rain => PhosphorIconsDuotone.cloudRain,
    CampusWeatherKind.snow => PhosphorIconsDuotone.cloudSnow,
    CampusWeatherKind.thunderstorm => PhosphorIconsDuotone.cloudLightning,
    CampusWeatherKind.overcast || null => PhosphorIconsDuotone.cloud,
  };
}
