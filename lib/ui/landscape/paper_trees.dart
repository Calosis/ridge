import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'scene_light.dart';

/// Trees of the campus, cut from paper: dark leaves, and on them the ones that
/// have the light. No two are cut alike. They are collected first and painted
/// in three strokes, so that a whole row costs no more than one tree.
class PaperTrees {
  final _wood = Path();
  final _leaves = Path();
  final _sunny = Path();

  /// An umbrella pine, as they lean on the slopes under the mountain.
  void pine(double x, double ground, double high, int seed) {
    final random = math.Random(seed);
    final lean = (random.nextDouble() - .5) * high * .16;
    final top = ground - high, crown = top + high * .34;
    final wide = high * (.36 + random.nextDouble() * .08);
    final at = x + lean;
    _wood
      ..moveTo(x - high * .028, ground)
      ..quadraticBezierTo(x, ground - high * .4, at - high * .012, crown - 2)
      ..lineTo(at + high * .014, crown - 2)
      ..quadraticBezierTo(
        x + high * .03,
        ground - high * .4,
        x + high * .03,
        ground,
      )
      ..close();
    for (final side in const [-1, 1]) {
      _wood.addPolygon([
        Offset(at, crown + high * .10),
        Offset(at + side * wide * .55, crown - high * .06),
        Offset(at + side * wide * .55, crown - high * .09),
        Offset(at, crown + high * .05),
      ], true);
    }
    // Flat below, and lumpy above.
    const lumps = 6;
    for (var i = 0; i < lumps; i++) {
      final across = -1 + 2 * i / (lumps - 1);
      final size = wide * (.30 + .10 * random.nextDouble());
      final up = (1 - across * across) * high * .13;
      final center = Offset(
        at + across * wide * .78,
        crown - size * .55 - up - random.nextDouble() * high * .02,
      );
      _oval(_leaves, center, size * 1.3, size * .72);
      if (i > 0 && i < lumps - 1 || random.nextBool()) {
        _oval(
          _sunny,
          center + Offset(-size * .12, -size * .30),
          size * .86,
          size * .34,
        );
      }
    }
  }

  /// A broad oak.
  void oak(double x, double ground, double high, int seed) {
    final random = math.Random(seed);
    final r = high * .30;
    final heart = Offset(x, ground - high + r * 1.15);
    _wood.addPolygon([
      Offset(x - high * .045, ground),
      Offset(x - high * .025, heart.dy),
      Offset(x + high * .025, heart.dy),
      Offset(x + high * .05, ground),
    ], true);
    for (var i = 0; i < 8; i++) {
      final turn = i * math.pi / 4 + random.nextDouble() * .5;
      final size = r * (.52 + random.nextDouble() * .2);
      final center =
          heart + Offset(math.cos(turn) * r * .92, math.sin(turn) * r * .62);
      _oval(_leaves, center, size * 1.12, size);
      if (center.dy < heart.dy + r * .1) {
        _oval(
          _sunny,
          center + Offset(-size * .16, -size * .30),
          size * .74,
          size * .48,
        );
      }
    }
    _oval(_leaves, heart, r, r * .8);
  }

  /// A cypress, slender and a little bent.
  void cypress(double x, double ground, double high, int seed) {
    final bend = (math.Random(seed).nextDouble() - .5) * high * .10;
    final half = high * .115;
    Path flame(double half, double low, double tip) => Path()
      ..moveTo(x + bend, ground - high * tip)
      ..cubicTo(
        x + half * .5 + bend * .6,
        ground - high * .74,
        x + half * 1.25,
        ground - high * .34,
        x + half * .5,
        ground - high * low,
      )
      ..lineTo(x - half * .5, ground - high * low)
      ..cubicTo(
        x - half * 1.25,
        ground - high * .34,
        x - half * .5 + bend * .6,
        ground - high * .74,
        x + bend,
        ground - high * tip,
      )
      ..close();
    _wood.addRect(
      Rect.fromLTRB(x - half * .2, ground - high * .1, x + half * .2, ground),
    );
    _leaves.addPath(flame(half, .06, 1), Offset.zero);
    _sunny.addPath(flame(half * .42, .22, .9), Offset(-half * .28, 0));
  }

  /// Bushes that close off [box] at the top, leafy and uneven.
  void shrubs(Rect box, int seed, {double size = 6}) {
    final random = math.Random(seed);
    for (var x = box.left; x < box.right + size; x += size * .8) {
      final r = size * (.8 + random.nextDouble() * .5);
      final center = Offset(
        x,
        box.top + r * .8 + random.nextDouble() * size * .5,
      );
      _oval(_leaves, center, r, r * .86);
      _leaves.addRect(
        Rect.fromLTRB(
          center.dx - r * .9,
          center.dy,
          center.dx + r * .9,
          box.bottom,
        ),
      );
      if (random.nextDouble() < .7) {
        _oval(_sunny, center + Offset(-r * .14, -r * .34), r * .62, r * .36);
      }
    }
  }

  /// A bush that stands alone, [high] at its middle and round to both sides.
  void bush(double x, double ground, double wide, double high, int seed) {
    final random = math.Random(seed);
    final half = wide / 2;
    _leaves
      ..moveTo(x - half * .9, ground)
      ..quadraticBezierTo(
        x - half * .9,
        ground - high * .8,
        x,
        ground - high * .9,
      )
      ..quadraticBezierTo(
        x + half * .9,
        ground - high * .8,
        x + half * .9,
        ground,
      )
      ..close();
    final lumps = (wide / 7).round();
    for (var i = 0; i <= lumps; i++) {
      final turn = math.pi * i / lumps;
      final r = 4.2 + random.nextDouble() * 2.2;
      _oval(
        _leaves,
        Offset(
          x - math.cos(turn) * half * .86,
          ground - math.sin(turn) * high * .86 - r * .2,
        ),
        r * 1.15,
        r,
      );
    }
    // Tufts in the light, smaller and fewer towards the ground.
    for (var i = 0; i < lumps * 1.6; i++) {
      final up = .92 - math.pow(random.nextDouble(), 1.5) * .62;
      final reach = math.sqrt(1 - up * up) * half * .8;
      final r = 1.6 + 2.2 * up * (.6 + random.nextDouble() * .6);
      _oval(
        _sunny,
        Offset(
          x + (random.nextDouble() * 2 - 1.15) * reach,
          ground - up * high,
        ),
        r * 1.5,
        r * .62,
      );
    }
  }

  static void _oval(Path path, Offset center, double rx, double ry) => path
      .addOval(Rect.fromCenter(center: center, width: rx * 2, height: ry * 2));

  /// Only as shapes against the sky, [dark] with a little [light] on them.
  void flat(Canvas canvas, Color dark, Color light) => canvas
    ..drawPath(_wood, Paint()..color = dark)
    ..drawPath(_leaves, Paint()..color = dark)
    ..drawPath(_sunny, Paint()..color = light);

  /// The outlines of [flat], for a place that cannot run this painter.
  ({Path dark, Path light}) get outlines => (
    dark: Path.combine(PathOperation.union, _wood, _leaves),
    light: Path.combine(PathOperation.union, _sunny, Path()),
  );

  /// [leaf] is their own colour, before the [light] falls on it. [far] mixes
  /// them into the air behind.
  void paint(
    Canvas canvas,
    SceneLight light, {
    Color leaf = const Color(0xFF3F6B50),
    double far = 0,
  }) {
    final air = light.sky.back;
    final dark = mixed(light.shaded(leaf, .42), air, far);
    canvas
      ..drawPath(
        _wood,
        Paint()
          ..color = mixed(light.shaded(const Color(0xFF6B4F3D), .4), air, far),
      )
      ..drawPath(_leaves, Paint()..color = dark)
      ..drawPath(
        _sunny,
        Paint()..color = mixed(dark, mixed(light.lit(leaf), air, far), .55),
      );
  }
}
