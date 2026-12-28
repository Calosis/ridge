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

/// The weather on the campus the student chose: the sky of now with how
/// warm it is, what the next hours bring, and those hours one by one.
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
          : SkyNow.heightOf(scaler);
      final detail = hours.isEmpty
          ? words == null
                ? ''
                : 'Tap to try again'
          : _detail(reading!, words!);
      return TileTouch(
        child: Stack(
          children: [
            RidgePress(
              onTap: hours.isNotEmpty
                  ? () => showWeather(context, weather, now)
                  : words == null
                  ? null
                  : weather.refresh,
              depth: .98,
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
                          : SkyNow(
                              hour: hours.first,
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
                          const SizedBox(height: TileFrame.under),
                          words == null
                              ? const _Waiting()
                              : TileWords(
                                  // "by 02:00" moves on as a whole.
                                  unbroken(words)
                                      .replaceAll(_beforeTime, '\u00A0'),
                                  detail: unbroken(detail),
                                  leads: hours.isNotEmpty,
                                ),
                          if (hours.length > 1) ...[
                            const SizedBox(height: TileFrame.inside),
                            _Hours(hours.sublist(1)),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Inside the hairline of the card. The name has room around it, to
            // be easy to hit.
            Positioned(
              left: 1 + TileFrame.inside - _nameRoom.dx,
              right: 1,
              top: 1 + height + TileFrame.padding.top - _nameRoom.dy,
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
                      padding: const EdgeInsets.only(right: TileFrame.inside),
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
        ),
      );
    },
  );

  static final _beforeTime = RegExp(r' (?=\d\d:\d\d)');

  /// What [CampusName] keeps around its words.
  static const _nameRoom = Offset(16, 13);

  /// One more fact, and only if it adds something: when the sun sets, or how
  /// warm it gets when [words] are about the rain or the wind.
  String _detail(CampusWeatherReading reading, String words) {
    final sunset = reading.sunsetAfter(now);
    if (sunset != null && sunset.difference(now).inMinutes <= 180) {
      return 'Sunset ${clockTime(sunset)}';
    }
    return switch (rangeAhead(reading, now)) {
      (:final day, :final low, :final high) when !words.contains('°') =>
        '$low° to $high° $day',
      _ => '',
    };
  }
}

/// The sky of this hour as a picture, and in its calm part how warm it is.
class SkyNow extends StatelessWidget {
  const SkyNow({
    super.key,
    required this.hour,
    required this.now,
    required this.temperature,
  });

  final CampusHour hour;
  final DateTime now;

  /// Of this moment, as in the header of the page.
  final int temperature;

  /// The open sky over the words.
  static const lane = 64.0;

  static const _figure = 48.0;

  static double heightOf(TextScaler scaler) =>
      lane + scaler.scale(_figure) + RidgeSpace.l;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final scene = SkyScene(hour, now, Theme.of(context).brightness);
    final words = rainWords(hour) ?? skyWords(hour.kind, now);
    return Stack(
      children: [
        Positioned.fill(
          child: TilePicture(
            child: WeatherSky(scene: scene, lane: lane),
          ),
        ),
        Positioned(
          left: TileFrame.inside,
          right: TileFrame.inside,
          bottom: RidgeSpace.l,
          child: SkyInk(
            scene.ink,
            builder: (context, ink) => Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$temperature°',
                  style: type.figure(_figure).copyWith(color: ink, height: 1),
                ),
                const SizedBox(width: RidgeSpace.s),
                if (words != null)
                  Expanded(
                    child: Text(
                      words,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      // Beside the large figure there is one line for them.
                      textScaler: MediaQuery.textScalerOf(context)
                          .clamp(maxScaleFactor: 1.3),
                      style: type.lead.copyWith(color: ink),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The next hours in straight columns, the first under the words above it and
/// the last under the arrow. As many as can stand apart.
class _Hours extends StatelessWidget {
  const _Hours(this.hours);

  final List<CampusHour> hours;

  static const _wide = 36.0, _apart = 24.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = MediaQuery.textScalerOf(context).scale(_wide);
      final count = ((box.maxWidth + _apart) / (wide + _apart)).floor();
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final hour in hours.take(count.clamp(1, 8)))
            SizedBox(width: wide, child: _Hour(hour)),
        ],
      );
    },
  );
}

class _Hour extends StatelessWidget {
  const _Hour(this.hour);

  final CampusHour hour;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        clockTime(hour.time),
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.visible,
        style: context.type.micro,
      ),
      const SizedBox(height: RidgeSpace.s),
      WeatherIcon(hour, size: 26),
      const SizedBox(height: RidgeSpace.s),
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
