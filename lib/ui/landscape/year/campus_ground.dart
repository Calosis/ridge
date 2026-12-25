part of 'year_ground.dart';

/// A term: the hall over its steps. The creepers on its wings are green in
/// summer, red in autumn and bare in winter.
class CampusGround extends YearGround {
  const CampusGround(super.light, this.season);

  final CapeSeason season;

  Color get _lawn => switch (season) {
    CapeSeason.summer => const Color(0xFF9DA864),
    CapeSeason.autumn => const Color(0xFF93A05C),
    CapeSeason.winter => const Color(0xFF4F9660),
    CapeSeason.spring => const Color(0xFF69AC62),
  };

  Color get _oak => switch (season) {
    CapeSeason.summer => const Color(0xFF3F6B50),
    CapeSeason.autumn => const Color(0xFFC9752F),
    CapeSeason.winter => const Color(0xFF3F6B50),
    CapeSeason.spring => const Color(0xFF5B9A55),
  };

  @override
  void paint(Canvas c, double w, double deep, double m) {
    const foot = 13.0;
    c.drawPath(
      land(w, deep, const [-3, -12, -7, -13, -5]),
      Paint()..color = far(const Color(0xFF5F8F76), .22),
    );
    _trees(c, w, m, foot);
    c.drawPath(
      land(w, deep, [foot - 2, foot + 1, foot + 3, foot + 1, foot - 3]),
      on(_lawn),
    );
    CampusHall.house(
      c,
      m,
      foot,
      land: on,
      pane: late ? lit(const Color(0xFFFFD58C)) : on(const Color(0xFF55708A)),
      ivy: (corner, inwards) => _ivy(c, corner, inwards),
    );
    if (late) {
      paintGlow(c, Offset(m, foot - 16), 56, 36, lampWarm, .5 * light.lamps);
    }
    c.drawPath(
      land(w, deep, [foot + 6, foot + 9, foot + 8, foot + 10, foot + 5]),
      Paint()..color = mixed(light.on(_lawn), Colors.white, .07),
    );
    final count = ((deep - foot) / 4.2).ceil() + 1;
    CampusHall.steps(c, m, foot, land: on, count: count);
    _lawnNear(c, w, deep, m, foot);
  }

  void _trees(Canvas c, double w, double m, double foot) {
    final green = PaperTrees()
      ..cypress(m - 64, foot + 4, 38, 3)
      ..cypress(m + 66, foot + 4, 41, 7);
    // One by one or in twos and threes, never in a row.
    final random = math.Random(21);
    void pines(double from, double to, double step) {
      for (var x = from; step > 0 ? x < to : x > to; x += step) {
        final seed = random.nextInt(90);
        green.pine(x, foot + 2, 38 + random.nextDouble() * 9, seed);
        if (random.nextDouble() > .55) x += step * 1.2;
      }
    }

    pines(m - 150, -30, -62);
    pines(m + 126, w + 30, 64);
    green.paint(c, light, far: .06);
    if (season == CapeSeason.winter) {
      for (final (x, high, seed) in [
        (m - 88, 36.0, 6),
        (m + 92, 38.0, 9),
        (m - 116, 30.0, 12),
      ]) {
        _bare(c, Offset(x, foot + 5), high, seed);
      }
      return;
    }
    PaperTrees()
      ..oak(m - 88, foot + 5, 31, 6)
      ..oak(m + 92, foot + 5, 33, 9)
      ..oak(m - 116, foot + 6, 35, 12)
      ..paint(c, light, leaf: _oak);
  }

  /// An oak in July.
  void _bare(Canvas c, Offset at, double high, int seed) {
    final random = math.Random(seed);
    final wood = <double, Path>{};
    void grow(Offset from, double turn, double long, double wide, int left) {
      final to = from + Offset(math.sin(turn), -math.cos(turn)) * long;
      (wood[wide] ??= Path())
        ..moveTo(from.dx, from.dy)
        ..lineTo(to.dx, to.dy);
      if (left == 0) return;
      for (final side in const [-1, 1]) {
        grow(
          to,
          turn + side * (.32 + random.nextDouble() * .3),
          long * (.66 + random.nextDouble() * .14),
          wide * .62,
          left - 1,
        );
      }
    }

    grow(at, (random.nextDouble() - .5) * .1, high * .3, high * .075, 4);
    for (final MapEntry(key: wide, value: path) in wood.entries) {
      c.drawPath(path, line(const Color(0xFF6E5A4C), wide));
    }
  }

  void _ivy(Canvas c, Offset corner, double inwards) {
    final random = math.Random(inwards > 0 ? 9 : 4);
    if (season == CapeSeason.winter) {
      final stems = Path();
      for (var i = 0; i < 7; i++) {
        var at = corner + Offset(inwards * (1 + i * 3.1), 0);
        stems.moveTo(at.dx, at.dy);
        for (var up = 0; up < 5 - i ~/ 2; up++) {
          at += Offset((random.nextDouble() - .4) * 3.4 * inwards, -6.4);
          stems.lineTo(at.dx, at.dy);
        }
      }
      c.drawPath(stems, line(const Color(0xFF8A6F5A), .7));
      return;
    }
    final leaves = switch (season) {
      CapeSeason.autumn => const [
        Color(0xFFA32F2B),
        Color(0xFFC9452F),
        Color(0xFFDF7A3A),
      ],
      CapeSeason.spring => const [
        Color(0xFF4F9A55),
        Color(0xFF6FB463),
        Color(0xFF93C776),
      ],
      _ => const [Color(0xFF3F7A55), Color(0xFF4E8A63), Color(0xFF67A072)],
    };
    for (final (i, color) in leaves.indexed) {
      final patch = Path();
      for (var n = 0; n < 26 - i * 7; n++) {
        final across = random.nextDouble();
        patch.addOval(
          Rect.fromCircle(
            center:
                corner +
                Offset(
                  inwards * across * 21,
                  -random.nextDouble() * 35 * (1 - across * .62),
                ),
            radius: 2.9 - i * .5,
          ),
        );
      }
      c.drawPath(patch, on(color));
    }
  }

  void _lawnNear(Canvas c, double w, double deep, double m, double foot) {
    final random = math.Random(17);
    // Beside the steps, further out the nearer it is.
    Iterable<(Offset, double)> spots(int count) sync* {
      for (var i = 0; i < count; i++) {
        final y = foot + 11 + (deep - foot - 10) * random.nextDouble();
        final free = 39 + (y - foot) * .82;
        final x = random.nextDouble() * w;
        if ((x - m).abs() > free) yield (Offset(x, y), .6 + (y - foot) / 40);
      }
    }

    switch (season) {
      case CapeSeason.autumn:
        for (final color in const [
          Color(0xFFB8432E),
          Color(0xFFE08A3C),
          Color(0xFFE9B650),
        ]) {
          for (final (at, size) in spots(w ~/ 7)) {
            c
              ..save()
              ..translate(at.dx, at.dy)
              ..rotate(random.nextDouble() * 3)
              ..drawOval(
                Rect.fromCenter(
                  center: Offset.zero,
                  width: 3.4 * size,
                  height: 1.9 * size,
                ),
                on(color),
              )
              ..restore();
          }
        }
      case CapeSeason.spring:
        for (final color in const [Color(0xFFFFFBEF), Color(0xFFF7C948)]) {
          for (final (at, size) in spots(w ~/ 5)) {
            c.drawCircle(at, 1.05 * size, on(color));
          }
        }
      case CapeSeason.winter || CapeSeason.summer:
        final blades = Path();
        for (final (at, size) in spots(w ~/ 3)) {
          blades
            ..moveTo(at.dx, at.dy)
            ..lineTo(at.dx + .9 * size, at.dy - 2.6 * size);
        }
        c.drawPath(blades, line(mixed(_lawn, const Color(0xFF2F5A3E), .4), .8));
    }
  }
}
