import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../campus_sky.dart';
import '../paper_trees.dart';
import '../scene_light.dart';
import 'poster_scene.dart';

/// Christmas: a table under a string of lights, on a summer evening.
class FestivePoster extends PosterScene {
  const FestivePoster(super.poster, {required super.dark});

  @override
  void paint(Canvas c, double w, double m) {
    final brightness = dark ? Brightness.dark : Brightness.light;
    final light = SceneLight(
      CampusSky.at(DateTime.utc(at.year, 12, 25, 20, 50))
          .forAppearance(brightness),
      1,
    );
    c.drawRect(
      Rect.fromLTRB(0, 0, w, 132),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, 118),
          [
            own(const Color(0xFF13294C)),
            own(const Color(0xFF2A4F80)),
            own(const Color(0xFF8A7CA0)),
            own(const Color(0xFFF0B083)),
          ],
          const [0, .46, .8, 1],
        ),
    );
    final random = math.Random(8);
    for (final size in const [1.0, 1.7]) {
      stars(
        c,
        [
          for (var i = 0; i < w ~/ (size > 1 ? 22 : 8); i++)
            Offset(
              random.nextDouble() * w,
              4 + math.pow(random.nextDouble(), 1.3) * 62,
            ),
        ],
        size,
        size > 1 ? .9 : .55,
      );
    }
    // The Southern Cross.
    for (final (x, y, r) in const [
      (0.0, 0.0, 1.5),
      (2.0, 23.0, 1.7),
      (-9.0, 9.0, 1.4),
      (8.0, 7.0, 1.2),
      (5.0, 12.0, .7),
    ]) {
      c.drawCircle(Offset(w - 34 + x, 12 + y), r, lit(const Color(0xFFFFF7E4)));
    }
    mountain(c, w, 127, 50, const Color(0xFF3A5276));
    final lamps = <Offset>[
      for (var i = 0; i < w ~/ 5; i++)
        Offset(random.nextDouble() * w, 118 + random.nextDouble() * 5),
    ];
    c
      ..drawPoints(
        ui.PointMode.points,
        lamps,
        Paint()
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round
          ..color = lampWarm.withValues(alpha: .8),
      )
      ..drawPath(
        Path()
          ..moveTo(0, 126)
          ..quadraticBezierTo(w * .5, 118, w, 127)
          ..lineTo(w, posterHeight)
          ..lineTo(0, posterHeight)
          ..close(),
        fill(const Color(0xFF1F3B3A)),
      );
    paintGlow(c, Offset(m - 8, 136), 86, 17, lampWarm, .5);
    final right = w - 17;
    PaperTrees()
      ..pine(right, 147, 88, 7)
      ..pine(10, 143, 48, 23)
      ..paint(c, light);

    // The table.
    final l = m - 46, r = m + 26;
    c
      ..drawPath(
        Path()..addPolygon([
          Offset(l, 126),
          Offset(r, 126),
          Offset(r + 4, 141),
          Offset(l - 4, 141),
        ], true),
        lit(own(const Color(0xFFF7E8CB))),
      )
      ..drawRect(Rect.fromLTRB(l, 125, r, 127.4), lit(const Color(0xFFFFF6E2)))
      ..drawRect(
        Rect.fromLTRB(l + 3, 141, l + 5, 147),
        fill(const Color(0xFF5A4038)),
      )
      ..drawRect(
        Rect.fromLTRB(r - 5, 141, r - 3, 147),
        fill(const Color(0xFF5A4038)),
      );
    final folds = Paint()
      ..strokeWidth = .8
      ..color = const Color(0x22503018);
    for (var x = l + 8; x < r; x += 11) {
      c.drawLine(Offset(x, 128), Offset(x - (m - x) * .04, 141), folds);
    }
    // A bowl of fruit, a jug, two candles and glasses.
    for (final (x, y, color) in const [
      (-14.0, 119.6, Color(0xFFE28A3B)),
      (-8.6, 118.8, Color(0xFFC8453C)),
      (-3.4, 119.8, Color(0xFFE9B44A)),
      (-11.0, 116.0, Color(0xFFD9653F)),
      (-6.0, 115.4, Color(0xFF86A55B)),
    ]) {
      c.drawCircle(Offset(m + x - 2, y), 3.1, lit(color));
    }
    c
      ..drawPath(
        Path()
          ..moveTo(m - 22, 119.6)
          ..lineTo(m, 119.6)
          ..quadraticBezierTo(m - 2, 125.4, m - 11, 125.4)
          ..quadraticBezierTo(m - 20, 125.4, m - 22, 119.6)
          ..close(),
        lit(const Color(0xFF3F78A8)),
      )
      ..drawPath(
        Path()
          ..moveTo(m + 11, 125)
          ..lineTo(m + 9.5, 116)
          ..lineTo(m + 11, 112)
          ..lineTo(m + 16, 112)
          ..lineTo(m + 17.5, 116)
          ..lineTo(m + 16, 125)
          ..close(),
        lit(const Color(0xFFD8E6E8)),
      );
    for (final x in [m - 34.0, m + 4.5]) {
      paintGlow(c, Offset(x, 112), 11, 11, lampWarm, .9);
      c
        ..drawRect(
          Rect.fromLTRB(x - 1, 115.5, x + 1, 125),
          lit(const Color(0xFFFFF3DA)),
        )
        ..drawOval(
          Rect.fromCenter(center: Offset(x, 113), width: 2.2, height: 4.6),
          lit(const Color(0xFFFFD27A)),
        );
    }
    _festoon(c, Offset(14, 112), Offset(right - 9, 80), 15, w ~/ 15);
    _festoon(c, Offset(right - 9, 80), Offset(w + 16, 71), 3, 3);
  }

  void _festoon(Canvas c, Offset a, Offset b, double sag, int count) {
    Offset at(double t) =>
        Offset.lerp(a, b, t)! + Offset(0, 4 * sag * t * (1 - t));
    final rope = Path()..moveTo(a.dx, a.dy);
    for (var i = 1; i <= 20; i++) {
      rope.lineTo(at(i / 20).dx, at(i / 20).dy);
    }
    c.drawPath(
      rope,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9
        ..color = const Color(0xFF14202F),
    );
    const colors = [
      Color(0xFFFFE3A6),
      Color(0xFFFFB65C),
      Color(0xFFF08A6B),
      Color(0xFFFFE3A6),
      Color(0xFF9BD3B4),
      Color(0xFFA9CBF2),
    ];
    for (var i = 0; i < count; i++) {
      final bulb = at((i + .5) / count) + const Offset(0, 3.2);
      final color = colors[i % colors.length];
      paintGlow(c, bulb, 9.5, 9.5, color, .75);
      c.drawOval(
        Rect.fromCenter(center: bulb, width: 3.7, height: 4.8),
        Paint()..color = mixed(color, Colors.white, .25),
      );
    }
  }
}

/// New Year: midnight over the harbour.
class NewYearPoster extends PosterScene {
  const NewYearPoster(super.poster, {required super.dark});

  @override
  void paint(Canvas c, double w, double m) {
    c.drawRect(
      Rect.fromLTRB(0, 0, w, 112),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, 112),
          [
            own(const Color(0xFF0D1C3B)),
            own(const Color(0xFF233E72)),
            own(const Color(0xFF6A5C94)),
          ],
          const [0, .62, 1],
        ),
    );
    final random = math.Random(3);
    stars(
      c,
      [
        for (var i = 0; i < w ~/ 9; i++)
          Offset(random.nextDouble() * w, random.nextDouble() * 66),
      ],
      1,
      .5,
    );
    const gold = Color(0xFFFFD27A),
        rose = Color(0xFFF59AA8),
        mint = Color(0xFF9BE0CF);
    final bursts = [
      (Offset(math.max(m + 36, 173), 47), 27.0, gold),
      if (w > 190) (Offset(m - 13, 63), 16.0, rose),
      (Offset(w - 5, 82), 14.0, mint),
      if (w > 260) (Offset(m + 88, 34), 21.0, rose),
    ];
    for (final (at, far, color) in bursts) {
      paintGlow(c, at, far * 1.5, far * 1.5, color, .32);
    }
    mountain(c, w, 110, 38, const Color(0xFF2B4166));
    c.drawRect(
      Rect.fromLTRB(0, 109, w, posterHeight),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 109),
          const Offset(0, posterHeight),
          [own(const Color(0xFF3A4C7E)), own(const Color(0xFF122446))],
        ),
    );
    for (final (at, far, color) in bursts) {
      _burst(c, at, far, color, random);
      // And once more on the water.
      final lines = Path();
      for (var y = 115.0; y < 147; y += 4) {
        final wide = far * (.34 + random.nextDouble() * .5);
        lines
          ..moveTo(at.dx - wide + random.nextDouble() * 6, y)
          ..lineTo(at.dx + wide - random.nextDouble() * 6, y);
      }
      c.drawPath(
        lines,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: .34),
      );
    }
    // The lights of the city along the shore.
    for (final (color, wide, count) in [
      (lampWarm, 1.3, w ~/ 3.2),
      (const Color(0xFFFFF3D6), 1.9, w ~/ 13),
    ]) {
      c.drawPoints(
        ui.PointMode.points,
        [
          for (var i = 0; i < count; i++)
            Offset(
              random.nextDouble() * w,
              109.5 - math.pow(random.nextDouble(), 2.2) * 13,
            ),
        ],
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = wide
          ..color = color.withValues(alpha: .9),
      );
    }
    // A boat that came out to watch.
    final x = m - 42;
    shape(c, [
      Offset(x - 15, 129),
      Offset(x + 16, 129),
      Offset(x + 11, 135),
      Offset(x - 12, 135),
    ], fill(const Color(0xFF0C1830)));
    c
      ..drawRect(
        Rect.fromLTRB(x - 7, 123.6, x + 6, 129),
        fill(const Color(0xFF1B2C50)),
      )
      ..drawRect(Rect.fromLTRB(x - 5, 125, x - 2, 127.4), lit(lampNear))
      ..drawRect(Rect.fromLTRB(x + 1, 125, x + 4, 127.4), lit(lampNear))
      ..drawLine(
        Offset(x, 112),
        Offset(x, 124),
        line(const Color(0xFF0C1830), 1),
      );
    paintGlow(c, Offset(x, 112), 5, 5, lampNear, .8);
  }

  void _burst(
    Canvas c,
    Offset center,
    double far,
    Color color,
    math.Random random,
  ) {
    final rays = Path(), sparks = <Offset>[], inner = <Offset>[];
    const count = 18;
    for (var i = 0; i < count; i++) {
      final turn = i * 2 * math.pi / count + random.nextDouble() * .14;
      final long = far * (.84 + random.nextDouble() * .2);
      // They already begin to fall.
      Offset at(double t) =>
          center +
          Offset(math.cos(turn), math.sin(turn)) * (long * t) +
          Offset(0, far * .16 * t * t);
      rays
        ..moveTo(at(.34).dx, at(.34).dy)
        ..quadraticBezierTo(at(.66).dx, at(.66).dy, at(.9).dx, at(.9).dy);
      sparks.add(at(1));
      inner.add(at(.5));
    }
    Paint dots(double wide, Color color) => Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = wide
      ..color = color;
    c
      ..drawPath(
        rays,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: .72),
      )
      ..drawPoints(
        ui.PointMode.points,
        sparks,
        dots(2.4, mixed(color, Colors.white, .45)),
      )
      ..drawPoints(ui.PointMode.points, inner, dots(1.6, color))
      ..drawCircle(center, 2, lit(mixed(color, Colors.white, .7)));
  }
}

/// A public holiday: proteas on the slope, early on a day off.
class HolidayPoster extends PosterScene {
  const HolidayPoster(super.poster, {required super.dark});

  @override
  bool get light => !late;

  @override
  void paint(Canvas c, double w, double m) {
    sky(
      c,
      w,
      114,
      day: const [Color(0xFFC6DFE8), Color(0xFFF7E3C8), Color(0xFFF8CBA6)],
    );
    mountain(c, w, 116, 40, const Color(0xFF93A6BC));
    hill(c, w, 108, -7, const Color(0xFFA3BFA2));
    hill(c, w, 121, 8, const Color(0xFF6E9C84));
    // Reeds and pincushions between the large ones.
    final random = math.Random(11);
    final reeds = Path();
    for (var x = 3.0; x < w; x += 6.5) {
      final lean = (random.nextDouble() - .5) * 13;
      final top = 113 + random.nextDouble() * 16;
      reeds
        ..moveTo(x, posterHeight)
        ..quadraticBezierTo(x + lean * .2, 132, x + lean, top);
    }
    c.drawPath(
      reeds,
      line(late ? const Color(0xFF39584F) : const Color(0xFF4F7F62), 1.3),
    );
    hill(c, w, 139, 5, const Color(0xFF3F7560));
    for (final (x, y, far) in [
      (m - 88, 131.0, 6.5),
      (m - 68, 139.0, 5.0),
      (m + 30, 136.0, 6.0),
      if (w > 260) (m + 92, 128.0, 7.0),
      if (w > 260) (m - 128, 136.0, 6.0),
    ]) {
      _pincushion(c, Offset(x, y), far);
    }
    _protea(c, Offset(m - 38, 113), 17, -.16);
    _protea(c, Offset(m + 55, 104), 19, .2);
    _protea(c, Offset(m + 7, 84), 28, .03);
  }

  void _pincushion(Canvas c, Offset at, double far) {
    c.drawLine(
      at,
      Offset(at.dx + 1, posterHeight),
      line(const Color(0xFF4F6B45), 1.8),
    );
    final pins = Path();
    for (var i = 0; i <= 10; i++) {
      final turn = math.pi * (1.06 - i * .112);
      pins
        ..moveTo(at.dx, at.dy)
        ..lineTo(
          at.dx + math.cos(turn) * far,
          at.dy - math.sin(turn) * far * 1.06,
        );
    }
    c.drawPath(pins, line(const Color(0xFFE2793B), 1.5));
  }

  /// One flower seen from the side, [far] from its foot to the tips.
  void _protea(Canvas c, Offset at, double far, double lean) {
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..drawLine(
        Offset(0, far * .5),
        Offset(-lean * 60, posterHeight - at.dy + 4),
        line(const Color(0xFF66724A), far * .17),
      )
      ..rotate(lean);
    final foot = Offset(0, far * .62);
    // Leaves under the flower.
    for (final (turn, long, color) in const [
      (-2.05, 1.0, Color(0xFF4F7F66)),
      (2.0, 1.05, Color(0xFF5E9074)),
      (-1.72, .92, Color(0xFF6BA082)),
      (1.7, .9, Color(0xFF4F7F66)),
    ]) {
      _leaf(c, foot + Offset(0, far * .3), turn, far * long, far * .3, color);
    }
    void ring(int count, double wide, double long, double fat, Color color) {
      for (var i = 0; i < count; i++) {
        final turn = wide * (2 * i / (count - 1) - 1);
        _leaf(c, foot, turn, far * long, far * fat, color);
      }
    }

    ring(9, 1.24, 1.42, .34, const Color(0xFFB9445F));
    ring(8, 1.02, 1.5, .33, const Color(0xFFDB6F83));
    // The dome in the middle, soft like felt.
    final dome = Rect.fromCenter(
      center: Offset(0, -far * .02),
      width: far * 1.12,
      height: far * 1.22,
    );
    c.drawOval(dome, fill(const Color(0xFFF7DCCB)));
    final felt = Path();
    for (var i = -4; i <= 4; i++) {
      felt
        ..moveTo(i * far * .035, far * .4)
        ..quadraticBezierTo(
          i * far * .11,
          -far * .1,
          i * far * .1,
          -far * (.52 - i.abs() * .045),
        );
    }
    c.drawPath(felt, line(const Color(0xFFE3A89C), far * .035));
    ring(7, 1.16, 1.02, .34, const Color(0xFFE98D99));
    ring(6, .86, .76, .34, const Color(0xFFF3AFB2));
    c.restore();
  }

  /// A pointed petal or leaf from [foot], [turn] away from straight up.
  void _leaf(
    Canvas c,
    Offset foot,
    double turn,
    double long,
    double wide,
    Color color,
  ) {
    c
      ..save()
      ..translate(foot.dx, foot.dy)
      ..rotate(turn)
      ..drawPath(
        Path()
          ..moveTo(0, 0)
          ..cubicTo(-wide * .7, -long * .3, -wide * .55, -long * .72, 0, -long)
          ..cubicTo(wide * .55, -long * .72, wide * .7, -long * .3, 0, 0)
          ..close(),
        land(color),
      )
      ..restore();
  }
}

/// Sport: the track and the field below the mountain. Which game it is, nobody
/// can tell from this.
class SportPoster extends PosterScene {
  const SportPoster(super.poster, {required super.dark});

  @override
  bool get light => !late;

  @override
  void paint(Canvas c, double w, double m) {
    sky(
      c,
      w,
      103,
      day: const [Color(0xFFA9D2EA), Color(0xFFD3E8EE), Color(0xFFF6EBD0)],
    );
    mountain(c, w, 103, 31, const Color(0xFF8AA2BC));
    PaperTrees()
      ..oak(m - 74, 104, 15, 5)
      ..oak(m - 52, 104, 19, 8)
      ..oak(m - 27, 104, 15, 2)
      ..pine(m + 2, 104, 23, 11)
      ..oak(m + 27, 104, 17, 9)
      ..oak(w - 6, 104, 20, 4)
      ..oak(m - 108, 104, 18, 13)
      ..oak(m - 134, 104, 15, 3)
      ..paint(c, outside);
    // The grass, mown in stripes that run together far away.
    c.drawRect(
      Rect.fromLTRB(0, 101, w, posterHeight),
      land(const Color(0xFF5FA268)),
    );
    final stripes = Path();
    for (var x = -9; x < 12; x += 2) {
      stripes.addPolygon([
        Offset(m + x * 13, 101),
        Offset(m + (x + 1) * 13, 101),
        Offset(m + (x + 1) * 42, posterHeight),
        Offset(m + x * 42, posterHeight),
      ], true);
    }
    c
      ..drawPath(stripes, land(const Color(0xFF74B477)))
      ..drawPath(
        Path()
          ..moveTo(0, 107)
          ..lineTo(w, 107)
          ..moveTo(m - 1, 101)
          ..lineTo(m - 4, 124),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = own(const Color(0xFFF7F6EA)),
      )
      ..drawOval(
        Rect.fromCenter(center: Offset(m - 2, 112), width: 40, height: 9),
        line(const Color(0xFFF7F6EA), 1.3),
      );
    // The track in front, in a wide bend.
    Path bend(double y) => Path()
      ..moveTo(-6, y - 9)
      ..quadraticBezierTo(w * .56, y + 13, w + 6, y - 17);
    c.drawPath(
      bend(124)
        ..lineTo(w + 6, posterHeight + 4)
        ..lineTo(-6, posterHeight + 4)
        ..close(),
      land(const Color(0xFFC4603F)),
    );
    for (final (y, wide) in const [(124.0, 1.5), (132.5, 1.7), (142.5, 2.0)]) {
      c.drawPath(bend(y), line(const Color(0xFFFFF3E0), wide));
    }
    for (final (x, foot, high) in [
      (m + 47, 113.0, 78.0),
      (clear(m) - 9, 106.0, 34.0),
    ]) {
      _light(c, x, foot, high);
    }
  }

  void _light(Canvas c, double x, double foot, double high) {
    final size = high / 78;
    final top = foot - high;
    if (late) {
      paintGlow(c, Offset(x, top), 42 * size, 34 * size, lampNear, .75 * size);
    }
    shape(c, [
      Offset(x - 1.1 * size, top),
      Offset(x + 1.1 * size, top),
      Offset(x + 2.1 * size, foot),
      Offset(x - 2.1 * size, foot),
    ], land(const Color(0xFF4A5F75)));
    c.drawRRect(
      RRect.fromLTRBR(
        x - 13 * size,
        top - 6 * size,
        x + 13 * size,
        top + 6 * size,
        Radius.circular(2 * size),
      ),
      land(const Color(0xFF34495F)),
    );
    for (var i = 0; i < 8; i++) {
      c.drawCircle(
        Offset(x + (i % 4 - 1.5) * 6 * size, top + (i ~/ 4 - .5) * 5.6 * size),
        2.1 * size,
        late ? lit(const Color(0xFFFFF6DC)) : fill(const Color(0xFFE9F0F2)),
      );
    }
  }
}

/// A date of the university itself: the hall over its steps, under the
/// mountain.
class TermPoster extends PosterScene {
  const TermPoster(super.poster, {required super.dark});

  @override
  bool get light => !late;

  @override
  void paint(Canvas c, double w, double m) {
    sky(
      c,
      w,
      110,
      day: const [Color(0xFFB4D6EA), Color(0xFFE5EADF), Color(0xFFF8DDB6)],
    );
    mountain(c, w, 112, 39, const Color(0xFF879FB8));
    hill(c, w, 104, 6, const Color(0xFF6C9C82));
    PaperTrees()
      ..cypress(m - 60, 126, 37, 3)
      ..cypress(m + 65, 126, 40, 7)
      ..oak(m - 84, 127, 30, 6)
      ..oak(m + 90, 127, 32, 9)
      ..oak(m - 118, 128, 34, 12)
      ..paint(c, outside);
    const stone = Color(0xFFF3E6CD), shade = Color(0xFFD3BE9C);
    // The two wings, with their creepers.
    for (final side in const [-1.0, 1.0]) {
      final from = m + side * 30, to = m + side * 56;
      final wing = Rect.fromLTRB(
        math.min(from, to),
        91,
        math.max(from, to),
        127,
      );
      c
        ..drawRect(wing, land(const Color(0xFFE6D3B1)))
        ..drawRect(
          Rect.fromLTRB(wing.left - 1.5, 87, wing.right + 1.5, 92),
          land(const Color(0xFFB9603F)),
        );
      for (var i = 0; i < 6; i++) {
        final x = wing.left + 5 + i % 3 * 8.0, y = 97.0 + i ~/ 3 * 14;
        c.drawRect(Rect.fromLTRB(x - 2, y, x + 2, y + 7.4), _pane);
      }
      final ivy = Path();
      final random = math.Random(side > 0 ? 4 : 9);
      for (var i = 0; i < 17; i++) {
        final far = random.nextDouble();
        ivy.addOval(
          Rect.fromCircle(
            center: Offset(
              to - side * far * 15,
              126 - random.nextDouble() * 32 * (1 - far * .7),
            ),
            radius: 2.6,
          ),
        );
      }
      c.drawPath(ivy, land(const Color(0xFF4E8A63)));
    }
    // The porch: a dark wall, six columns, the gable.
    c
      ..drawRect(
        Rect.fromLTRB(m - 31, 84, m + 31, 122),
        land(const Color(0xFF9A7F63)),
      )
      ..drawRect(Rect.fromLTRB(m - 4.4, 99, m + 4.4, 122), _pane);
    for (var i = 0; i < 6; i++) {
      final x = m - 27.5 + i * 11;
      c
        ..drawRect(Rect.fromLTRB(x - 2.4, 86, x + 2.4, 122), land(stone))
        ..drawRect(Rect.fromLTRB(x + .9, 86, x + 2.4, 122), land(shade))
        ..drawRect(Rect.fromLTRB(x - 3.4, 84, x + 3.4, 87), land(stone));
    }
    shape(c, [
      Offset(m - 36, 80),
      Offset(m, 63.6),
      Offset(m + 36, 80),
    ], land(shade));
    shape(c, [
      Offset(m - 28, 78.6),
      Offset(m, 66.4),
      Offset(m + 28, 78.6),
    ], land(stone));
    c.drawRect(Rect.fromLTRB(m - 34, 79, m + 34, 84.6), land(stone));
    c.drawRect(Rect.fromLTRB(m - 34, 83.6, m + 34, 84.8), land(shade));
    if (late) paintGlow(c, Offset(m, 106), 50, 34, lampWarm, .5);
    // The lawn, and the steps down to it.
    hill(c, w, 130, 2, const Color(0xFF5C9A66));
    for (var i = 0; i < 7; i++) {
      final y = 121.5 + i * 4.2, half = 35 + i * 3.4;
      c
        ..drawRect(
          Rect.fromLTRB(m - half, y, m + half, y + 4.4),
          land(const Color(0xFFCDB690)),
        )
        ..drawRect(
          Rect.fromLTRB(m - half, y, m + half, y + 1.9),
          land(const Color(0xFFF6EAD3)),
        );
    }
  }

  /// Lit in the evening.
  Paint get _pane =>
      late ? lit(const Color(0xFFFFD58C)) : fill(const Color(0xFF55708A));
}

/// Nobody can tell what it is: the hills on a quiet morning.
class HillsPoster extends PosterScene {
  const HillsPoster(super.poster, {required super.dark});

  @override
  bool get light => !late;

  @override
  void paint(Canvas c, double w, double m) {
    sky(c, w, 116);
    paintGlow(
      c,
      Offset(m + 24, 58),
      58,
      58,
      const Color(0xFFFFF1CC),
      dark || late ? .5 : .9,
    );
    c.drawCircle(Offset(m + 24, 58), 13, lit(const Color(0xFFFFF6DE)));
    mountain(c, w, 122, 46, const Color(0xFF8C9FB6));
    hill(c, w, 109, 9, const Color(0xFF8FB3A0));
    hill(c, w, 123, -7, const Color(0xFF5E9184));
    hill(c, w, 135, 8, const Color(0xFF2F6460));
    PaperTrees()
      ..pine(m + 34, 137, 44, 11)
      ..pine(m + 52, 141, 33, 4)
      ..paint(c, outside);
  }
}

/// The other quiet one: the mountain from across the bay.
class BayPoster extends PosterScene {
  const BayPoster(super.poster, {required super.dark});

  @override
  bool get light => !late;

  @override
  void paint(Canvas c, double w, double m) {
    sky(
      c,
      w,
      106,
      day: const [Color(0xFFB2D3E6), Color(0xFFDDE8E6), Color(0xFFF9E2BF)],
    );
    mountain(c, w, 107, 32, const Color(0xFF7F99B6));
    c.drawRect(
      Rect.fromLTRB(0, 106, w, posterHeight),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 106),
          const Offset(0, posterHeight),
          dark || late
              ? const [Color(0xFF54628C), Color(0xFF162A4A)]
              : const [Color(0xFF9CC6D4), Color(0xFF3D7F9B)],
        ),
    );
    final random = math.Random(6);
    if (late) {
      c.drawPoints(
        ui.PointMode.points,
        [
          for (var i = 0; i < w ~/ 4; i++)
            Offset(random.nextDouble() * w, 105.5 - random.nextDouble() * 5),
        ],
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.3
          ..color = lampWarm.withValues(alpha: .9),
      );
    }
    final waves = Path();
    for (var i = 0; i < w ~/ 9; i++) {
      final y = 111 + random.nextDouble() * 37;
      final x = random.nextDouble() * w;
      waves
        ..moveTo(x, y)
        ..lineTo(x + 4 + (y - 108) * .34, y);
    }
    c.drawPath(
      waves,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: dark || late ? .2 : .5),
    );
    _boat(c, m - 46, 118, .62, const Color(0xFFFFF6E4));
    _boat(c, m + 48, 122, .8, const Color(0xFFF7DDA9));
    _boat(c, m + 4, 138, 1.35, const Color(0xFFFFF9EC));
  }

  void _boat(Canvas c, double x, double y, double s, Color sail) {
    Offset at(double dx, double dy) => Offset(x + dx * s, y + dy * s);
    c.drawOval(
      Rect.fromCenter(center: at(0, 5.4), width: 32 * s, height: 3.6 * s),
      Paint()..color = const Color(0xFF14304A).withValues(alpha: .28),
    );
    c.drawPath(
      Path()
        ..moveTo(at(1, -31).dx, at(1, -31).dy)
        ..quadraticBezierTo(
          at(17, -12).dx,
          at(17, -12).dy,
          at(15, -2).dx,
          at(15, -2).dy,
        )
        ..lineTo(at(1, -2).dx, at(1, -2).dy)
        ..close(),
      land(sail),
    );
    c.drawPath(
      Path()
        ..moveTo(at(-1, -27).dx, at(-1, -27).dy)
        ..quadraticBezierTo(
          at(-4, -11).dx,
          at(-4, -11).dy,
          at(-13, -2).dx,
          at(-13, -2).dy,
        )
        ..lineTo(at(-1, -2).dx, at(-1, -2).dy)
        ..close(),
      land(mixed(sail, const Color(0xFFC8533F), .74)),
    );
    shape(c, [
      at(-16, 0),
      at(17, 0),
      at(12, 5.6),
      at(-11, 5.6),
    ], land(const Color(0xFF24405F)));
    c.drawLine(at(0, -31), at(0, 0), line(const Color(0xFF3A4A5C), 1 * s));
  }
}
