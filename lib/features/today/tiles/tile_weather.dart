import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/campus/campus_weather.dart';
import '../../../data/portal/student_models.dart' show clockTime;
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/weather_sky.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';
import '../today_forecast.dart';
import '../today_weather.dart';
import 'tile_frame.dart';

/// The weather on the campus the student chose: the next hours standing in
/// their own sky, and in words what they mean.
class CampusWeatherTile extends StatelessWidget {
  const CampusWeatherTile({
    super.key,
    required this.weather,
    required this.now,
  });

  final CampusWeatherController weather;
  final DateTime now;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: weather,
    builder: (context, _) {
      final reading = weather.reading;
      final hours = reading?.ahead(now, count: 13) ?? const <CampusHour>[];
      final scaler = MediaQuery.textScalerOf(context);
      final words = hours.isNotEmpty
          ? forecastWords(hours)
          : weather.busy
          ? null
          : 'Couldn’t load the weather';
      // Without a sky to show there is no room kept for one.
      final height = hours.isEmpty && words != null
          ? 0.0
          : SkyHours.heightOf(scaler);
      final detail = hours.isEmpty
          ? words == null
                ? ''
                : 'Tap to try again'
          : [
              if (reading!.sunsetAfter(now) case final sunset?
                  when sunset.difference(now).inMinutes <= 180)
                'Sunset ${clockTime(sunset)}'
              else if (rangeAhead(reading, now) case (
                :final day,
                :final low,
                :final high,
              ))
                '$low° to $high° $day',
              if (hours.first.wind case final wind?
                  when !words!.contains('wind'))
                'Wind about ${windSpeed(wind)}',
            ].join(' · ');
      return Stack(
        children: [
          RidgePress(
            onTap: hours.isNotEmpty
                ? () => showWeather(context, weather, now)
                : words == null
                ? null
                : weather.refresh,
            depth: .985,
            focusRadius: RidgeRadius.card,
            label: [
              'Weather on ${weather.campus.title}',
              if (reading != null) 'Now ${reading.temperature} degrees',
              words ?? 'Loading',
              if (detail.isNotEmpty) detail,
            ].join('. '),
            child: RidgeCard(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: height,
                    child: hours.isEmpty
                        ? ColoredBox(color: context.rc.sunk)
                        : SkyHours(
                            hours: hours,
                            now: now,
                            temperature: reading!.temperature,
                          ),
                  ),
                  Padding(
                    padding: TileFrame.padding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Room for the name, which lies over the tile as a
                        // button of its own.
                        Visibility.maintain(
                          visible: false,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 39),
                            child: RichText(
                              text: TextSpan(
                                text: weather.campus.title,
                                style: context.type.label,
                              ),
                              textScaler: scaler,
                              maxLines: 2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        words == null
                            ? const _Waiting()
                            : TileWords(
                                unbroken(words),
                                detail: unbroken(detail),
                              ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Inside the hairline of the card.
          Positioned(
            left: 1,
            right: 1,
            top: height + 1,
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: CampusName(weather: weather),
                  ),
                ),
                IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: Icon(
                      hours.isEmpty && words != null
                          ? PhosphorIconsRegular.arrowClockwise
                          : PhosphorIconsRegular.caretRight,
                      size: 15,
                      color: context.rc.ink3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// As many of the next hours as there is room for, under the sky of the one
/// that is running. Large text gets fewer of them.
class SkyHours extends StatelessWidget {
  const SkyHours({
    super.key,
    required this.hours,
    required this.now,
    required this.temperature,
  });

  final List<CampusHour> hours;
  final DateTime now;

  /// Of this moment, as in the header of the page.
  final int temperature;

  /// The open sky over the hours.
  static const lane = 48.0;

  static double heightOf(TextScaler scaler) => lane + 44 + scaler.scale(46);

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final scene = SkyScene(hours.first, now, Theme.of(context).brightness);
    return Stack(
      fit: StackFit.expand,
      children: [
        WeatherSky(scene: scene, lane: lane),
        Padding(
          padding: const EdgeInsets.only(top: lane, bottom: 14),
          child: LayoutBuilder(
            builder: (context, box) {
              final width = box.maxWidth;
              final column = math.max(48.0, scaler.scale(44));
              final first = math.min(30 + scaler.scale(66), width - column);
              final count = 1 + ((width - first) / column).floor();
              return SkyInk(
                scene.ink,
                builder: (context, ink) => Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: first,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 16),
                        child: _Now(temperature: temperature, ink: ink),
                      ),
                    ),
                    for (final hour in hours.skip(1).take(count - 1))
                      Expanded(child: _Hour(hour, ink: ink)),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Its line with the time and its line with the temperature continue those of
/// the hours beside it.
class _Now extends StatelessWidget {
  const _Now({required this.temperature, required this.ink});

  final int temperature;
  final Color ink;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Now', style: context.type.micro.copyWith(color: ink)),
      Text(
        '$temperature°',
        style: context.type.figure(40).copyWith(color: ink),
      ),
    ],
  );
}

class _Hour extends StatelessWidget {
  const _Hour(this.hour, {required this.ink});

  final CampusHour hour;
  final Color ink;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        clockTime(hour.time),
        style: context.type.micro.copyWith(color: ink),
      ),
      Icon(weatherIcon(hour.kind, hour.time), size: 22, color: ink),
      Text(
        '${hour.temperature.round()}°',
        style: context.type.figure(17).copyWith(color: ink),
      ),
    ],
  );
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => const RidgeSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonBlock(width: 210, height: 16),
        SizedBox(height: 8),
        SkeletonBlock(width: 150, height: 12),
      ],
    ),
  );
}
