import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../data/campus/campus_weather.dart';
import 'campus_sky.dart';
import 'celestial.dart';

/// How much brighter (or darker) each face of the mountain is than the front
/// of the table, from -1 to 1, for one position of the sun.
@immutable
class MountainLight {
  const MountainLight({
    required this.east,
    required this.eastSteep,
    required this.west,
    required this.westSteep,
    required this.cliff,
    required this.rim,
    required this.city,
  });

  final double east;
  final double eastSteep;
  final double west;
  final double westSteep;
  final double cliff;

  /// The bright edge along the skyline: on the right above 0, on the left
  /// below, and strongest when the light is low.
  final double rim;

  /// How many lights are on in the city bowl, from none to all.
  final double city;

  factory MountainLight.at(DateTime date, CampusWeatherKind? weather) {
    final (:bearing, :altitude) = capeTownSunPosition(date);
    final cover = weather?.cloudCover ?? 0;
    // The glow lingers on the rock for a while after the sun has gone.
    final sun = _ramp(altitude, -7, 1);
    final direct =
        (altitude > -9 ? lerpDouble(.45, 1, sun)! : .85) * (1 - cover * .6);

    final double right, front, up;
    if (altitude > -9) {
      // The view looks south, towards 194 degrees, so west is on the right.
      final a = math.max(altitude, 4) * math.pi / 180;
      right = math.cos(a) * math.cos((bearing - 284) * math.pi / 180);
      // In summer the sun rises and sets behind the mountain. Letting a little
      // of it reach the front keeps the evening glow on the faces we can see.
      front = math.max(
        math.cos(a) * math.cos((bearing - 14) * math.pi / 180),
        .28,
      );
      up = math.sin(a);
    } else {
      // Moonlight, raking in from the right.
      (right, front, up) = (.75, .45, .45);
    }
    double lit(double r, double f, double u) =>
        math.max(0, right * r + front * f + up * u);

    final face = lit(0, .66, .75);
    // Folds and gullies stay a touch darker, even under a flat grey sky.
    double tone(double r, double f, double u, double fold) =>
        ((lit(r, f, u) - face) * direct - fold).clamp(-1.0, 1.0);

    return MountainLight(
      east: tone(-.34, .62, .70, .05),
      eastSteep: tone(-.68, .5, .54, .09),
      west: tone(.34, .62, .70, .05),
      westSteep: tone(.68, .5, .54, .09),
      cliff: tone(0, .92, .39, .04),
      rim: right.clamp(-1.0, 1.0) * direct * math.pow(1 - up, 1.2),
      city: math.max(1 - _ramp(altitude, -7, 1.5), cover >= 1 ? .3 : 0),
    );
  }

  static MountainLight lerp(MountainLight a, MountainLight b, double t) =>
      MountainLight(
        east: lerpDouble(a.east, b.east, t)!,
        eastSteep: lerpDouble(a.eastSteep, b.eastSteep, t)!,
        west: lerpDouble(a.west, b.west, t)!,
        westSteep: lerpDouble(a.westSteep, b.westSteep, t)!,
        cliff: lerpDouble(a.cliff, b.cliff, t)!,
        rim: lerpDouble(a.rim, b.rim, t)!,
        city: lerpDouble(a.city, b.city, t)!,
      );

  @override
  bool operator ==(Object other) =>
      other is MountainLight &&
      other.east == east &&
      other.eastSteep == eastSteep &&
      other.west == west &&
      other.westSteep == westSteep &&
      other.cliff == cliff &&
      other.rim == rim &&
      other.city == city;

  @override
  int get hashCode =>
      Object.hash(east, eastSteep, west, westSteep, cliff, rim, city);
}

double _ramp(double x, double from, double to) {
  final t = ((x - from) / (to - from)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Everything that decides the colours of the picture. The shapes never change,
/// so drawings can be kept for as long as two looks are equal.
@immutable
class LandscapeLook {
  const LandscapeLook({
    required this.sky,
    required this.light,
    required this.canvas,
    this.weather,
  });

  final CampusSky sky;
  final MountainLight light;

  /// The page underneath, which the foot of the mountain dissolves into.
  final Color canvas;
  final CampusWeatherKind? weather;

  static LandscapeLook lerp(LandscapeLook a, LandscapeLook b, double t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    return LandscapeLook(
      sky: CampusSky.mix(a.sky, b.sky, t),
      light: MountainLight.lerp(a.light, b.light, t),
      canvas: Color.lerp(a.canvas, b.canvas, t)!,
      weather: t < .5 ? a.weather : b.weather,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LandscapeLook &&
          other.sky == sky &&
          other.light == light &&
          other.canvas == canvas &&
          other.weather == weather;

  @override
  int get hashCode => Object.hash(sky, light, canvas, weather);
}
