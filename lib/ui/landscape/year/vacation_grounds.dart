part of 'year_ground.dart';

/// The summer vacation: the beach across the bay, from where the mountain looks
/// as it does in this picture.
class BeachGround extends YearGround {
  const BeachGround(super.light);

  static const _red = Color(0xFFD0563F), _cream = Color(0xFFFFF5DE);

  @override
  void paint(Canvas c, double w, double deep, double m) {
    final surf = deep * .40;
    c.drawRect(
      Rect.fromLTRB(-2, -.4, w + 2, deep),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, surf + 6), [
          mixed(light.on(const Color(0xFF8FC4D3)), light.sky.bottom, .35),
          light.on(const Color(0xFF2F89A2)),
        ]),
    );
    final random = math.Random(5);
    // Light on the water, longer the nearer it is.
    final glints = Path();
    for (var i = 0; i < w ~/ 5; i++) {
      final y = 1.6 + math.pow(random.nextDouble(), 1.4) * (surf - 4);
      final x = random.nextDouble() * w;
      glints
        ..moveTo(x, y)
        ..lineTo(x + 2 + y * .5, y);
    }
    c.drawPath(
      glints,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7
        ..strokeCap = StrokeCap.round
        ..color = mixed(
          light.sky.light,
          Colors.white,
          .5,
        ).withValues(alpha: light.sky.isDark ? .28 : .55),
    );
    if (!late) {
      _kite(
        c,
        Offset(m + 34, -49),
        11,
        const Color(0xFFF2B544),
        Offset(m - 2, 5),
      );
      _kite(c, Offset(m - 58, -30), 7, _red, Offset(m - 84, 4));
    }
    // The last wave, the wet sand, and the dry sand.
    double edge(double x, double phase) =>
        math.sin(x * .034 + phase) * 1.8 + math.sin(x * .011 + phase) * 2.2;
    Path beach(double y, double phase) {
      final path = Path()..moveTo(-2, deep + 2);
      for (var x = -2.0; x <= w + 6; x += 6) {
        path.lineTo(x, y + edge(x, phase));
      }
      return path
        ..lineTo(w + 8, deep + 2)
        ..close();
    }

    final foam = lit(
      mixed(light.on(const Color(0xFFFFFEF8)), Colors.white, .1),
    );
    c
      ..drawPath(beach(surf - 5.4, 2.1), foam)
      ..drawPath(
        beach(surf - 3.6, 2.4),
        Paint()..color = light.on(const Color(0xFF6FB5BF)),
      )
      ..drawPath(beach(surf - .8, .6), foam)
      ..drawPath(beach(surf + 1.2, .8), on(const Color(0xFFC7A97C)))
      ..drawPath(beach(surf + 5.4, 1.1), on(const Color(0xFFEBD3A6)));
    final grains = <Offset>[
      for (var i = 0; i < w ~/ 3; i++)
        Offset(
          random.nextDouble() * w,
          surf + 10 + random.nextDouble() * (deep - surf - 10),
        ),
    ];
    c.drawPoints(
      ui.PointMode.points,
      grains,
      Paint()
        ..strokeWidth = .8
        ..strokeCap = StrokeCap.round
        ..color = light.on(const Color(0xFFC9A873)),
    );

    final floor = deep - math.max(6, deep * .18);
    _towel(c, Offset(m + 6, floor), 1);
    _parasol(c, Offset(m - 12, floor - 3), 27, -.13);
    _board(c, Offset(m + 52, floor + 1), 45, .10);
    if (late) _lantern(c, Offset(m + 30, floor));
  }

  void _parasol(Canvas c, Offset foot, double r, double lean) {
    final high = r * 1.72;
    c
      ..drawOval(
        Rect.fromCenter(
          center: foot + Offset(r * .5, 2),
          width: r * 2.1,
          height: r * .3,
        ),
        shadow,
      )
      ..save()
      ..translate(foot.dx, foot.dy)
      ..rotate(lean)
      ..drawRect(Rect.fromLTRB(-.9, -high, .9, 0), on(const Color(0xFFF1E3C8)))
      ..translate(0, -high + r * .18);
    const count = 7;
    final top = Offset(0, -r * .74);
    // On the rim of a shallow bowl.
    Offset rim(double i) {
      final x = -math.cos(i / count * math.pi);
      return Offset(x * r, (1 - x * x) * r * .16);
    }

    for (var i = 0; i < count; i++) {
      final a = rim(i.toDouble()), b = rim(i + 1);
      final low = (a + b) / 2 + Offset(0, r * .1);
      final color = i.isEven ? _red : _cream;
      c.drawPath(
        Path()
          ..moveTo(top.dx, top.dy)
          ..quadraticBezierTo(a.dx * .98, top.dy * .78, a.dx, a.dy)
          ..quadraticBezierTo(low.dx, low.dy, b.dx, b.dy)
          ..quadraticBezierTo(b.dx * .98, top.dy * .78, top.dx, top.dy)
          ..close(),
        Paint()
          ..color = i > count / 2 + .5
              ? light.shaded(color, .12)
              : light.lit(color),
      );
    }
    c
      ..drawCircle(top, 1.4, on(const Color(0xFFF1E3C8)))
      ..restore();
  }

  void _towel(Canvas c, Offset at, double s) {
    Offset on2(double along, double across) =>
        at + Offset(along * 46 * s - across * 7 * s, across * 7.4 * s);
    void band(double from, double to, Color color) => shape(c, [
      on2(from, 0),
      on2(to, 0),
      on2(to, 1),
      on2(from, 1),
    ], on(color));
    band(0, 1, const Color(0xFF2C5690));
    for (final x in const [.08, .84]) {
      band(x, x + .08, _cream);
    }
    // A book, face down.
    c.drawPath(
      Path()
        ..moveTo(on2(.44, .2).dx, on2(.44, .2).dy)
        ..lineTo(on2(.56, -.28).dx, on2(.56, -.28).dy)
        ..lineTo(on2(.70, .2).dx, on2(.70, .2).dy)
        ..lineTo(on2(.70, .62).dx, on2(.70, .62).dy)
        ..lineTo(on2(.56, .14).dx, on2(.56, .14).dy)
        ..lineTo(on2(.44, .62).dx, on2(.44, .62).dy)
        ..close(),
      on(const Color(0xFFF2B544)),
    );
  }

  void _board(Canvas c, Offset foot, double long, double lean) {
    c
      ..drawOval(
        Rect.fromCenter(
          center: foot + const Offset(7, 1),
          width: 22,
          height: 3.4,
        ),
        shadow,
      )
      ..save()
      ..translate(foot.dx, foot.dy)
      ..rotate(lean);
    final body = Path()
      ..moveTo(-4, 1)
      ..cubicTo(-7.4, -long * .3, -6.6, -long * .72, 0, -long)
      ..cubicTo(6.6, -long * .72, 7.4, -long * .3, 4, 1)
      ..close();
    c
      ..drawPath(body, Paint()..color = light.lit(const Color(0xFFFFF3D9)))
      ..clipPath(body)
      ..drawRect(
        Rect.fromLTRB(-9, -long * .42, 9, -long * .30),
        on(const Color(0xFF2B7A78)),
      )
      ..drawRect(
        Rect.fromLTRB(-9, -long * .27, 9, -long * .22),
        on(const Color(0xFFF2B544)),
      )
      ..drawRect(
        Rect.fromLTRB(-.35, -long, .35, 1),
        on(const Color(0xFFC9A873)),
      )
      ..restore();
  }

  void _lantern(Canvas c, Offset at) {
    paintGlow(c, at + const Offset(0, -4), 40, 18, lampWarm, .7);
    c
      ..drawRRect(
        RRect.fromLTRBR(
          at.dx - 3,
          at.dy - 9,
          at.dx + 3,
          at.dy,
          const Radius.circular(1.4),
        ),
        lit(const Color(0xFFFFE3A6)),
      )
      ..drawRect(
        Rect.fromLTRB(at.dx - 3.6, at.dy - 10.4, at.dx + 3.6, at.dy - 8.6),
        on(const Color(0xFF3A3F4F)),
      )
      ..drawRect(
        Rect.fromLTRB(at.dx - 3.6, at.dy - 1.2, at.dx + 3.6, at.dy + .6),
        on(const Color(0xFF3A3F4F)),
      );
  }

  /// A kitesurfer at [rider], as there are on every windy day in that bay.
  void _kite(Canvas c, Offset at, double r, Color color, Offset rider) {
    const tilt = .42;
    final body = rider + Offset(-r * .02, -r * .30);
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(tilt);
    Path bow(double thick) => Path()
      ..moveTo(-r, r * .5)
      ..cubicTo(-r * .9, -r * .62, r * .9, -r * .62, r, r * .5)
      ..cubicTo(
        r * .74,
        -r * .62 + r * thick,
        -r * .74,
        -r * .62 + r * thick,
        -r,
        r * .5,
      )
      ..close();
    c
      ..drawPath(bow(.62), Paint()..color = light.lit(color))
      ..drawPath(bow(.24), on(_cream))
      ..restore();
    Offset tip(double side) =>
        at +
        Offset(
          side * r * math.cos(tilt) - r * .5 * math.sin(tilt),
          side * r * math.sin(tilt) + r * .5 * math.cos(tilt),
        );

    final strings = Paint()
      ..strokeWidth = .35
      ..color = light.shaded(const Color(0xFF3A4A5C)).withValues(alpha: .55);
    final dark = on(const Color(0xFF24344A));
    c
      ..drawLine(tip(-1), body, strings)
      ..drawLine(tip(1), body, strings)
      // Leaning back against it, on a board with its wake.
      ..drawLine(
        body,
        rider + Offset(-r * .22, 0),
        Paint()
          ..strokeWidth = r * .15
          ..strokeCap = StrokeCap.round
          ..color = dark.color,
      )
      ..drawCircle(body + Offset(-r * .03, -r * .12), r * .085, dark)
      ..drawLine(
        rider + Offset(-r * .5, r * .02),
        rider + Offset(r * .1, r * .08),
        Paint()
          ..strokeWidth = r * .11
          ..strokeCap = StrokeCap.round
          ..color = light.on(_red),
      )
      ..drawLine(
        rider + Offset(-r * 1.7, r * .16),
        rider + Offset(-r * .4, r * .1),
        Paint()
          ..strokeWidth = r * .1
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: .7),
      );
  }
}

/// The vacation in autumn: the vineyards have turned, and a farmhouse with a
/// Cape Dutch gable stands under its oaks.
class VineyardGround extends YearGround {
  const VineyardGround(super.light);

  @override
  void paint(Canvas c, double w, double deep, double m) {
    c
      ..drawPath(
        land(w, deep, const [-9, -14, -6, -10, -13]),
        Paint()..color = far(const Color(0xFF6D8C74), .30),
      )
      ..drawPath(
        land(w, deep, const [-1, -5, -2, -5, -3]),
        Paint()..color = far(const Color(0xFFB99A52), .12),
      );
    _farm(c, m + 26, 4);
    c.drawPath(
      land(w, deep, const [3, 4, 5, 4, 3]),
      on(const Color(0xFF9C9355)),
    );
    // The rows run together at a place behind the house.
    final random = math.Random(3);
    const leaves = [
      Color(0xFFC4532E),
      Color(0xFFE0A03A),
      Color(0xFFD9772F),
      Color(0xFFB9A23F),
      Color(0xFFE4B54C),
      Color(0xFFA9402D),
    ];
    final eye = Offset(m - 26, -5);
    Offset at(double x, double t) => Offset.lerp(eye, Offset(x, deep + 8), t)!;
    final rows = (w / 30).ceil() + 6;
    for (var i = -rows; i <= rows; i++) {
      final x = eye.dx + i * 34.0;
      final color = leaves[(i + 600) % leaves.length];
      final from = (9 / (deep + 13)).clamp(0.0, 1.0);
      // Far away they are only stripes. Nearer they are leafy.
      final dark = Path(), bright = Path();
      for (var t = from; t < 1.05; t += .012 + t * .022) {
        final p = at(x, t);
        if (p.dx < -20 || p.dx > w + 20) continue;
        final r = 7.6 * t;
        dark.addOval(
          Rect.fromCenter(
            center: p + Offset((random.nextDouble() - .5) * r * .5, -r * .5),
            width: r * 2,
            height: r * 1.7,
          ),
        );
        bright.addOval(
          Rect.fromCenter(
            center:
                p +
                Offset(
                  (random.nextDouble() - .62) * r,
                  -r * (.8 + random.nextDouble() * .35),
                ),
            width: r * 1.15,
            height: r * .8,
          ),
        );
      }
      c
        ..drawPath(
          dark.shift(const Offset(1.4, 1.6)),
          Paint()..color = light.shaded(const Color(0xFF6E6A3A), .2),
        )
        ..drawPath(dark, Paint()..color = light.shaded(color, .24))
        ..drawPath(bright, Paint()..color = light.lit(color));
    }
  }

  void _farm(Canvas c, double x, double foot) {
    PaperTrees()
      ..oak(x - 40, foot + 1, 30, 5)
      ..oak(x + 41, foot + 1, 34, 14)
      ..oak(x + 60, foot + 2, 25, 8)
      ..paint(c, light, leaf: const Color(0xFFCB7A32));
    final wall = on(const Color(0xFFFBF4E6));
    c
      ..drawRect(Rect.fromLTRB(x - 29, foot - 11, x + 29, foot), wall)
      ..drawPath(
        Path()..addPolygon([
          Offset(x - 31, foot - 10.4),
          Offset(x - 26, foot - 22),
          Offset(x + 26, foot - 22),
          Offset(x + 31, foot - 10.4),
        ], true),
        on(const Color(0xFF8E7655)),
      )
      ..drawRect(
        Rect.fromLTRB(x - 26, foot - 22.6, x + 26, foot - 21.2),
        on(const Color(0xFFEFE4CD)),
      );
    for (final end in const [-1.0, 1.0]) {
      c.drawRect(
        Rect.fromCenter(
          center: Offset(x + end * 25, foot - 23.5),
          width: 3.4,
          height: 6,
        ),
        wall,
      );
    }
    // The gable, with its curls.
    Path half(double s) => Path()
      ..moveTo(x, foot - 11)
      ..lineTo(x + s * 9.4, foot - 11)
      ..cubicTo(
        x + s * 9.6,
        foot - 15,
        x + s * 6,
        foot - 15,
        x + s * 6.6,
        foot - 19,
      )
      ..cubicTo(
        x + s * 7.2,
        foot - 22,
        x + s * 3.8,
        foot - 21.6,
        x + s * 3.8,
        foot - 24,
      )
      ..quadraticBezierTo(x + s * 3, foot - 27.4, x, foot - 27.8)
      ..close();
    c
      ..drawPath(half(-1), wall)
      ..drawPath(half(1), shaded(const Color(0xFFFBF4E6), .06))
      ..drawRect(Rect.fromLTRB(x - 9.4, foot - 11.4, x + 9.4, foot), wall);
    final glass = late
        ? lit(const Color(0xFFFFD58C))
        : on(const Color(0xFF4D6276));
    final shutter = on(const Color(0xFF2F5F4C));
    void window(double at, double y, double half, double high) {
      c
        ..drawRect(
          Rect.fromLTRB(at - half * 2, y, at + half * 2, y + high),
          shutter,
        )
        ..drawRect(Rect.fromLTRB(at - half, y, at + half, y + high), glass);
    }

    for (final at in [x - 21.0, x - 13.6, x + 13.6, x + 21.0]) {
      window(at, foot - 8.6, 1.2, 5);
    }
    window(x, foot - 20.4, 1.1, 4.6);
    c.drawRect(Rect.fromLTRB(x - 1.9, foot - 7.6, x + 1.9, foot), shutter);
  }
}

/// The vacation in winter: everything is green, and the arum lilies stand in
/// the wet grass.
class ArumGround extends YearGround {
  const ArumGround(super.light);

  @override
  void paint(Canvas c, double w, double deep, double m) {
    c
      ..drawPath(
        land(w, deep, const [-6, -13, -5, -11, -8]),
        Paint()..color = far(const Color(0xFF5B8F72), .32),
      )
      ..drawPath(
        land(w, deep, const [2, -3, 1, -4, 0]),
        Paint()..color = far(const Color(0xFF4F9164), .10),
      );
    final trees = PaperTrees();
    for (var x = m - 122; x < w + 20; x += 78) {
      trees.pine(x, 4, 34 + x % 8, x.abs().round() + 3);
    }
    trees.paint(c, light, far: .12);
    c.drawPath(
      land(w, deep, const [6, 9, 7, 9, 6]),
      on(const Color(0xFF58A268)),
    );
    // Water stands in the grass, with the sky in it.
    final pool = Rect.fromCenter(
      center: Offset(m - 64, 16 + (deep - 36) * .25),
      width: 118,
      height: 9 + (deep - 36) * .12,
    );
    c
      ..drawOval(pool.inflate(1.4), on(const Color(0xFF3F7F55)))
      ..drawOval(
        pool,
        Paint()
          ..shader = ui.Gradient.linear(pool.topCenter, pool.bottomCenter, [
            mixed(light.sky.bottom, light.sky.back, .25),
            mixed(light.sky.mid, light.sky.back, .35),
          ]),
      );
    for (final (x, r) in [(-22.0, 9.0), (14.0, 13.0), (34.0, 7.0)]) {
      c.drawOval(
        Rect.fromCenter(
          center: pool.center + Offset(x, x.sign * 1.2),
          width: r * 2,
          height: r * .42,
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7
          ..color = Colors.white.withValues(alpha: .45),
      );
    }
    c.drawPath(
      land(w, deep, [
        deep * .72, deep * .66, deep * .78, deep * .60, deep * .66, //
      ]),
      on(const Color(0xFF3F8A56)),
    );
    _grass(c, w, deep);
    final s = 1 + (deep - 36) / 60;
    for (final (x, y, size, lean) in [
      (m - 96, 5.0, 10.0, -.14),
      (m - 74, 1.0, 8.0, .16),
      (m + 74, 6.0, 12.0, .16),
      (m - 14, 5.0, 13.0, -.20),
      (m + 44, -2.0, 15.0, .14),
      (m + 14, -10.0, 18.0, -.03),
      for (var x = m + 128; x < w + 20; x += 66) (x, 6.0, 11.0, .1),
    ]) {
      _arum(c, Offset(x, deep * .5 + y * s - size * .3), size * s, lean, deep);
    }
  }

  void _grass(Canvas c, double w, double deep) {
    final random = math.Random(8);
    for (final (color, lift) in const [
      (Color(0xFF2F7049), .62),
      (Color(0xFF5BA86C), .74),
    ]) {
      final blades = Path();
      for (var x = -4.0; x < w + 6; x += 3.6) {
        final lean = (random.nextDouble() - .5) * 9;
        final top = deep * (lift + random.nextDouble() * .16);
        blades
          ..moveTo(x, deep + 1)
          ..quadraticBezierTo(x + lean * .1, (top + deep) / 2, x + lean, top);
      }
      c.drawPath(blades, line(color, 1.3));
    }
  }

  /// One flower, [far] high: a white cone, turned open around its yellow
  /// finger, on a long stem.
  void _arum(Canvas c, Offset at, double far, double lean, double ground) {
    final foot = Offset(at.dx - lean * 40, ground + 3);
    for (final (side, long, color) in [
      (-1.0, 1.25, const Color(0xFF2C6E48)),
      (1.0, 1.05, const Color(0xFF3F8B58)),
    ]) {
      _leaf(c, foot + Offset(side * far * .2, 0), side, far * long, color);
    }
    c
      ..drawPath(
        Path()
          ..moveTo(foot.dx, foot.dy)
          ..quadraticBezierTo(
            foot.dx + lean * 8,
            (foot.dy + at.dy) / 2,
            at.dx,
            at.dy + far * .5,
          ),
        line(const Color(0xFF3D8453), far * .14),
      )
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(lean);
    final f = far;
    // The back of the cone, which ends in a point that curls over.
    c
      ..drawPath(
        Path()
          ..moveTo(0, f * .62)
          ..cubicTo(-f * .20, f * .30, -f * .62, f * .02, -f * .52, -f * .34)
          ..cubicTo(-f * .42, -f * .62, -f * .06, -f * .60, f * .20, -f * .92)
          ..cubicTo(f * .24, -f * .62, f * .58, -f * .56, f * .56, -f * .24)
          ..cubicTo(f * .54, f * .08, f * .18, f * .32, 0, f * .62)
          ..close(),
        Paint()..color = light.lit(const Color(0xFFFFFDF6)),
      )
      // The inside, a little darker towards the throat.
      ..drawPath(
        Path()
          ..moveTo(-f * .38, -f * .26)
          ..cubicTo(-f * .26, -f * .50, f * .30, -f * .52, f * .42, -f * .22)
          ..cubicTo(f * .32, f * .02, f * .10, f * .14, 0, f * .20)
          ..cubicTo(-f * .12, f * .12, -f * .32, f * .0, -f * .38, -f * .26)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, -f * .5), Offset(0, f * .2), [
            light.on(const Color(0xFFF4F1E2)),
            light.on(const Color(0xFFCFD3B4)),
          ]),
      )
      ..drawLine(
        Offset(f * .01, f * .10),
        Offset(f * .07, -f * .40),
        line(const Color(0xFFF0B429), f * .13),
      )
      // The front closes over it.
      ..drawPath(
        Path()
          ..moveTo(0, f * .62)
          ..cubicTo(-f * .20, f * .30, -f * .62, f * .02, -f * .52, -f * .34)
          ..cubicTo(-f * .44, -f * .08, -f * .14, f * .08, f * .04, f * .10)
          ..cubicTo(f * .22, f * .06, f * .46, -f * .04, f * .56, -f * .24)
          ..cubicTo(f * .54, f * .08, f * .18, f * .32, 0, f * .62)
          ..close(),
        Paint()..color = light.on(const Color(0xFFFFFCF2)),
      )
      ..restore();
  }

  /// Shaped like the head of an arrow.
  void _leaf(Canvas c, Offset foot, double side, double long, Color color) {
    c
      ..save()
      ..translate(foot.dx, foot.dy)
      ..rotate(side * .42)
      ..drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(0, -long * .55)
          ..cubicTo(
            -long * .34,
            -long * .38,
            -long * .36,
            -long * .9,
            0,
            -long * 1.6,
          )
          ..cubicTo(
            long * .36,
            -long * .9,
            long * .34,
            -long * .38,
            0,
            -long * .55,
          ),
        on(color),
      )
      ..drawLine(
        Offset(0, -long * .5),
        Offset(0, -long * 1.4),
        line(mixed(color, Colors.white, .2), .7),
      )
      ..restore();
  }
}

/// The vacation in spring: the daisies are out.
class DaisyGround extends YearGround {
  const DaisyGround(super.light);

  static const _colors = [
    Color(0xFFF08A2C),
    Color(0xFFFFF9EE),
    Color(0xFFF7C23E),
    Color(0xFFF08A2C),
  ];

  @override
  void paint(Canvas c, double w, double deep, double m) {
    c
      ..drawPath(
        land(w, deep, const [-8, -5, -12, -7, -12]),
        Paint()..color = far(const Color(0xFF6F9F82), .32),
      )
      ..drawPath(
        land(w, deep, const [0, 2, -2, 1, -3]),
        Paint()..color = far(const Color(0xFF7DB06A), .08),
      );
    final trees = PaperTrees();
    for (var x = m - 70; x < w + 20; x += 104) {
      trees.pine(x, 3, 32 + x % 6, x.abs().round() + 5);
    }
    trees.paint(c, light, far: .10);
    c.drawPath(
      land(w, deep, const [5, 6, 4, 6, 4]),
      on(const Color(0xFF6CA85A)),
    );
    final random = math.Random(12);
    // Far away the field is a haze of orange, then dots, then flowers.
    for (final (color, wide) in const [
      (Color(0xFFF2A145), 5.0),
      (Color(0xFFFFE9B8), 3.0),
    ]) {
      final haze = Path();
      for (var i = 0; i < w ~/ 4; i++) {
        final x = random.nextDouble() * w, y = 6 + random.nextDouble() * 4.5;
        haze.addOval(
          Rect.fromCenter(
            center: Offset(x, y),
            width: wide * (1 + random.nextDouble() * 1.6),
            height: .9,
          ),
        );
      }
      c.drawPath(haze, Paint()..color = far(color, .10));
    }
    for (final color in _colors) {
      final dots = Path();
      for (var i = 0; i < w ~/ 1.9; i++) {
        final t = math.pow(random.nextDouble(), 1.15).toDouble();
        final at = Offset(random.nextDouble() * w, 10 + t * (deep * .58 - 10));
        final r = .8 + t * 1.7;
        dots.addOval(
          Rect.fromCenter(center: at, width: r * 2, height: r * 1.3),
        );
      }
      c.drawPath(dots, on(color));
    }
    c.drawPath(
      land(w, deep, [
        deep * .74, deep * .66, deep * .72, deep * .64, deep * .70, //
      ]),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, deep * .62), Offset(0, deep), [
          light.on(const Color(0xFF55944E)),
          light.on(const Color(0xFF2F6B40)),
        ]),
    );
    final near = <(Offset, double, Color)>[
      for (var i = 0; i < w ~/ 13; i++)
        (
          Offset(
            (i + random.nextDouble() * .7) * 13,
            deep * (.56 + random.nextDouble() * .30),
          ),
          4.6 + random.nextDouble() * 2.4,
          _colors[random.nextInt(4)],
        ),
      (Offset(m - 26, deep * .60), 10.5, _colors[0]),
      (Offset(m + 34, deep * .50), 12.5, _colors[0]),
      (Offset(m + 4, deep * .70), 11.0, _colors[1]),
      (Offset(m + 62, deep * .78), 9.5, _colors[2]),
      (Offset(m - 58, deep * .82), 9.0, _colors[1]),
    ]..sort((a, b) => a.$1.dy.compareTo(b.$1.dy));
    for (final (at, r, color) in near) {
      _daisy(c, at, r, color, random, deep);
    }
  }

  /// Seen from a little above, with its dark ring.
  void _daisy(
    Canvas c,
    Offset at,
    double r,
    Color color,
    math.Random random,
    double ground,
  ) {
    c
      ..drawLine(
        at,
        Offset(at.dx + (random.nextDouble() - .5) * 5, ground + 2),
        line(const Color(0xFF3F7F48), r * .16),
      )
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate((random.nextDouble() - .5) * .3)
      ..scale(1, .74);
    const petals = 13;
    final turn = random.nextDouble();
    final under = Path(), over = Path();
    for (var i = 0; i < petals; i++) {
      final a = turn + i * 2 * math.pi / petals;
      final petal = Path()
        ..moveTo(0, -r * .2)
        ..cubicTo(-r * .27, -r * .5, -r * .22, -r * .98, 0, -r)
        ..cubicTo(r * .22, -r * .98, r * .27, -r * .5, 0, -r * .2)
        ..close();
      (i.isEven ? under : over).addPath(
        petal,
        Offset.zero,
        matrix4: (Matrix4.identity()..rotateZ(a)).storage,
      );
    }
    c
      ..drawPath(under, Paint()..color = light.shaded(color, .16))
      ..drawPath(over, Paint()..color = light.lit(color))
      ..drawCircle(Offset.zero, r * .34, on(const Color(0xFF5B3325)))
      ..drawCircle(
        Offset(-r * .02, -r * .04),
        r * .22,
        on(const Color(0xFFE9A62E)),
      )
      ..restore();
  }
}
