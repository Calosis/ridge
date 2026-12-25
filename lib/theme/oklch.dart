import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A colour by how it looks: lightness from 0 to 1, chroma from grey at 0, and
/// hue in degrees. Equal steps look equal, which they don't in HSL.
typedef Oklch = ({double l, double c, double h});

Oklch oklchOf(Color color) {
  final r = _linear(color.r), g = _linear(color.g), b = _linear(color.b);
  final l = _root(.4122214708 * r + .5363325363 * g + .0514459929 * b);
  final m = _root(.2119034982 * r + .6806995451 * g + .1073969566 * b);
  final s = _root(.0883024619 * r + .2817188376 * g + .6299787005 * b);
  final x = 1.9779984951 * l - 2.4285922050 * m + .4505937099 * s;
  final y = .0259040371 * l + .7827717662 * m - .8086757660 * s;
  return (
    l: .2104542553 * l + .7936177850 * m - .0040720468 * s,
    c: math.sqrt(x * x + y * y),
    h: math.atan2(y, x) * 180 / math.pi % 360,
  );
}

/// The colour of [look]. A chroma that no screen can show gives way first.
Color oklch(Oklch look) {
  final turn = look.h * math.pi / 180;
  for (var chroma = look.c; ; chroma -= .002) {
    final a = math.max(chroma, 0) * math.cos(turn);
    final b = math.max(chroma, 0) * math.sin(turn);
    final l = math.pow(look.l + .3963377774 * a + .2158037573 * b, 3);
    final m = math.pow(look.l - .1055613458 * a - .0638541728 * b, 3);
    final s = math.pow(look.l - .0894841775 * a - 1.2914855480 * b, 3);
    final light = [
      4.0767416621 * l - 3.3077115913 * m + .2309699292 * s,
      -1.2684380046 * l + 2.6097574011 * m - .3413193965 * s,
      -.0041960863 * l - .7034186147 * m + 1.7076147010 * s,
    ];
    if (chroma > 0 && light.any((v) => v < -.0005 || v > 1.0005)) continue;

    final [red, green, blue] = [
      for (final v in light) _gamma(v.clamp(0, 1).toDouble()),
    ];
    return Color.from(alpha: 1, red: red, green: green, blue: blue);
  }
}

double _root(double v) => math.pow(v, 1 / 3) as double;

double _linear(double v) =>
    v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4) as double;

double _gamma(double v) =>
    v <= .0031308 ? v * 12.92 : 1.055 * (math.pow(v, 1 / 2.4) as double) - .055;
