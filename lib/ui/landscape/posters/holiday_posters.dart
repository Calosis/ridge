import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../paper_trees.dart';
import 'poster_scene.dart';

/// A public holiday outside: the mountain in the morning, and in front of it
/// what belongs to that day.
abstract class _HolidayScene extends PosterScene {
  const _HolidayScene(super.poster, {required super.dark});

  @override
  bool get light => !late;

  void _outside(Canvas c, double w) {
    sky(
      c,
      w,
      116,
      day: const [Color(0xFFB4D6E8), Color(0xFFE2EBDD), Color(0xFFF7E0B8)],
    );
    mountain(c, w, 116, 38, const Color(0xFF93A6BC));
    hill(c, w, 107, -6, const Color(0xFFA3BFA2));
  }

  void _box(
    Canvas c,
    double left,
    double top,
    double right,
    double bottom,
    double r,
    Paint paint,
  ) => c.drawRRect(
    RRect.fromLTRBR(left, top, right, bottom, Radius.circular(r)),
    paint,
  );
}

/// Freedom Day: the flag in the wind.
class FlagPoster extends _HolidayScene {
  const FlagPoster(super.poster, {required super.dark});

  static const _wide = 78.0;

  @override
  void paint(Canvas c, double w, double m) {
    _outside(c, w);
    hill(c, w, 126, 6, const Color(0xFF6E9C84));
    hill(c, w, 141, -4, const Color(0xFF4F8468));
    final x = clear(m) - 32;
    c
      ..drawRect(
        Rect.fromLTRB(x - 3.4, 40, x - .8, posterHeight),
        fill(const Color(0xFFF1E9DA)),
      )
      ..drawRect(
        Rect.fromLTRB(x - 1.7, 40, x - .8, posterHeight),
        fill(const Color(0xFFC9BDA8)),
      )
      ..drawCircle(Offset(x - 2.1, 38.6), 2.6, fill(const Color(0xFFE9B24A)));
    // As it is laid down: 90 by 60, the green a fifth of the height and with
    // its borders a third.
    void band(double h, Color color) => _part(c, x, [
      Offset.zero,
      Offset(1.8028 * h, 0),
      Offset(45 + .3028 * h, 30 - h),
      Offset(90, 30 - h),
      Offset(90, 30 + h),
      Offset(45 + .3028 * h, 30 + h),
      Offset(1.8028 * h, 60),
      const Offset(0, 60),
      Offset(0, 60 - 1.2019 * h),
      Offset(45 - 1.8028 * h, 30),
      Offset(0, 1.2019 * h),
    ], color);
    void hoist(double h, Color color) => _part(c, x, [
      Offset(0, 1.2019 * h),
      Offset(45 - 1.8028 * h, 30),
      Offset(0, 60 - 1.2019 * h),
    ], color);
    void field(double from, Color color) => _part(c, x, [
      Offset(0, from),
      Offset(90, from),
      Offset(90, from + 30),
      Offset(0, from + 30),
    ], color);
    field(0, const Color(0xFFE03C31));
    field(30, const Color(0xFF00237B));
    band(10, const Color(0xFFFFFFFF));
    hoist(0, const Color(0xFFFFB915));
    hoist(10, const Color(0xFF12100E));
    band(6, const Color(0xFF007749));
    // The folds.
    for (final (from, to, tone) in const [
      (.16, .40, Colors.black),
      (.44, .62, Colors.white),
      (.66, .92, Colors.black),
    ]) {
      c.drawPath(
        _hanging(x, [
          Offset(from * 90, 0),
          Offset(to * 90, 0),
          Offset(to * 90, 60),
          Offset(from * 90, 60),
        ]),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x + from * _wide, 0),
            Offset(x + to * _wide, 0),
            [
              tone.withValues(alpha: 0),
              tone.withValues(alpha: .17),
              tone.withValues(alpha: 0),
            ],
            const [0, .5, 1],
          ),
      );
    }
  }

  void _part(Canvas c, double x, List<Offset> points, Color color) =>
      c.drawPath(_hanging(x, points), fill(color));

  /// [points] of the flat flag on the one that hangs in the wind.
  Path _hanging(double x, List<Offset> points) {
    final shape = <Offset>[];
    for (final (i, from) in points.indexed) {
      final to = points[(i + 1) % points.length];
      final steps = math.max(1, (to - from).distance ~/ 4);
      for (var s = 0; s < steps; s++) {
        final p = Offset.lerp(from, to, s / steps)!;
        final along = p.dx / 90;
        shape.add(
          Offset(
            x + along * _wide,
            45 +
                p.dy * _wide / 90 +
                math.sin(along * math.pi * 2.1 + .3) *
                    4.6 *
                    along.clamp(.16, 1) +
                along * 3,
          ),
        );
      }
    }
    return Path()..addPolygon(shape, true);
  }
}

/// Workers' Day: the tools are down.
class ToolsPoster extends _HolidayScene {
  const ToolsPoster(super.poster, {required super.dark});

  @override
  void paint(Canvas c, double w, double m) {
    _outside(c, w);
    hill(c, w, 119, 5, const Color(0xFF7FA58A));
    // A workbench in the open.
    c
      ..drawRect(
        Rect.fromLTRB(0, 131, w, posterHeight),
        fill(const Color(0xFF9A6A41)),
      )
      ..drawRect(Rect.fromLTRB(0, 128, w, 133), fill(const Color(0xFFC58D57)));
    final x = clear(m);
    _box(c, x - 33, 126, x + 37, 132, 2, posterShadow);
    c.drawPath(
      Path()
        ..moveTo(x - 13, 101)
        ..lineTo(x - 13, 94)
        ..lineTo(x + 17, 94)
        ..lineTo(x + 17, 101),
      line(const Color(0xFF24344A), 3.2),
    );
    _box(c, x - 32, 100, x + 36, 129, 3, fill(const Color(0xFFC6503B)));
    _box(c, x - 32, 100, x + 36, 109, 3, fill(const Color(0xFFDB6A50)));
    c.drawRect(
      Rect.fromLTRB(x - 32, 108.4, x + 36, 109.8),
      fill(const Color(0xFF9B3A2B)),
    );
    for (final at in [x - 20, x + 19]) {
      _box(c, at, 105, at + 6, 114, 1.4, fill(const Color(0xFFE9DFCB)));
    }
    _hat(c, Offset(x + 2, 100));
    _spanner(c, Offset(x + 48, 131));
  }

  /// A hard hat from the side, [at] the middle of its rim.
  void _hat(Canvas c, Offset at) {
    final shell = Path()
      ..moveTo(-24, 0)
      ..cubicTo(-25, -31, 21, -34, 23, 0)
      ..close();
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..drawPath(shell, fill(const Color(0xFFF2B32F)))
      ..save()
      ..clipPath(shell)
      ..drawPath(
        Path()
          ..moveTo(8, -30)
          ..cubicTo(20, -22, 18, -8, 17, 2)
          ..lineTo(30, 2)
          ..lineTo(30, -34)
          ..close(),
        fill(const Color(0xFFD9932A)),
      )
      ..restore()
      // The ridge over the middle, and the rim with its peak.
      ..drawPath(
        Path()
          ..moveTo(-8, -1)
          ..cubicTo(-10, -14, -7, -24, -3, -26.6)
          ..lineTo(3, -26.8)
          ..cubicTo(7, -22, 9, -14, 7, -1)
          ..close(),
        fill(const Color(0xFFFFCB57)),
      )
      ..drawPath(
        Path()
          ..moveTo(-27, 1.6)
          ..cubicTo(-20, -4, 14, -4.4, 26, -2)
          ..quadraticBezierTo(37, .6, 36, 3)
          ..cubicTo(26, 2, -14, 1.6, -26, 4)
          ..close(),
        fill(const Color(0xFFE6A128)),
      )
      ..restore();
  }

  /// It leans on the end of the box.
  void _spanner(Canvas c, Offset foot) {
    final steel = fill(const Color(0xFFDDE5EA));
    c
      ..save()
      ..translate(foot.dx, foot.dy)
      ..rotate(-1.9)
      ..drawRect(const Rect.fromLTRB(0, -2, 26, 2), steel)
      ..drawPath(
        Path.combine(
          PathOperation.difference,
          Path()
            ..addOval(Rect.fromCircle(center: const Offset(29, 0), radius: 6)),
          Path()..addRect(const Rect.fromLTRB(29, -2.4, 40, 2.4)),
        ),
        steel,
      )
      ..restore();
  }
}

/// Family Day: a picnic on the grass.
class PicnicPoster extends _HolidayScene {
  const PicnicPoster(super.poster, {required super.dark});

  @override
  void paint(Canvas c, double w, double m) {
    _outside(c, w);
    final x = clear(m);
    PaperTrees()
      ..pine(x + 52, 121, 46, 5)
      ..pine(x - 72, 118, 26, 8)
      ..paint(c, outside);
    hill(c, w, 116, 5, const Color(0xFF86B07C));
    hill(c, w, 142, -3, const Color(0xFF6E9F6C));
    // The blanket, with its checks running away from us.
    Offset on(double along, double near) =>
        Offset(x + 3 + (along - .5) * (66 + near * 34), 121 + near * 23);
    void piece(double a, double b, double from, double to, Paint paint) =>
        shape(c, [on(a, from), on(b, from), on(b, to), on(a, to)], paint);
    final red = Paint()
      ..color = own(const Color(0xFFD0563F)).withValues(alpha: .62);
    piece(0, 1, 0, 1, fill(const Color(0xFFFBF1DE)));
    for (var i = 0; i < 9; i += 2) {
      piece(i / 9, (i + 1) / 9, 0, 1, red);
    }
    for (var i = 0; i < 5; i += 2) {
      piece(0, 1, i / 5, (i + 1) / 5, red);
    }
    _basket(c, Offset(x - 1, 134));
    // Something to drink, and an apple.
    _box(c, x + 28, 108, x + 37, 134, 2.6, fill(const Color(0xFF2B7A78)));
    _box(c, x + 29, 101, x + 36, 109, 1.6, fill(const Color(0xFFE9DFCB)));
    c
      ..drawRect(
        Rect.fromLTRB(x + 28, 115, x + 37, 118),
        fill(const Color(0xFFF2B544)),
      )
      ..drawCircle(Offset(x - 33, 134), 4.4, fill(const Color(0xFF9CB84A)))
      ..drawLine(
        Offset(x - 33, 130),
        Offset(x - 32, 127.4),
        line(const Color(0xFF6B4524), 1),
      );
  }

  void _basket(Canvas c, Offset foot) {
    c
      ..save()
      ..translate(foot.dx, foot.dy)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: 54, height: 7),
        posterShadow,
      )
      ..drawPath(
        Path()
          ..moveTo(-18, -22)
          ..cubicTo(-17, -50, 17, -50, 18, -22),
        line(const Color(0xFF8C5A2F), 3),
      )
      // A loaf looks out.
      ..save()
      ..translate(7, -23)
      ..rotate(-.42);
    _box(c, -6, -5.4, 22, 5, 5, fill(const Color(0xFFD9964C)));
    for (final at in const [2.0, 8.0, 14.0]) {
      c.drawLine(
        Offset(at, -3.6),
        Offset(at + 2.6, .4),
        line(const Color(0xFFF3CF93), 1.4),
      );
    }
    c.restore();
    final body = Path()
      ..addPolygon(const [
        Offset(-24, -22),
        Offset(24, -22),
        Offset(19.5, 0),
        Offset(-19.5, 0),
      ], true);
    // Wicker: every second row between those of the first.
    final weave = Path();
    for (var row = 0; row < 5; row++) {
      for (var i = -5; i < 5; i++) {
        final x = i * 6 + (row.isEven ? 0.0 : 3.0);
        weave
          ..moveTo(x, -18.6 + row * 4.4)
          ..lineTo(x + 4, -18.6 + row * 4.4);
      }
    }
    c
      ..drawPath(body, fill(const Color(0xFFC58D4E)))
      ..save()
      ..clipPath(body)
      ..drawPath(weave, line(const Color(0xFF9A6533), 1.5))
      ..restore();
    _box(c, -26, -25, 26, -20, 2.4, fill(const Color(0xFFA9713B)));
    // The cloth hangs over the edge.
    shape(c, const [
      Offset(-21, -26),
      Offset(-2, -26),
      Offset(-7, -11),
      Offset(-12, -14),
      Offset(-17, -10),
    ], fill(const Color(0xFFFFF7E6)));
    c.restore();
  }
}

/// Heritage Day: the braai is on.
class BraaiPoster extends _HolidayScene {
  const BraaiPoster(super.poster, {required super.dark});

  @override
  void paint(Canvas c, double w, double m) {
    _outside(c, w);
    hill(c, w, 117, 5, const Color(0xFF86B07C));
    hill(c, w, 140, -4, const Color(0xFF6E9F6C));
    c
      ..save()
      ..translate(clear(m), 100);
    // Smoke, blown to the right.
    for (final (x, y, r, strength) in const [
      (5.0, -16.0, 8.0, .42),
      (13.0, -29.0, 10.0, .32),
      (25.0, -42.0, 12.0, .22),
      (41.0, -53.0, 14.0, .13),
    ]) {
      c.drawCircle(
        Offset(x, y),
        r,
        Paint()
          ..color = Colors.white.withValues(
            alpha: dark ? strength * .5 : strength,
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }
    final leg = line(const Color(0xFF24344A), 2.6);
    c
      ..drawOval(
        Rect.fromCenter(center: const Offset(3, 45), width: 70, height: 7),
        posterShadow,
      )
      ..drawLine(const Offset(-16, 16), const Offset(-25, 45), leg)
      ..drawLine(const Offset(16, 16), const Offset(25, 45), leg)
      ..drawLine(const Offset(0, 18), const Offset(0, 43), leg)
      // The kettle, and the light on its side.
      ..drawPath(
        Path()
          ..moveTo(-38, 0)
          ..cubicTo(-36, 30, 36, 30, 38, 0)
          ..close(),
        fill(const Color(0xFF2C3E57)),
      )
      ..drawPath(
        Path()
          ..moveTo(10, 21.6)
          ..cubicTo(27, 19, 37, 11, 38, 0)
          ..lineTo(30, 0)
          ..cubicTo(29, 9, 22, 17, 10, 21.6)
          ..close(),
        fill(const Color(0xFF3F5573)),
      );
    // From here on as flat as its rim.
    const flat = .35;
    final coals = Rect.fromCircle(center: Offset.zero, radius: 36);
    c
      ..save()
      ..scale(1, flat)
      ..drawCircle(Offset.zero, 39, fill(const Color(0xFF42587A)))
      ..drawCircle(
        Offset.zero,
        36,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            36,
            const [Color(0xFFFFB347), Color(0xFFE2602C), Color(0xFF5A2320)],
            const [0, .5, 1],
          ),
      )
      ..clipPath(Path()..addOval(coals));
    for (var i = -8; i <= 8; i++) {
      c.drawRect(
        Rect.fromLTRB(i * 4.4 - .5, -36, i * 4.4 + .5, 36),
        fill(const Color(0xFF39404E)),
      );
    }
    c.restore();
    // A coil of boerewors, and two sosaties.
    final coil = Path();
    for (var i = 0; i <= 90; i++) {
      final turn = i / 90 * math.pi * 5;
      final far = 3 + turn * .86;
      final at = Offset(
        -11 + math.cos(turn) * far,
        -1.5 + math.sin(turn) * far * .40,
      );
      i == 0 ? coil.moveTo(at.dx, at.dy) : coil.lineTo(at.dx, at.dy);
    }
    c
      ..drawPath(
        coil.shift(const Offset(0, 1)),
        line(const Color(0xFF4E1D14), 3.6),
      )
      ..drawPath(coil, line(const Color(0xFFA6492F), 2.9))
      ..drawPath(
        coil.shift(const Offset(-.2, -.7)),
        line(const Color(0xFFCB7048), .8),
      );
    for (final (y, long) in const [(-4.6, 21.0), (2.6, 24.0)]) {
      c.drawLine(
        Offset(6, y),
        Offset(9 + long, y - 1.4),
        line(const Color(0xFFE9CE9C), 1),
      );
      for (var i = 0; i < 4; i++) {
        final x = 10.5 + i * 4.6;
        _box(
          c,
          x - 2,
          y - i * .3 - 2.2,
          x + 2,
          y - i * .3 + 2.2,
          1.2,
          fill(i.isEven ? const Color(0xFF9C4A2C) : const Color(0xFFE9B33F)),
        );
      }
    }
    c.restore();
  }
}
