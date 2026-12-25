import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../data/campus/campus_weather.dart';
import 'celestial.dart';

export 'celestial.dart' show capeTownSun;

/// The colours of the campus landscape at one moment.
@immutable
class CampusSky {
  const CampusSky({
    required this.top,
    required this.mid,
    required this.bottom,
    required this.back,
    required this.ridge,
    required this.light,
    required this.shade,
    required this.cloud,
    required this.sun,
    required this.text,
    required this.stars,
    this._afterDark,
    this.nightLook = false,
  });

  /// The same hour in the dark theme. Null where the two are the same.
  final CampusSky? _afterDark;

  /// Painted for the dark theme, at whatever hour. By day it is the blue hour
  /// there, so that the header belongs to the page it stands on.
  final bool nightLook;

  /// The sky from the zenith to the horizon. Text sits between [top] and
  /// [mid], which stay readable against [text] at every hour.
  final Color top;
  final Color mid;
  final Color bottom;

  /// The Twelve Apostles, furthest away, and the nearer mountain.
  final Color back;
  final Color ridge;

  /// Rock that faces the sun or the moon, and rock that faces away.
  final Color light;
  final Color shade;
  final Color cloud;

  /// The disc of the sun or the moon.
  final Color sun;
  final Color text;
  final double stars;

  bool get isDark => text.computeLuminance() > .5;

  /// A little above the 4.5:1 that text needs.
  static const _contrast = 4.6;

  static CampusSky mix(CampusSky a, CampusSky b, double t) => CampusSky(
    top: Color.lerp(a.top, b.top, t)!,
    mid: Color.lerp(a.mid, b.mid, t)!,
    bottom: Color.lerp(a.bottom, b.bottom, t)!,
    back: Color.lerp(a.back, b.back, t)!,
    ridge: Color.lerp(a.ridge, b.ridge, t)!,
    light: Color.lerp(a.light, b.light, t)!,
    shade: Color.lerp(a.shade, b.shade, t)!,
    cloud: Color.lerp(a.cloud, b.cloud, t)!,
    sun: Color.lerp(a.sun, b.sun, t)!,
    // A single text polarity avoids low-contrast grey halfway through twilight.
    text: t < .5 ? a.text : b.text,
    stars: ui.lerpDouble(a.stars, b.stars, t)!,
    afterDark: a._afterDark == null && b._afterDark == null
        ? null
        : mix(a._afterDark ?? a, b._afterDark ?? b, t),
    nightLook: t < .5 ? a.nightLook : b.nightLook,
  );

  CampusSky _map(
    Color Function(Color) sky, {
    Color Function(Color)? horizon,
    Color Function(Color)? land,
    Color Function(Color)? glow,
    double? stars,
  }) => CampusSky(
    top: sky(top),
    mid: sky(mid),
    bottom: (horizon ?? sky)(bottom),
    back: (land ?? sky)(back),
    ridge: (land ?? sky)(ridge),
    light: (glow ?? sky)(light),
    shade: (land ?? sky)(shade),
    cloud: (glow ?? sky)(cloud),
    sun: sun,
    text: text,
    stars: stars ?? this.stars,
    nightLook: nightLook,
  );

  /// Nudges the sky behind the greeting until the text on it is readable.
  CampusSky _readable({bool? nightLook}) => CampusSky(
    top: behindText(top),
    mid: behindText(mid),
    bottom: bottom,
    back: back,
    ridge: ridge,
    light: light,
    shade: shade,
    cloud: cloud,
    sun: sun,
    text: text,
    stars: stars,
    afterDark: _afterDark,
    nightLook: nightLook ?? this.nightLook,
  );

  /// The nearest colour to [color] on which [text] is still readable, on the
  /// way to [towards] (by default black or white).
  Color behindText(Color color, {Color? towards}) {
    final ink = text.computeLuminance();
    final away = towards ?? (ink > .5 ? const Color(0xFF05080F) : Colors.white);
    for (var i = 0; i < 24; i++) {
      final paper = color.computeLuminance();
      final contrast = ink > paper
          ? (ink + .05) / (paper + .05)
          : (paper + .05) / (ink + .05);
      if (contrast >= _contrast) break;
      color = Color.lerp(color, away, .05)!;
    }
    return color;
  }

  /// The same hour for the theme underneath, see [nightLook].
  CampusSky forAppearance(Brightness brightness) =>
      brightness == Brightness.light
      ? this
      : (_afterDark ?? this)._readable(nightLook: true);

  CampusSky forWeather(CampusWeatherKind? weather) {
    final cover = weather?.cloudCover ?? 0;
    if (cover == 0) return this;

    final dark = isDark;
    final storm = weather == CampusWeatherKind.thunderstorm;
    final day = shade.computeLuminance() > .04 || !dark;
    final grey = !dark
        ? (storm ? const Color(0xFF93A1B2) : const Color(0xFFB9C4CE))
        : day
        ? switch (nightLook) {
            true => storm ? const Color(0xFF323148) : const Color(0xFF464358),
            false => storm ? const Color(0xFF26364C) : const Color(0xFF37495F),
          }
        : nightLook
        ? const Color(0xFF242437)
        : const Color(0xFF1B283B);
    // A few clouds leave a blue sky; only full cover turns it grey.
    final strength =
        (cover < .5 ? cover * .45 : cover * .72) + (storm ? .1 : 0);
    Color Function(Color) mute(double amount) =>
        (c) => Color.lerp(c, grey, amount)!;
    return _map(
      mute(strength),
      horizon: mute(strength * .8),
      land: mute(strength * .24),
      glow: mute(strength * (storm ? .7 : .45)),
      stars: stars * (1 - cover).clamp(0.0, 1.0),
    )._readable();
  }

  @override
  bool operator ==(Object other) =>
      other is CampusSky &&
      top == other.top &&
      mid == other.mid &&
      bottom == other.bottom &&
      back == other.back &&
      ridge == other.ridge &&
      light == other.light &&
      shade == other.shade &&
      cloud == other.cloud &&
      sun == other.sun &&
      text == other.text &&
      stars == other.stars &&
      nightLook == other.nightLook;

  @override
  int get hashCode => Object.hash(
    top,
    mid,
    bottom,
    back,
    ridge,
    light,
    shade,
    cloud,
    sun,
    text,
    stars,
    nightLook,
  );

  /// A fixed navy sky, for students who turn the campus light off.
  static const brand = CampusSky(
    top: Color(0xFF0B2A4A),
    mid: Color(0xFF15406B),
    bottom: Color(0xFF3E719F),
    back: Color(0xFF3A6896),
    ridge: Color(0xFF24507E),
    light: Color(0xFF7FA3C4),
    shade: Color(0xFF143658),
    cloud: Color(0xFF9DB9D2),
    sun: Color(0xFFFFF1CF),
    text: Color(0xFFF4EFE7),
    stars: 0,
    afterDark: CampusSky(
      top: Color(0xFF1E2247),
      mid: Color(0xFF30356B),
      bottom: Color(0xFF7E6C9B),
      back: Color(0xFF5F5B8F),
      ridge: Color(0xFF424277),
      light: Color(0xFFACA5BE),
      shade: Color(0xFF292D56),
      cloud: Color(0xFFB1B2CE),
      sun: Color(0xFFFFEBC0),
      text: Color(0xFFF4EFE7),
      stars: 0,
    ),
  );

  static const _night = CampusSky(
    top: Color(0xFF070C1A),
    mid: Color(0xFF14223F),
    bottom: Color(0xFF41507F),
    back: Color(0xFF2C3963),
    ridge: Color(0xFF101A31),
    light: Color(0xFF86A2D6),
    shade: Color(0xFF080E1C),
    cloud: Color(0xFF56688F),
    sun: Color(0xFFF3EBD8),
    text: Color(0xFFEEF1F5),
    stars: 1,
    afterDark: CampusSky(
      top: Color(0xFF0A0B1A),
      mid: Color(0xFF1D1F3F),
      bottom: Color(0xFF4A4D7E),
      back: Color(0xFF343762),
      ridge: Color(0xFF161831),
      light: Color(0xFF959DD5),
      shade: Color(0xFF0C0D1C),
      cloud: Color(0xFF60658E),
      sun: Color(0xFFF3EBD8),
      text: Color(0xFFEEF1F5),
      stars: 1,
    ),
  );
  static const _firstLight = CampusSky(
    top: Color(0xFF0A1022),
    mid: Color(0xFF18244A),
    bottom: Color(0xFF4A4877),
    back: Color(0xFF3A4270),
    ridge: Color(0xFF1A2447),
    light: Color(0xFF7C84B8),
    shade: Color(0xFF10172D),
    cloud: Color(0xFF68709C),
    sun: Color(0xFFF3EBD8),
    text: Color(0xFFEEF1F5),
    stars: .8,
  );
  static const _dawn = CampusSky(
    top: Color(0xFF2B3566),
    mid: Color(0xFF75518A),
    bottom: Color(0xFFEFA58E),
    back: Color(0xFF82658F),
    ridge: Color(0xFF4B3D6A),
    light: Color(0xFFF7AC96),
    shade: Color(0xFF2B2549),
    cloud: Color(0xFFD69AA6),
    sun: Color(0xFFFFF0D8),
    text: Color(0xFFF6EEF0),
    stars: .3,
  );
  static const _sunrise = CampusSky(
    top: Color(0xFF7F88BE),
    mid: Color(0xFFD29DB0),
    bottom: Color(0xFFFACBA4),
    back: Color(0xFFA48FAF),
    ridge: Color(0xFF75668E),
    light: Color(0xFFFFC2A0),
    shade: Color(0xFF4E4670),
    cloud: Color(0xFFFFDCCB),
    sun: Color(0xFFFFF1D6),
    text: Color(0xFF1D1A33),
    stars: 0.06,
    afterDark: CampusSky(
      top: Color(0xFF262C58),
      mid: Color(0xFF5B4169),
      bottom: Color(0xFFD58F78),
      back: Color(0xFF735876),
      ridge: Color(0xFF3E3459),
      light: Color(0xFFF0A284),
      shade: Color(0xFF231E3E),
      cloud: Color(0xFFCF97A0),
      sun: Color(0xFFFFE9C8),
      text: Color(0xFFF5EEE2),
      stars: 0.1,
    ),
  );
  static const _morning = CampusSky(
    top: Color(0xFF8FBBE6),
    mid: Color(0xFFBCD7EF),
    bottom: Color(0xFFF3E6D6),
    back: Color(0xFFA6BACF),
    ridge: Color(0xFF7C96B4),
    light: Color(0xFFF6DFC4),
    shade: Color(0xFF506C90),
    cloud: Color(0xFFFFF8EE),
    sun: Color(0xFFFFF6DF),
    text: Color(0xFF0F1C2E),
    stars: 0,
    afterDark: CampusSky(
      top: Color(0xFF23274F),
      mid: Color(0xFF3E457E),
      bottom: Color(0xFFB67E9B),
      back: Color(0xFF735D8B),
      ridge: Color(0xFF463E6D),
      light: Color(0xFFDFBEB6),
      shade: Color(0xFF212549),
      cloud: Color(0xFFCEC4CB),
      sun: Color(0xFFFFE3AD),
      text: Color(0xFFF5EEE2),
      stars: 0,
    ),
  );
  static const _noon = CampusSky(
    top: Color(0xFF5C9AD6),
    mid: Color(0xFF9CC4EA),
    bottom: Color(0xFFE3EDF3),
    back: Color(0xFF9CB8D3),
    ridge: Color(0xFF7090B2),
    light: Color(0xFFE6E6DE),
    shade: Color(0xFF45658C),
    cloud: Color(0xFFFFFFFF),
    sun: Color(0xFFFFFFFF),
    text: Color(0xFF0F1C2E),
    stars: 0,
    afterDark: CampusSky(
      top: Color(0xFF1E214A),
      mid: Color(0xFF3A4081),
      bottom: Color(0xFFB57E9B),
      back: Color(0xFF735D8D),
      ridge: Color(0xFF463F70),
      light: Color(0xFFDBBCBB),
      shade: Color(0xFF20234F),
      cloud: Color(0xFFCBC2D2),
      sun: Color(0xFFFDE4B5),
      text: Color(0xFFF5EEE2),
      stars: 0,
    ),
  );
  static const _afternoon = CampusSky(
    top: Color(0xFF6D9FD2),
    mid: Color(0xFFB5CDE4),
    bottom: Color(0xFFF2DFC4),
    back: Color(0xFFA9B3C3),
    ridge: Color(0xFF7F8AA3),
    light: Color(0xFFFBDDB0),
    shade: Color(0xFF515F82),
    cloud: Color(0xFFFFF4E2),
    sun: Color(0xFFFFF1CF),
    text: Color(0xFF0F1C2E),
    stars: 0,
    afterDark: CampusSky(
      top: Color(0xFF222552),
      mid: Color(0xFF444280),
      bottom: Color(0xFFCC848C),
      back: Color(0xFF825A83),
      ridge: Color(0xFF4E3F6E),
      light: Color(0xFFEBBFAE),
      shade: Color(0xFF23234E),
      cloud: Color(0xFFD6C1C0),
      sun: Color(0xFFFFE0A6),
      text: Color(0xFFF5EEE2),
      stars: 0,
    ),
  );
  static const _golden = CampusSky(
    top: Color(0xFF8E78B2),
    mid: Color(0xFFEF9A7C),
    bottom: Color(0xFFFFD08A),
    back: Color(0xFFBC8890),
    ridge: Color(0xFF80597C),
    light: Color(0xFFFFB077),
    shade: Color(0xFF543A62),
    cloud: Color(0xFFFFD9B4),
    sun: Color(0xFFFFF0C2),
    text: Color(0xFF2A1530),
    stars: 0,
    afterDark: CampusSky(
      top: Color(0xFF2B2B5E),
      mid: Color(0xFF6E3F62),
      bottom: Color(0xFFE89C60),
      back: Color(0xFF87566B),
      ridge: Color(0xFF49325D),
      light: Color(0xFFF49C62),
      shade: Color(0xFF2A2047),
      cloud: Color(0xFFE2A384),
      sun: Color(0xFFFFE3AC),
      text: Color(0xFFF5EEE2),
      stars: 0,
    ),
  );
  static const _dusk = CampusSky(
    top: Color(0xFF232C5C),
    mid: Color(0xFF6B4A82),
    bottom: Color(0xFFDD8870),
    back: Color(0xFF6A5380),
    ridge: Color(0xFF433460),
    light: Color(0xFFE88A74),
    shade: Color(0xFF2A2146),
    cloud: Color(0xFFC98795),
    sun: Color(0xFFFFD9A8),
    text: Color(0xFFF6EEF0),
    stars: .35,
  );

  static CampusSky at(DateTime date) {
    final solar = capeTownSun(date);
    final h = date.hour + date.minute / 60;
    // The painted hours, moved to this day's sunrise and sunset.
    final keys = [
      (0.0, _night),
      (solar.rise - 1.6, _night),
      (solar.rise - 1, _firstLight),
      (solar.rise - .4, _dawn),
      (solar.rise + .1, _sunrise),
      (solar.rise + 1.6, _morning),
      (12.5, _noon),
      (solar.set - 2.7, _afternoon),
      (solar.set - .9, _golden),
      (solar.set - .35, _golden),
      (solar.set + .15, _dusk),
      (solar.set + .5, _dusk),
      (solar.set + 1.1, _firstLight),
      (solar.set + 1.7, _night),
      (24.0, _night),
    ];
    var i = 0;
    while (i < keys.length - 2 && h >= keys[i + 1].$1) {
      i++;
    }
    final (from, a) = keys[i];
    final (to, b) = keys[i + 1];
    final t = ((h - from) / (to - from)).clamp(0.0, 1.0);
    return mix(a, b, t * t * (3 - 2 * t))._readable();
  }
}
