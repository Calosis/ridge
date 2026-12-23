import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart' show campusDays;
import '../../data/campus/campus_weather.dart';
import '../../data/campus_info/campus_words.dart' show daysFrom;
import '../../data/portal/student_models.dart' show clockTime;
import '../../data/trouble.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_weather.dart' show isLight, skyWords;
import '../../ui/common.dart' show openLink;
import '../../ui/landscape/weather_sky.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'today_forecast.dart';

/// The next day on the chosen campus, hour by hour.
Future<void> showWeather(
  BuildContext context,
  CampusWeatherController weather,
  DateTime now,
) => showRidgeSheet<void>(
  context,
  title: 'Weather',
  builder: (context) => ListenableBuilder(
    listenable: weather,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: CampusName(weather: weather, field: true),
        ),
        const SizedBox(height: RidgeSpace.l),
        switch (weather.reading) {
          final reading? when reading.ahead(now).isNotEmpty => _Hours(
            reading,
            now: now,
          ),
          _ when !weather.busy => RidgeTrouble(
            weather.trouble ?? Trouble.noAnswer,
            what: 'the weather',
            who: 'the weather forecast',
            onRetry: weather.refresh,
            compact: true,
          ),
          _ => const _Waiting(),
        },
      ],
    ),
  ),
);

/// All campuses with their temperature now. The choice counts for the whole
/// page, and Ridge remembers it.
Future<void> chooseCampus(
  BuildContext context,
  CampusWeatherController weather,
) {
  unawaited(weather.refreshAll());
  return showRidgeSheet<void>(
    context,
    title: 'Which campus?',
    builder: (context) => ListenableBuilder(
      listenable: weather,
      builder: (context, _) => RidgeGroup(
        inset: 16,
        children: [
          for (final campus in Campus.values)
            RidgeRow(
              title: campus.title,
              subtitle: campus.place,
              titleLines: 4,
              subtitleLines: 4,
              selected: campus == weather.campus,
              trailing: _Choice(
                weather.readingAt(campus),
                chosen: campus == weather.campus,
              ),
              onTap: () {
                weather.choose(campus);
                Navigator.pop(context);
              },
            ),
        ],
      ),
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice(this.reading, {required this.chosen});

  final CampusWeatherReading? reading;
  final bool chosen;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (reading case CampusWeatherReading(:final temperature))
        Text(
          '$temperature°',
          semanticsLabel: '$temperature degrees',
          style: context.type.figure(20, tabular: true),
        ),
      const SizedBox(width: RidgeSpace.m),
      SizedBox(
        width: 18,
        child: chosen
            ? Icon(PhosphorIconsBold.check, size: 18, color: context.rc.link)
            : null,
      ),
    ],
  );
}

/// The campus on show. A tap opens the list of all of them.
class CampusName extends StatelessWidget {
  const CampusName({super.key, required this.weather, this.field = false});

  final CampusWeatherController weather;

  /// Stands alone, in a frame. Otherwise it is the label of a tile.
  final bool field;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return RidgePress(
      onTap: () => chooseCampus(context, weather),
      label: '${weather.campus.title}. Choose another campus',
      focusRadius: RidgeRadius.control,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
        decoration: field
            ? ShapeDecoration(
                color: c.surface,
                shape: ridgeShape(
                  RidgeRadius.control,
                  side: BorderSide(color: c.line),
                ),
              )
            : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                weather.campus.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.type.label.copyWith(
                  color: field ? c.ink : c.ink2,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(PhosphorIconsBold.caretDown, size: 12, color: c.ink3),
          ],
        ),
      ),
    );
  }
}

class _Hours extends StatelessWidget {
  const _Hours(this.reading, {required this.now});

  final CampusWeatherReading reading;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final hours = reading.ahead(now, count: 24);
    final next = hours.take(13).toList();
    final winds = windChanges(hours);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SkyNow(reading, hours.first, now: now),
        const SizedBox(height: RidgeSpace.l),
        Text(
          unbroken(forecastWords(next)),
          semanticsLabel: forecastWords(next),
          style: context.type.heading,
        ),
        const SizedBox(height: RidgeSpace.m),
        RidgeFacts([
          if (rangeAhead(reading, now) case (
            :final day,
            :final low,
            :final high,
          ))
            RidgeFact(
              label: '${day[0].toUpperCase()}${day.substring(1)}',
              value: '$low° to $high°',
            ),
          if (windWords(next) case final wind?)
            RidgeFact(label: 'Wind', value: wind),
        ]),
        const SizedBox(height: RidgeSpace.m),
        for (final (i, hour) in hours.indexed.skip(1)) ...[
          if (hour.time.hour == 0)
            RidgeSection(
              daysFrom(now, hour.time) == 1
                  ? 'Tomorrow'
                  : campusDays[hour.time.weekday - 1],
            ),
          _HourRow(hour, wind: winds[i]),
        ],
        const SizedBox(height: RidgeSpace.m),
        Text(
          'It’s all a forecast, even the temperature now. Updated '
          '${clockTime(reading.observedAt)}',
          textAlign: TextAlign.center,
          style: context.type.micro.copyWith(color: context.rc.ink3),
        ),
        // Their terms ask for a link wherever the forecast is shown.
        Align(
          child: RidgeButton(
            label: 'Weather by Open-Meteo',
            icon: PhosphorIconsRegular.arrowUpRight,
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: () => openLink(context, 'https://open-meteo.com/'),
          ),
        ),
      ],
    );
  }
}

/// The sky of the tile this sheet opens from, with the weather in a word.
class _SkyNow extends StatelessWidget {
  const _SkyNow(this.reading, this.hour, {required this.now});

  final CampusWeatherReading reading;
  final CampusHour hour;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final scene = SkyScene(hour, now, Theme.of(context).brightness);
    final sky = rainWords(hour) ?? skyWords(hour.kind, now);
    final sunset = reading.sunsetAfter(now);
    return MergeSemantics(
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.card)),
        child: Stack(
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
                      Wrap(
                        spacing: RidgeSpace.m,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${reading.temperature}°',
                            semanticsLabel:
                                'Now ${reading.temperature} degrees',
                            style: context.type.figure(52).copyWith(color: ink),
                          ),
                          if (sky != null)
                            Text(
                              sky,
                              style: context.type.lead.copyWith(color: ink),
                            ),
                        ],
                      ),
                      if (sunset != null)
                        Text(
                          'Sunset ${clockTime(sunset)}',
                          style: context.type.label.copyWith(color: ink),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _lane = 60.0;
}

class _HourRow extends StatelessWidget {
  const _HourRow(this.hour, {required this.wind});

  final CampusHour hour;

  /// What the wind does from this hour on. Null while it stays as it was.
  final String? wind;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final light = isLight(hour.time);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(52),
              child: Text(
                clockTime(hour.time),
                style: context.type.figure(16, tabular: true),
              ),
            ),
            Icon(
              weatherIcon(hour.kind, hour.time),
              size: 26,
              color: light ? c.kelp : c.atlantic,
            ),
            const SizedBox(width: RidgeSpace.m),
            Expanded(
              child: Text(
                [
                  ?rainWords(hour) ?? skyWords(hour.kind, hour.time),
                  ?wind,
                ].join(', '),
                style: context.type.label,
              ),
            ),
            const SizedBox(width: RidgeSpace.m),
            Text(
              '${hour.temperature.round()}°',
              style: context.type.figure(20),
            ),
          ],
        ),
      ),
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => const RidgeSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonBlock(height: 130, radius: RidgeRadius.card),
        SizedBox(height: RidgeSpace.l),
        SkeletonBlock(width: 220, height: 22),
        SizedBox(height: RidgeSpace.l),
        SkeletonBlock(height: 180, radius: RidgeRadius.card),
      ],
    ),
  );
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
