import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../data/campus/campus_weather.dart';
import 'campus_sky.dart';
import 'landscape_look.dart';

/// The hour in which the small painted scenes stand: the sky of the weather
/// tile, and lamps that come on with those of the city in the header.
@immutable
class SceneLight {
  const SceneLight(this.sky, this.lamps);

  factory SceneLight.at(
    DateTime time,
    Brightness brightness, {
    CampusSky? sky,
    CampusWeatherKind? weather,
  }) => SceneLight(
    sky ?? CampusSky.at(time).forAppearance(brightness).forWeather(weather),
    MountainLight.at(time, weather).city,
  );

  final CampusSky sky;

  /// How many lights are on outside, from none by day to all at night.
  final double lamps;

  /// How much of its own colour a thing keeps in this light.
  double get _depth => sky.isDark ? .24 + .30 * lamps : .02 + .5 * lamps;

  /// The colour that something has of its own, seen in this light.
  Color on(Color own) => mixed(own, sky.shade, _depth);

  /// Its side towards the light, and the one away from it.
  Color lit(Color own) => mixed(on(own), sky.light, .16);
  Color shaded(Color own, [double by = .26]) => mixed(on(own), sky.shade, by);

  @override
  bool operator ==(Object other) =>
      other is SceneLight && other.sky == sky && other.lamps == lamps;

  @override
  int get hashCode => Object.hash(sky, lamps);
}

Color mixed(Color a, Color b, double t) => Color.lerp(a, b, t)!;

/// What a lamp gives, near it and further off.
const lampNear = Color(0xFFFFE9BF);
const lampWarm = Color(0xFFFFC67E);

/// Light that runs out softly, as an ellipse.
void paintGlow(
  Canvas canvas,
  Offset center,
  double rx,
  double ry,
  Color color,
  double strength,
) {
  if (strength <= 0) return;
  canvas
    ..save()
    ..translate(center.dx, center.dy)
    ..scale(rx, ry)
    ..drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          1,
          [
            for (final fall in const [1.0, .58, .18, 0.0])
              color.withValues(alpha: (strength * fall).clamp(0, 1)),
          ],
          const [0, .35, .7, 1],
        ),
    )
    ..restore();
}
