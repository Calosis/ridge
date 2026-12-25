import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/campus/campus_weather.dart';
import '../../../data/portal/student_models.dart' show clockTime;
import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_weather.dart' show skyWords;
import '../../../ui/landscape/weather_sky.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';
import '../today_forecast.dart';
import '../today_weather.dart';
import '../weather_hours.dart' show WeatherIcon;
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

/// The sky of now as a picture, and under it on the plain card the next hours
/// in straight rows. As many as there is room for, so large text gets fewer.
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

  /// The open sky over the words.
  static const lane = 48.0;

  static double _sky(TextScaler scaler) => lane + scaler.scale(42) + 12;

  static double heightOf(TextScaler scaler) =>
      _sky(scaler) + 14 + scaler.scale(16) + 7 + 24 + 6 + scaler.scale(22) + 3;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final scaler = MediaQuery.textScalerOf(context);
    final scene = SkyScene(hours.first, now, Theme.of(context).brightness);
    final words = rainWords(hours.first) ?? skyWords(hours.first.kind, now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _sky(scaler),
          child: Stack(
            children: [
              Positioned.fill(
                child: WeatherSky(scene: scene, lane: lane),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: SkyInk(
                  scene.ink,
                  builder: (context, ink) => Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '$temperature°',
                        style: type.figure(42).copyWith(color: ink, height: 1),
                      ),
                      const SizedBox(width: RidgeSpace.s),
                      if (words != null)
                        Expanded(
                          child: Text(
                            words,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type.lead.copyWith(color: ink),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
            child: LayoutBuilder(
              builder: (context, box) {
                final column = math.max(50.0, scaler.scale(46));
                final count = math.max(1, (box.maxWidth / column).floor());
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final hour in hours.skip(1).take(count))
                      Expanded(child: _Hour(hour)),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _Hour extends StatelessWidget {
  const _Hour(this.hour);

  final CampusHour hour;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(clockTime(hour.time), maxLines: 1, style: context.type.micro),
      const SizedBox(height: 7),
      WeatherIcon(hour, size: 24),
      const SizedBox(height: 6),
      Text(
        '${hour.temperature.round()}°',
        maxLines: 1,
        style: context.type.figure(18),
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
