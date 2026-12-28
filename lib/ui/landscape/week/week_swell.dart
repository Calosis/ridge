import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../art_cache.dart';
import '../scene_light.dart';

/// Where each day of a week stands across a picture, and how high its swell
/// is, from 0 for a day with nothing on to 1 for a full one.
@immutable
class SwellDays {
  const SwellDays(this.centers, this.heights)
    : assert(centers.length == heights.length);

  final List<double> centers;
  final List<double> heights;

  double get step => centers.length < 2 ? 60 : centers[1] - centers[0];

  /// How high the water stands at [x], from 0 to about 1.
  double at(double x) {
    var sum = 0.0;
    for (final (i, center) in centers.indexed) {
      // It rises slowly, and is steeper on the side it runs to.
      final d = (x - center) / step;
      final wide = d < 0 ? .60 : .40;
      sum += heights[i] * math.exp(-math.pow(d.abs() / wide, 2.2));
    }
    return sum;
  }

  @override
  bool operator ==(Object other) =>
      other is SwellDays &&
      listEquals(other.centers, centers) &&
      listEquals(other.heights, heights);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(centers), Object.hashAll(heights));
}

/// Table Bay in front of the mountain, with a swell for each day of the week.
/// It is painted from the horizon at 0 down to [deep].
///
/// The sea is one picture that is recorded once. Only the boat moves, once,
/// when the page opens.
class WeekSwell {
  const WeekSwell({
    required this.days,
    required this.light,
    required this.width,
    required this.deep,
  });

  final SwellDays days;
  final SceneLight light;
  final double width, deep;

  static const _white = Color(0xFFFFFDF6);

  /// Where calm water stands, and how far a full day lifts it.
  double get calm => deep * .56;
  double get lift => deep * .52;

  /// The surface that the boat rides on, at a place [u] across. High water
  /// leans over the way it runs, so that it stands a little further on.
  Offset surface(double u, {double height = 1, double down = 0}) {
    final high = days.at(u) * height;
    return Offset(
      u + high * high * days.step * .30,
      calm + down - high * lift + math.sin(u * .052 + .6) * deep * .012,
    );
  }

  static final _back = PictureCache<(WeekSwell, bool)>(6);

  /// All that lies behind the boat, and then what lies before it.
  void paintBehind(Canvas c) =>
      c.drawPicture(_back.of((this, true), _paintBehind));
  void paintBefore(Canvas c) =>
      c.drawPicture(_back.of((this, false), _paintBefore));

  bool get _dark => light.sky.isDark || light.lamps > .5;

  Color _sea(Color day, Color night) => mixed(
    day,
    night,
    light.sky.isDark ? .62 + .38 * light.lamps : .75 * light.lamps,
  );

  Path _water(Offset Function(double u) at) {
    final path = Path()..moveTo(-days.step * .8 - 12, deep + 4);
    // Past both edges, because the far swells stand a little to the side.
    final over = days.step * .4 + 6;
    for (var u = -over; u <= width + over; u += 2.5) {
      final point = at(u);
      path.lineTo(point.dx, point.dy);
    }
    return path
      ..lineTo(width + days.step * .8 + 12, deep + 4)
      ..close();
  }

  void _paintBehind(Canvas c) {
    final far = mixed(
      _sea(const Color(0xFF8FC4D3), const Color(0xFF5A6A9A)),
      light.sky.bottom,
      .35,
    );
    c.drawRect(
      Rect.fromLTRB(-4, -.5, width + 4, deep),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, deep * .7), [
          far,
          _sea(const Color(0xFF3E97AE), const Color(0xFF34477A)),
        ]),
    );
    // Light on the water, longer the nearer it is.
    final random = math.Random(5);
    final glints = Path();
    for (var i = 0; i < width ~/ 5; i++) {
      final y = 2.5 + math.pow(random.nextDouble(), 1.5) * deep * .5;
      final x = random.nextDouble() * width;
      glints
        ..moveTo(x, y)
        ..lineTo(x + 3 + y * .34, y);
    }
    c.drawPath(
      glints,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..color = mixed(
          light.sky.light,
          Colors.white,
          .5,
        ).withValues(alpha: _dark ? .26 : .55),
    );
    // Two swells further out carry the same week, smaller and a little late.
    for (final (shift, height, down, day, night) in const [
      (.34, .42, -.16, Color(0xFF66B0BF), Color(0xFF45588C)),
      (-.22, .68, -.05, Color(0xFF3F96AE), Color(0xFF35487C)),
    ]) {
      final path = _water(
        (u) =>
            surface(u, height: height, down: deep * down) -
            Offset(
              shift * days.step,
              math.sin(u * .034 + shift * 9) * deep * .02,
            ),
      );
      c
        ..drawPath(
          path.shift(const Offset(0, -1.4)),
          Paint()
            ..color = mixed(
              _white,
              light.sky.bottom,
              .2,
            ).withValues(alpha: _dark ? .22 : .5),
        )
        ..drawPath(path, Paint()..color = _sea(day, night));
    }
  }

  void _paintBefore(Canvas c) {
    // Sheets of paper, each a little lower and calmer than the one behind it.
    for (final (down, height, day, night) in const [
      (0.0, 1.0, Color(0xFF2A8099), Color(0xFF2A3C6F)),
      (.085, .93, Color(0xFF226C89), Color(0xFF233361)),
      (.20, .80, Color(0xFF1B5877), Color(0xFF1C2A53)),
      (.36, .60, Color(0xFF164763), Color(0xFF172245)),
    ]) {
      c.drawPath(
        _water((u) => surface(u, height: height, down: deep * down)),
        Paint()..color = _sea(day, night),
      );
    }
    // Where the water stands high it breaks, on the side that it runs to. The
    // foam is a thread up to the crest, and falls over from there.
    final foam = Path(), drops = <Offset>[];
    final threads = <(Path, double)>[];
    final random = math.Random(8);
    for (final (i, center) in days.centers.indexed) {
      final high = days.heights[i];
      if (high < .3) continue;

      final step = days.step;
      final thread = Path();
      for (var n = 0; n <= 20; n++) {
        final point = surface(center + step * high * (-.42 + .46 * n / 20));
        n == 0
            ? thread.moveTo(point.dx, point.dy)
            : thread.lineTo(point.dx, point.dy);
      }
      threads.add((thread, .8 + 1.2 * high));

      final from = center - step * .05, to = center + step * (.12 + .34 * high);
      final top = <Offset>[], under = <Offset>[];
      const steps = 48;
      for (var n = 0; n <= steps; n++) {
        final t = n / steps;
        final point = surface(from + (to - from) * t);
        // Round tongues that hang into the wave, long at first, then short.
        final tongues = .45 + .55 * math.sin(t * math.pi * 4.5).abs();
        final body = math.sin(math.pi * math.pow(t, .62)) * tongues;
        top.add(point - const Offset(0, .9));
        under.add(
          point + Offset(-step * .13 * high * body, deep * .115 * high * body),
        );
      }
      foam.addPolygon([...top, ...under.reversed], true);
      for (var n = 0; n < (high * 6).round(); n++) {
        final point = surface(center + random.nextDouble() * (to - center));
        drops.add(
          point +
              Offset(
                4 + random.nextDouble() * 8,
                -1 - random.nextDouble() * deep * .06 * high,
              ),
        );
      }
    }
    final white = Paint()
      ..color = mixed(_white, light.sky.shade, _dark ? .22 : .02);
    for (final (thread, wide) in threads) {
      c.drawPath(
        thread,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = wide
          ..strokeCap = StrokeCap.round
          ..color = white.color,
      );
    }
    c
      ..drawPath(foam, white)
      ..drawPoints(
        ui.PointMode.points,
        drops,
        Paint()
          ..strokeWidth = 1.7
          ..strokeCap = StrokeCap.round
          ..color = white.color,
      );
  }

  /// A small sailing boat, with its middle at [x] on the water.
  void paintBoat(Canvas c, double x, {double scale = 1}) {
    final s = scale;
    final before = surface(x - 9 * s), after = surface(x + 9 * s);
    final middle = (before + after) / 2;
    c
      ..save()
      ..translate(middle.dx, middle.dy - 1.2 * s)
      ..rotate((after - before).direction * .8)
      ..scale(s);
    Paint on(Color own) => Paint()..color = light.on(own);
    Paint lit(Color own) => Paint()..color = light.lit(own);
    c
      // The mainsail, with the light on it and a seam.
      ..drawPath(
        Path()
          ..moveTo(1.2, -32)
          ..quadraticBezierTo(17, -14, 15.4, -4.6)
          ..lineTo(1.2, -4)
          ..close(),
        lit(const Color(0xFFFFF9EC)),
      )
      ..drawPath(
        Path()
          ..moveTo(1.2, -20)
          ..quadraticBezierTo(8, -18.6, 12.7, -18)
          ..quadraticBezierTo(14.4, -14, 15, -10.4)
          ..quadraticBezierTo(8, -11.6, 1.2, -12)
          ..close(),
        on(const Color(0xFFF2B544)),
      )
      // The jib.
      ..drawPath(
        Path()
          ..moveTo(-.8, -29)
          ..quadraticBezierTo(-4.4, -13, -13.4, -4.4)
          ..lineTo(-.8, -4)
          ..close(),
        lit(const Color(0xFFD8644B)),
      )
      ..drawRect(
        const Rect.fromLTRB(-.6, -33, .6, 0),
        on(const Color(0xFF5B4632)),
      )
      ..drawPath(
        Path()
          ..moveTo(-16, -2.2)
          ..lineTo(17.4, -2.2)
          ..quadraticBezierTo(15.4, 3.6, 10.6, 5)
          ..lineTo(-10.4, 5)
          ..quadraticBezierTo(-14.6, 3, -16, -2.2)
          ..close(),
        on(const Color(0xFF17324F)),
      )
      ..drawRect(
        const Rect.fromLTRB(-15.8, -2.6, 17.2, -1.2),
        lit(const Color(0xFFFFF3D9)),
      )
      ..restore();
    if (light.lamps > .4) {
      paintGlow(
        c,
        middle - Offset(0, 8 * s),
        22 * s,
        16 * s,
        lampWarm,
        .55 * light.lamps,
      );
    }
  }

  @override
  bool operator ==(Object other) =>
      other is WeekSwell &&
      other.days == days &&
      other.light == light &&
      other.width == width &&
      other.deep == deep;

  @override
  int get hashCode => Object.hash(days, light, width, deep);
}
