import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'campus_sky.dart';
import 'ridge_word_outlines.dart';
import 'scene_light.dart';

/// The name in letters of paper, without the dot of the i: that is the sun.
///
/// Measured from the left end of the line the letters stand on.
class RidgeWord {
  RidgeWord(this.size);

  /// The type size. The name is about three times as wide.
  final double size;

  static const _tight = -4.0;

  /// The width and the radius of the dot, as a share of the type size.
  static const wide = (3065 + _tight * 4) / 1000, dotRadius = .113;

  double get width => wide * size;

  /// The middle of the dot.
  Offset get dot => const Offset(778 + 179 + _tight, -700) * (size / 1000);

  /// The flat top of the d, where there is room to sit.
  Offset get perch =>
      const Offset(1146 + 2 * _tight + 475, -764) * (size / 1000);

  late final List<Path> letters = [
    for (final (i, glyph) in _glyphs.indexed)
      glyph.transform(
        (Matrix4.diagonal3Values(
              size / 1000,
              size / 1000,
              1,
            )..translateByDouble(ridgeWordOutlines[i].$1 + _tight * i, 0, 0, 1))
            .storage,
      ),
  ];

  static final _glyphs = [
    for (final letter in ridgeWordOutlines) _outline(letter.$2),
  ];

  static Path _outline(String data) {
    final path = Path();
    for (final step in data.split(' ')) {
      final at = step.length == 1
          ? const <double>[]
          : [for (final n in step.substring(1).split(',')) double.parse(n)];
      switch (step[0]) {
        case 'M':
          path.moveTo(at[0], at[1]);
        case 'L':
          path.lineTo(at[0], at[1]);
        case 'Q':
          path.quadraticBezierTo(at[0], at[1], at[2], at[3]);
        default:
          path.close();
      }
    }
    return path;
  }

  static const _navy = Color(0xFF0B2440), _cream = Color(0xFFF7F0E4);

  /// Navy by day. After sunset cream, with a breath of the evening in it for as
  /// long as the name stays easy to read.
  static Color ink(CampusSky sky) {
    final own = sky.isDark
        ? mixed(_cream, sky.light, sky.stars < .9 ? .16 : .06)
        : _navy;
    for (var plain = 0.0; plain < 1; plain += .1) {
      final color = mixed(own, sky.text, plain);
      if (_clear(color, sky.top) && _clear(color, sky.mid)) return color;
    }
    return sky.text;
  }

  /// A little more than the 4.5:1 that words need.
  static bool _clear(Color ink, Color behind) {
    final a = ink.computeLuminance(), b = behind.computeLuminance();
    return (math.max(a, b) + .05) / (math.min(a, b) + .05) >= 4.58;
  }

  /// Dark letters have a bright edge on the side of the dot, and bright ones a
  /// shaded edge on the other.
  void paint(Canvas canvas, CampusSky sky) {
    final color = ink(sky), pale = color.computeLuminance() > .5;
    final face = Paint()..color = color;
    final edge = Paint()
      ..color = pale ? mixed(color, sky.mid, .34) : mixed(color, sky.light, .3);
    for (final letter in letters) {
      final away = letter.getBounds().center - dot;
      final by = away / away.distance * (size * (pale ? -.0112 : .0095));
      canvas
        ..drawPath(letter, face)
        ..drawPath(
          Path.combine(PathOperation.difference, letter, letter.shift(by)),
          edge,
        );
    }
  }
}

/// The side of the moon that is not lit. It is grey instead of dark, so that a
/// new moon is a dot too.
Color moonShade(CampusSky sky) => mixed(sky.mid, sky.sun, .46);

/// The sun as a dot, or the moon in its [phase] tonight.
void paintDot(Canvas canvas, CampusSky sky, double radius, double? phase) {
  if (phase == null) {
    canvas.drawCircle(Offset.zero, radius, Paint()..color = sky.sun);
    return;
  }
  final disc = Rect.fromCircle(center: Offset.zero, radius: radius);
  final waxing = phase < .5;
  final lit = .5 - .5 * math.cos(phase * 2 * math.pi);
  final bulge = radius * (2 * lit - 1).abs();
  final bright = Path()
    ..arcTo(disc, -math.pi / 2, waxing ? -math.pi : math.pi, true)
    ..arcTo(
      Rect.fromLTRB(-bulge, -radius, bulge, radius),
      math.pi / 2,
      (lit > .5) == waxing ? -math.pi : math.pi,
      false,
    )
    ..close();
  final sea = Paint()..color = sky.mid.withValues(alpha: .13);
  canvas
    ..save()
    ..rotate(-.35)
    ..drawCircle(Offset.zero, radius, Paint()..color = moonShade(sky))
    ..drawPath(bright, Paint()..color = sky.sun)
    ..clipPath(Path()..addOval(disc))
    ..scale(radius / 11)
    ..drawOval(const Rect.fromLTWH(-6.5, -6, 8, 6.5), sea)
    ..drawOval(const Rect.fromLTWH(-1, 1.5, 6, 4.5), sea)
    ..restore();
}
