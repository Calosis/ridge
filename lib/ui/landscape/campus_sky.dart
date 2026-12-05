import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../data/campus/campus_weather.dart';
import '../../theme/ridge_theme.dart';

/// Locally calculated solar times for Cape Town. No location permission needed.
({double rise, double set}) capeTownSun(DateTime date) {
  final n = date.difference(DateTime.utc(date.year)).inDays + 1;
  final gamma = 2 * math.pi / 365 * (n - 1);
  final eq =
      229.18 *
      (.000075 +
          .001868 * math.cos(gamma) -
          .032077 * math.sin(gamma) -
          .014615 * math.cos(2 * gamma) -
          .040849 * math.sin(2 * gamma));
  final dec =
      .006918 -
      .399912 * math.cos(gamma) +
      .070257 * math.sin(gamma) -
      .006758 * math.cos(2 * gamma) +
      .000907 * math.sin(2 * gamma) -
      .002697 * math.cos(3 * gamma) +
      .00148 * math.sin(3 * gamma);
  const lat = -33.957 * math.pi / 180;
  final ha =
      math.acos(
        (math.cos(90.833 * math.pi / 180) / (math.cos(lat) * math.cos(dec)) -
                math.tan(lat) * math.tan(dec))
            .clamp(-1.0, 1.0),
      ) *
      180 /
      math.pi;
  final noon = (720 - 4 * 18.46 - eq + 120) / 60;
  return (rise: noon - ha / 15, set: noon + ha / 15);
}

@immutable
class CampusSky {
  const CampusSky(
    this.top,
    this.mid,
    this.bottom,
    this.back,
    this.ridge,
    this.text,
    this.sun,
    this.stars,
  );

  final Color top;
  final Color mid;
  final Color bottom;
  final Color back;
  final Color ridge;
  final Color text;
  final Color sun;
  final double stars;

  static CampusSky mix(CampusSky a, CampusSky b, double t) => CampusSky(
    Color.lerp(a.top, b.top, t)!,
    Color.lerp(a.mid, b.mid, t)!,
    Color.lerp(a.bottom, b.bottom, t)!,
    Color.lerp(a.back, b.back, t)!,
    Color.lerp(a.ridge, b.ridge, t)!,
    t < .5 ? a.text : b.text,
    Color.lerp(a.sun, b.sun, t)!,
    ui.lerpDouble(a.stars, b.stars, t)!,
  );

  @override
  bool operator ==(Object other) =>
      other is CampusSky &&
      top == other.top &&
      mid == other.mid &&
      bottom == other.bottom &&
      back == other.back &&
      ridge == other.ridge &&
      text == other.text &&
      sun == other.sun &&
      stars == other.stars;

  @override
  int get hashCode =>
      Object.hash(top, mid, bottom, back, ridge, text, sun, stars);

  /// Keep the solar time and weather, but lower the daytime sky's brightness
  /// so the illustrated header belongs to the dark surfaces underneath it.
  CampusSky forAppearance(Brightness brightness) {
    if (brightness == Brightness.light) return this;

    final day = text.computeLuminance() < .5;
    if (!day) {
      return CampusSky(
        Color.lerp(top, RidgeColors.night.canvas, .3)!,
        Color.lerp(mid, RidgeColors.night.canvas, .25)!,
        Color.lerp(bottom, RidgeColors.night.surface, .2)!,
        back,
        ridge,
        RidgeColors.night.ink,
        sun,
        stars,
      );
    }

    return CampusSky(
      Color.lerp(top, const Color(0xff1c2e39), .78)!,
      Color.lerp(mid, const Color(0xff30434d), .76)!,
      Color.lerp(bottom, const Color(0xff56666c), .73)!,
      Color.lerp(back, const Color(0xff4a5f68), .72)!,
      Color.lerp(ridge, const Color(0xff344c58), .68)!,
      RidgeColors.night.ink,
      Color.lerp(sun, const Color(0xffe4cfaa), .3)!,
      stars,
    );
  }

  CampusSky forWeather(CampusWeatherKind? weather) {
    final cover = weather?.cloudCover ?? 0;
    if (cover == 0) return this;

    final light = text.computeLuminance() < .5;
    final storm = weather == CampusWeatherKind.thunderstorm;
    final grey = light
        ? (storm ? const Color(0xff91a3b6) : const Color(0xffb0c0cf))
        : const Color(0xff253449);
    final strength = cover * (storm ? .85 : .65);
    Color mute(Color c, double amount) => Color.lerp(c, grey, amount)!;
    return CampusSky(
      mute(top, strength),
      mute(mid, strength),
      mute(bottom, strength * .85),
      mute(back, strength * .65),
      mute(ridge, strength * .4),
      text,
      sun,
      stars * (1 - cover),
    );
  }

  static const brand = CampusSky(
    Color(0xFF0B2A4A),
    Color(0xFF15406B),
    Color(0xFF2B5D8F),
    Color(0xFF3A6896),
    Color(0xFF24507E),
    RidgeColors.cream,
    Color(0xFFFFF1CF),
    0,
  );

  static CampusSky at(DateTime date) {
    final solar = capeTownSun(date);
    final h = date.hour + date.minute / 60;
    // Remap the reference's dawn/dusk stops to this day's sunrise and sunset.
    final keys = [
      0.0,
      solar.rise - 1.4,
      solar.rise,
      solar.rise + 1.6,
      12.5,
      solar.set - 2.7,
      solar.set - .95,
      solar.set + .3,
      solar.set + 1.55,
      24.0,
    ];
    const colors = [
      [
        0xFF070C18,
        0xFF0E1830,
        0xFF1B2A4A,
        0xFF24365A,
        0xFF172644,
        0xFFEEF1F5,
        0xFFE9EEF7,
      ],
      [
        0xFF0A1022,
        0xFF152145,
        0xFF2A3563,
        0xFF323F6C,
        0xFF1F2B52,
        0xFFEEF1F5,
        0xFFE9EEF7,
      ],
      [
        0xFF5F6AA8,
        0xFFC98FA6,
        0xFFF6C4A2,
        0xFF9A86A8,
        0xFF6E5F86,
        0xFF1D1A33,
        0xFFFFF1D6,
      ],
      [
        0xFF8FBBE6,
        0xFFBCD7EF,
        0xFFF3E6D6,
        0xFF9FB6CF,
        0xFF7C96B4,
        0xFF0F1C2E,
        0xFFFFF6DF,
      ],
      [
        0xFF5C9AD6,
        0xFF9CC4EA,
        0xFFDCEBF7,
        0xFF8EAED0,
        0xFF6B8DB3,
        0xFF0F1C2E,
        0xFFFFFFFF,
      ],
      [
        0xFF6D9FD2,
        0xFFB5CDE4,
        0xFFF2DFC4,
        0xFFA3AEC0,
        0xFF7F8AA3,
        0xFF0F1C2E,
        0xFFFFF1CF,
      ],
      [
        0xFF7A5C9C,
        0xFFEF8D6F,
        0xFFFFD08A,
        0xFFB07A88,
        0xFF7C5578,
        0xFF2A1530,
        0xFFFFF0C2,
      ],
      [
        0xFF232C5C,
        0xFF6B4A82,
        0xFFD9806E,
        0xFF5B4A77,
        0xFF3A2F58,
        0xFFF6EEF0,
        0xFFFFD9A8,
      ],
      [
        0xFF070C18,
        0xFF0E1830,
        0xFF1B2A4A,
        0xFF24365A,
        0xFF172644,
        0xFFEEF1F5,
        0xFFE9EEF7,
      ],
      [
        0xFF070C18,
        0xFF0E1830,
        0xFF1B2A4A,
        0xFF24365A,
        0xFF172644,
        0xFFEEF1F5,
        0xFFE9EEF7,
      ],
    ];
    const stars = [1.0, .8, .1, 0.0, 0.0, 0.0, 0.0, .35, 1.0, 1.0];
    var i = 0;
    while (i < keys.length - 2 && h >= keys[i + 1]) {
      i++;
    }
    final t = ((h - keys[i]) / (keys[i + 1] - keys[i])).clamp(0.0, 1.0);
    final s = t * t * (3 - 2 * t);
    Color c(int n) =>
        Color.lerp(Color(colors[i][n]), Color(colors[i + 1][n]), s)!;
    // A single text polarity avoids low-contrast grey halfway through twilight.
    final text = Color(colors[s < .5 ? i : i + 1][5]);
    return CampusSky(
      c(0),
      c(1),
      c(2),
      c(3),
      c(4),
      text,
      c(6),
      ui.lerpDouble(stars[i], stars[i + 1], s)!,
    );
  }
}

/// A continuous eastern profile: Devil's Peak, the saddle and the long table.
/// Broad curves retain the geology without turning the skyline into a sawtooth.
/// Shared by the landscape, loader and empty state.
