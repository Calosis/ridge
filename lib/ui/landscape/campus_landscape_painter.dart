import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/campus/campus_weather.dart';
import 'campus_sky.dart';
import 'ridge_line.dart';

class CampusLandscapePainter extends CustomPainter {
  CampusLandscapePainter({
    required this.sky,
    required this.date,
    required this.canvas,
    required this.parallax,
    required this.rise,
    required this.pull,
    required this.weather,
  });

  final CampusSky sky;
  final CampusWeatherKind? weather;
  final DateTime date;
  final Color canvas;
  final double parallax;
  final double rise;
  final double pull;

  @override
  void paint(Canvas c, Size size) {
    final rect = Offset.zero & size;
    c.save();
    c.clipRect(rect);
    c.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [sky.top, sky.mid, sky.bottom],
          stops: const [0, .55, 1],
        ).createShader(rect),
    );
    _paintSunOrMoon(c, size);
    _paintClouds(c, size);
    final mh = math.min(146.0, size.height * .43);
    c.translate(0, size.height - mh);
    c.scale(size.width / 400, mh / 100);
    final back = Path()
      ..moveTo(-5, 74)
      ..cubicTo(48, 65, 62, 56, 91, 53)
      ..cubicTo(133, 46, 156, 24, 186, 29)
      ..cubicTo(233, 23, 264, 15, 293, 19)
      ..cubicTo(341, 22, 366, 37, 405, 47)
      ..lineTo(405, 105)
      ..lineTo(-5, 105)
      ..close();
    c.save();
    c.translate(0, parallax * .12);
    c.drawPath(back, Paint()..color = sky.back.withValues(alpha: .65));
    c.restore();
    final ridge = mountainContour()
      ..lineTo(410, 106)
      ..lineTo(-10, 106)
      ..close();
    c.drawPath(
      ridge,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [sky.ridge, Color.lerp(sky.ridge, sky.top, .3)!],
        ).createShader(const Rect.fromLTWH(0, 0, 400, 100)),
    );
    // Broad, quiet sandstone faces rather than repeated cracks or grid lines.
    c.save();
    c.clipPath(ridge);
    final shade = Color.lerp(sky.ridge, sky.top, .32)!;
    final light = Color.lerp(sky.ridge, sky.bottom, .12)!;
    final peakFace = Path()
      ..moveTo(116, 10)
      ..cubicTo(114, 32, 119, 41, 107, 61)
      ..cubicTo(100, 74, 87, 86, 76, 101)
      ..lineTo(153, 101)
      ..cubicTo(139, 74, 124, 51, 126, 25)
      ..lineTo(116, 10)
      ..close();
    c.drawPath(peakFace, Paint()..color = light);
    final tableFace = Path()
      ..moveTo(218, 26)
      ..cubicTo(214, 43, 210, 63, 190, 87)
      ..lineTo(326, 100)
      ..cubicTo(319, 72, 317, 48, 318, 24)
      ..close();
    c.drawPath(
      tableFace,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [light, sky.ridge],
        ).createShader(const Rect.fromLTWH(190, 24, 138, 76)),
    );
    for (final x in [239.0, 277.0, 311.0]) {
      final face = Path()
        ..moveTo(x, 24)
        ..cubicTo(x - 2, 45, x + 1, 59, x - 13, 83)
        ..lineTo(x + 7, 90)
        ..cubicTo(x + 10, 61, x + 6, 42, x + 4, 24)
        ..close();
      c.drawPath(
        face,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [shade.withValues(alpha: .55), shade.withValues(alpha: 0)],
          ).createShader(Rect.fromLTWH(x - 13, 24, 30, 66)),
      );
    }
    final shoulder = Path()
      ..moveTo(321, 24)
      ..cubicTo(331, 52, 327, 65, 340, 83)
      ..lineTo(410, 100)
      ..lineTo(410, 35)
      ..close();
    c.drawPath(shoulder, Paint()..color = shade.withValues(alpha: .5));
    c.restore();
    _paintMountainMist(c);
    // Separate foreground foothills create depth instead of duplicating the peak.
    final foot = Path()
      ..moveTo(-5, 91)
      ..cubicTo(47, 88, 67, 80, 105, 79)
      ..cubicTo(146, 78, 158, 88, 198, 81)
      ..cubicTo(242, 71, 255, 76, 294, 78)
      ..cubicTo(345, 82, 370, 90, 405, 86)
      ..lineTo(405, 110)
      ..lineTo(-5, 110)
      ..close();
    final near = Path()
      ..moveTo(-10, 96)
      ..cubicTo(45, 89, 84, 80, 131, 87)
      ..cubicTo(188, 98, 221, 80, 266, 85)
      ..cubicTo(328, 91, 369, 84, 410, 91)
      ..lineTo(410, 110)
      ..lineTo(-10, 110)
      ..close();
    c.drawPath(near, Paint()..color = Color.lerp(sky.ridge, canvas, .38)!);
    c.drawPath(foot, Paint()..color = canvas);
    c.restore();
    c.save();
    c.clipRect(rect);
    _paintPrecipitation(c, size);
    c.restore();
  }

  void _paintSunOrMoon(Canvas c, Size size) {
    final visibility = switch (weather) {
      null || CampusWeatherKind.clear => 1.0,
      CampusWeatherKind.partlyCloudy => .8,
      CampusWeatherKind.fog => .15,
      _ => 0.0,
    };
    if (visibility == 0) return;

    final solar = capeTownSun(date);
    final hour = date.hour + date.minute / 60;
    final day = hour >= solar.rise && hour <= solar.set;
    final t = day
        ? (hour - solar.rise) / (solar.set - solar.rise)
        : ((hour - solar.set + 24) % 24) / (24 - (solar.set - solar.rise));
    final center = Offset(
      size.width * (.76 + t * .16),
      size.height * (.60 - math.sin(t * math.pi) * .22) +
          parallax * .5 +
          (1 - rise) * 75 -
          pull * .55,
    );
    final glowRadius = size.height * .19;
    if (visibility < 1) {
      // Group the overlapping glow and disc only when fading them together.
      c.saveLayer(
        Rect.fromCircle(center: center, radius: math.max(glowRadius, 13) + 1),
        Paint()..color = Colors.white.withValues(alpha: visibility),
      );
    }
    c.drawCircle(
      center,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [sky.sun.withValues(alpha: .3), sky.sun.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: glowRadius)),
    );
    if (day) {
      c.drawCircle(center, 13, Paint()..color = sky.sun);
    } else {
      c.save();
      c.translate(center.dx, center.dy);
      c.drawPath(_moon, Paint()..color = sky.sun);
      c.restore();
    }
    if (visibility < 1) c.restore();
  }

  static final _moon = Path.combine(
    PathOperation.difference,
    Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 11)),
    Path()..addOval(Rect.fromCircle(center: const Offset(6, -4), radius: 10)),
  );

  // Flattened, layered cloud forms keep the illustration calm and graphic.
  void _cloud(Canvas c, Offset origin, double scale, Color color) {
    c.save();
    c.translate(origin.dx, origin.dy);
    c.scale(scale);
    final path = Path()
      ..moveTo(-80, 14)
      ..cubicTo(-63, 12, -57, 2, -36, 5)
      ..cubicTo(-24, -7, -1, -9, 15, -1)
      ..cubicTo(36, -6, 51, 2, 57, 7)
      ..cubicTo(78, 5, 88, 12, 103, 15)
      ..cubicTo(65, 23, -45, 25, -80, 14)
      ..close();
    c.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(const Rect.fromLTWH(-80, -8, 183, 34)),
    );
    c.restore();
  }

  void _paintClouds(Canvas c, Size size) {
    final cover = weather?.cloudCover ?? 0;
    if (cover == 0) return;

    final light = sky.text.computeLuminance() < .5;
    final storm = weather == CampusWeatherKind.thunderstorm;
    final color = light
        ? Color.lerp(
            const Color(0xfff3f4f0),
            const Color(0xff596e87),
            storm ? .7 : .1,
          )!
        : const Color(0xff61748d);
    final scale = size.width / 400;
    _cloud(
      c,
      Offset(size.width * .79, size.height * .31),
      scale * 1.15,
      color.withValues(alpha: .85 * cover),
    );
    _cloud(
      c,
      Offset(size.width * 1.01, size.height * .48),
      scale * .85,
      color.withValues(alpha: .7 * cover),
    );
    if (cover >= .7) {
      _cloud(
        c,
        Offset(size.width * .47, size.height * .12),
        scale * 2.2,
        color.withValues(alpha: .4),
      );
      _cloud(
        c,
        Offset(size.width * .70, size.height * .40),
        scale * 1.5,
        color.withValues(alpha: .6),
      );
    }
    if (storm) {
      final bolt = Path()
        ..moveTo(size.width * .85, size.height * .43)
        ..lineTo(size.width * .82, size.height * .50)
        ..lineTo(size.width * .85, size.height * .49)
        ..lineTo(size.width * .81, size.height * .58);
      c.drawPath(
        bolt,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xffffe9bc).withValues(alpha: .85),
      );
    }
  }

  void _paintMountainMist(Canvas c) {
    final cover = weather?.cloudCover ?? 0;
    if (cover < .7) return;

    final fog = weather == CampusWeatherKind.fog;
    final color = Color.lerp(sky.bottom, Colors.white, .2)!;
    // A soft tablecloth drapes over the plateau without obscuring its outline.
    final tablecloth = Path()
      ..moveTo(176, 32)
      ..cubicTo(199, 29, 212, 21, 239, 22)
      ..cubicTo(268, 18, 291, 22, 318, 23)
      ..cubicTo(335, 23, 341, 33, 353, 40)
      ..cubicTo(323, 33, 298, 40, 270, 36)
      ..cubicTo(235, 33, 210, 42, 176, 32)
      ..close();
    c.drawPath(
      tablecloth,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: fog ? .7 : .45),
            color.withValues(alpha: 0),
          ],
        ).createShader(const Rect.fromLTWH(176, 20, 177, 24)),
    );

    if (fog) {
      for (final y in [53.0, 72.0]) {
        final band = Rect.fromLTWH(-10, y - 8, 420, 25);
        c.drawRect(
          band,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: 0),
                color.withValues(alpha: .48),
                color.withValues(alpha: 0),
              ],
            ).createShader(band),
        );
      }
    }
  }

  void _paintPrecipitation(Canvas c, Size size) {
    final snow = weather == CampusWeatherKind.snow;
    final drizzle = weather == CampusWeatherKind.drizzle;
    if (!snow &&
        !drizzle &&
        weather != CampusWeatherKind.rain &&
        weather != CampusWeatherKind.thunderstorm) {
      return;
    }

    final paint = Paint()
      ..color = (snow ? Colors.white : Color.lerp(sky.ridge, sky.text, .4)!)
          .withValues(alpha: snow ? .7 : .35)
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    // Rain is composed on the open right side, leaving the greeting clear.
    final count = drizzle ? 12 : 25;
    for (var i = 0; i < count; i++) {
      final x = size.width * (.56 + ((i * 37) % 43) / 100);
      final y = size.height * (.43 + ((i * 19) % 35) / 100);
      if (snow) {
        c.drawCircle(Offset(x, y), i.isEven ? 1.5 : 1, paint);
      } else {
        c.drawLine(
          Offset(x, y),
          Offset(x - (drizzle ? 2 : 3), y + (drizzle ? 4 : 8)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CampusLandscapePainter old) =>
      old.weather != weather ||
      old.date != date ||
      old.canvas != canvas ||
      old.sky != sky ||
      old.parallax != parallax ||
      old.rise != rise ||
      old.pull != pull;
}
