import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../ui/landscape/paper_trees.dart';
import '../../ui/landscape/scene_light.dart';
import '../../ui/landscape/year/year_ground.dart';

/// A free day in a term: a meadow under the mountain with a path, a bench to
/// sit on, and what flowers around Cape Town in that season. It is a wash on
/// the [paper], where a vacation is painted.
class FreeDayMeadow extends YearGround {
  const FreeDayMeadow(
    super.light, {
    required this.season,
    required this.grass,
    required this.paper,
  });

  final CapeSeason season;

  /// The meadow in this light, and the page behind it.
  final Color grass, paper;

  /// How much of the page is seen through it.
  static const pale = .5;

  // design: sand of a path
  static const _sand = Color(0xFFE9D6AE);
  // design: a bench of wood
  static const _wood = Color(0xFFB27C4C);
  // design: its iron feet
  static const _iron = Color(0xFF4B4A55);
  // design: the bag that leans on it
  static const _bag = Color(0xFFE0714F);
  // design: reeds of the fynbos
  static const _reed = Color(0xFF7E9A5A);
  // design: leaves of the flowers
  static const _leaf = Color(0xFF4F8A5C);

  @override
  void paint(Canvas c, double w, double deep, double m) {
    final sky = light.sky;
    // Behind the pines the meadow has the colour of the mountain, and in front
    // of them only a little of its shade.
    Paint wash(Color own, Color air, double by) =>
        Paint()..color = mixed(mixed(own, air, by), paper, pale);
    c.drawPath(
      land(w, deep, const [-2, -9, -5, -11, -4]),
      wash(grass, sky.ridge, .5),
    );
    PaperTrees()
      ..pine(w * .12, 11, 38, 4)
      ..pine(w * .205, 13, 30, 8)
      ..pine(w * .80, 12, 42, 15)
      ..pine(w * .92, 11, 31, 23)
      ..paint(c, light, far: .22);
    c
      ..drawPath(
        land(w, deep, const [8, 13, 8, 12, 8]),
        wash(grass, sky.shade, .16),
      )
      ..drawPath(
        land(w, deep, const [26, 20, 27, 21, 27]),
        wash(grass, sky.shade, .08),
      )
      ..drawPath(
        _path(w, deep),
        Paint()..color = mixed(near(_sand), paper, .3),
      );

    _bench(c, w * .645, 29);
    _tuft(c, w * .30, 25, 8, 3);
    for (final (x, y, high, seed) in [
      (w * .045, 43.0, 1.0, 5),
      (w * .155, 37.0, .82, 9),
      (w * .845, 36.0, .8, 12),
      (w * .955, 43.0, 1.05, 17),
      if (w > 420) ...[(w * .27, 41.0, .95, 21), (w * .74, 42.0, 1.0, 26)],
    ]) {
      _tuft(c, x + 5, y, 15 * high, seed);
      _flowers(c, x, y, high, seed);
    }
  }

  /// Something in front, in this light.
  Color near(Color own) =>
      light.sky.isDark ? mixed(light.on(own), light.sky.ridge, .3) : own;

  Paint _stroke(Color own, double wide) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = wide
    ..strokeCap = StrokeCap.round
    ..color = near(own);

  /// It comes from the lower left and is lost under the mountain.
  static Path _path(double w, double deep) => Path()
    ..moveTo(w * .47, 11.5)
    ..cubicTo(w * .52, 15, w * .575, 17, w * .555, 22)
    ..cubicTo(w * .53, 29, w * .40, 32, w * .33, deep + 2)
    ..lineTo(w * .46, deep + 2)
    ..cubicTo(w * .48, 34, w * .575, 30, w * .59, 22.5)
    ..cubicTo(w * .60, 16.5, w * .53, 14, w * .477, 11.5)
    ..close();

  /// It looks at the mountain, so its back is towards us.
  void _bench(Canvas c, double x, double ground) {
    c.drawOval(
      Rect.fromCenter(center: Offset(x + 2, ground), width: 42, height: 4),
      Paint()..color = shadow.color.withValues(alpha: .14),
    );
    final iron = _stroke(_iron, 1.7);
    for (final side in const [-13.0, 13.0]) {
      c
        ..drawLine(
          Offset(x + side, ground),
          Offset(x + side, ground - 18),
          iron,
        )
        ..drawLine(
          Offset(x + side + 3, ground - 1.4),
          Offset(x + side + 3, ground - 7),
          iron,
        );
    }
    for (final (y, half, by) in const [
      (18.6, 17.0, .0),
      (14.2, 17.0, .06),
      (8.0, 18.0, .18),
    ]) {
      c.drawRRect(
        _rounded(
          Rect.fromLTRB(
            x - half,
            ground - y,
            x + half,
            ground - y + (by > .1 ? 2.2 : 3.2),
          ),
          1,
        ),
        Paint()..color = mixed(near(_wood), Colors.black, by),
      );
    }
    // Somebody is close by.
    final bag = Paint()..color = near(_bag);
    final dark = mixed(near(_bag), Colors.black, .18);
    c
      ..drawRRect(
        _rounded(
          Rect.fromLTRB(x + 19.4, ground - 11, x + 28.4, ground + .4),
          4.2,
          below: 1.6,
        ),
        bag,
      )
      ..drawRRect(
        _rounded(
          Rect.fromLTRB(x + 21, ground - 5.4, x + 26.8, ground - 1),
          1.2,
        ),
        Paint()..color = dark,
      )
      ..drawArc(
        Rect.fromLTWH(x + 22.2, ground - 13.4, 3.4, 4),
        math.pi,
        math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = dark,
      );
  }

  /// Corners of painted things, which are as small as these are.
  static RRect _rounded(Rect box, double above, {double? below}) =>
      RRect.fromRectAndCorners(
        box,
        topLeft: Radius.circular(above),
        topRight: Radius.circular(above),
        bottomLeft: Radius.circular(below ?? above),
        bottomRight: Radius.circular(below ?? above),
      );

  /// Restios, which stand in every fynbos.
  void _tuft(Canvas c, double x, double ground, double high, int seed) {
    final random = math.Random(seed);
    final reeds = Path();
    for (var i = 0; i < 13; i++) {
      final lean = (i / 12 - .5) * high * 1.1;
      final up = high * (.72 + random.nextDouble() * .4) - lean.abs() * .35;
      reeds
        ..moveTo(x + lean * .22, ground)
        ..quadraticBezierTo(
          x + lean * .35,
          ground - up * .7,
          x + lean,
          ground - up,
        );
    }
    c.drawPath(reeds, _stroke(_reed, .9));
  }

  void _flowers(Canvas c, double x, double ground, double high, int seed) {
    final random = math.Random(seed);
    for (final (dx, up) in const [(-7.0, .82), (4.0, 1.0), (-1.5, .62)]) {
      final foot = Offset(x + dx, ground + random.nextDouble() * 1.5);
      final tall = high * up * (1 + random.nextDouble() * .12);
      switch (season) {
        case CapeSeason.summer:
          _agapanthus(c, foot, 21 * tall, random);
        case CapeSeason.autumn:
          _marchLily(c, foot, 19 * tall);
        case CapeSeason.winter:
          _aloe(c, foot, 20 * tall);
        case CapeSeason.spring:
          _pincushion(c, foot, 16 * tall);
      }
    }
  }

  void _blades(Canvas c, Offset foot, double long, Color own, double wide) {
    final blades = Path();
    for (final (dx, up) in const [
      (-1.0, .45), (-.55, .8), (.05, .95), (.6, .8), (1.0, .42), //
    ]) {
      final tip = foot + Offset(dx * long, -up * long);
      final middle = foot + Offset(dx * long * .35, -up * long * .8);
      blades
        ..moveTo(foot.dx - wide, foot.dy)
        ..quadraticBezierTo(middle.dx - wide, middle.dy, tip.dx, tip.dy)
        ..quadraticBezierTo(
          middle.dx + wide,
          middle.dy + wide,
          foot.dx + wide,
          foot.dy,
        )
        ..close();
    }
    c.drawPath(blades, Paint()..color = near(own));
  }

  /// Blue globes on bare stalks, from December to February.
  void _agapanthus(Canvas c, Offset foot, double high, math.Random random) {
    // design: agapanthus
    const blue = Color(0xFF6E8BD3);
    // design: the buds that have the light
    const pale = Color(0xFFA5B9EC);
    _blades(c, foot, high * .42, _leaf, .9);
    final head = foot + Offset(0, -high);
    c.drawLine(foot, head, _stroke(_leaf, 1));
    final dark = Path(), sunny = Path();
    for (var i = 0; i < 20; i++) {
      final turn = i * 2.4, r = 4.6 * math.sqrt((i + .5) / 20);
      final at = head + Offset(math.cos(turn) * r, math.sin(turn) * r * .86);
      (at.dy < head.dy && random.nextBool() ? sunny : dark).addOval(
        Rect.fromCircle(center: at, radius: 1.15),
      );
    }
    c
      ..drawPath(dark, Paint()..color = near(blue))
      ..drawPath(sunny, Paint()..color = near(pale));
  }

  /// The March lily: pink trumpets on a stalk that has no leaves yet.
  void _marchLily(Canvas c, Offset foot, double high) {
    // design: March lily
    const pink = Color(0xFFEE9DB2);
    // design: its throat
    const throat = Color(0xFFFBE3D6);
    // design: its stalk
    const stalk = Color(0xFF94635F);
    final head = foot + Offset(0, -high);
    c.drawLine(foot, head, _stroke(stalk, 1.2));
    final trumpets = Path(), throats = Path();
    for (final turn in const [-1.35, -.75, 0.0, .75, 1.35]) {
      final along = Offset(math.sin(turn), -math.cos(turn) * .9 + .1);
      final across = Offset(-along.dy, along.dx);
      final mouth = head + along * 6.6;
      trumpets
        ..moveTo(head.dx, head.dy)
        ..quadraticBezierTo(
          (head + along * 4 + across).dx,
          (head + along * 4 + across).dy,
          (mouth + across * 2.3).dx,
          (mouth + across * 2.3).dy,
        )
        ..lineTo((mouth + along).dx, (mouth + along).dy)
        ..lineTo((mouth - across * 2.3).dx, (mouth - across * 2.3).dy)
        ..quadraticBezierTo(
          (head + along * 4 - across).dx,
          (head + along * 4 - across).dy,
          head.dx,
          head.dy,
        )
        ..close();
      throats.addOval(Rect.fromCircle(center: head + along * 5.6, radius: .8));
    }
    c
      ..drawPath(trumpets, Paint()..color = near(pink))
      ..drawPath(throats, Paint()..color = near(throat));
  }

  /// Red candles over thick leaves, in the middle of winter.
  void _aloe(Canvas c, Offset foot, double high) {
    // design: aloe
    const red = Color(0xFFDE5B3B);
    // design: its lowest flowers, which open first
    const open = Color(0xFFF2A84C);
    // design: its leaves
    const leaf = Color(0xFF6E9C86);
    final base = foot + Offset(0, -high * .5);
    c.drawLine(foot, base, _stroke(leaf, 1.2));
    Path candle(double low, double top, double half) => Path()
      ..moveTo(base.dx - half * .7, foot.dy - high * low)
      ..quadraticBezierTo(
        base.dx - half,
        foot.dy - high * (low + (top - low) * .5),
        base.dx,
        foot.dy - high * top,
      )
      ..quadraticBezierTo(
        base.dx + half,
        foot.dy - high * (low + (top - low) * .5),
        base.dx + half * .7,
        foot.dy - high * low,
      )
      ..close();
    c
      ..drawPath(candle(.5, 1.05, 2.7), Paint()..color = near(red))
      ..drawPath(candle(.47, .66, 2.5), Paint()..color = near(open));
    _blades(c, foot, high * .42, leaf, 1.7);
  }

  /// The pincushion of the Cape, which flowers in spring.
  void _pincushion(Canvas c, Offset foot, double high) {
    // design: pincushion
    const orange = Color(0xFFEC7F3A);
    // design: the heads of its pins
    const yellow = Color(0xFFF9C75A);
    final head = foot + Offset(0, -high * .72);
    c.drawLine(foot, head, _stroke(_leaf, 1.1));
    final leaves = Path();
    for (final (up, side) in const [
      (.18, -1.0),
      (.26, 1.0),
      (.42, -1.0),
      (.5, 1.0),
      (.62, -1.0),
      (.66, 1.0),
    ]) {
      final at = foot + Offset(0, -high * up);
      leaves
        ..moveTo(at.dx, at.dy + .7)
        ..quadraticBezierTo(
          at.dx + side * 2.8,
          at.dy + .3,
          at.dx + side * 4.4,
          at.dy - 2.6,
        )
        ..quadraticBezierTo(at.dx + side * 1.6, at.dy - 2.4, at.dx, at.dy - .7)
        ..close();
    }
    c.drawPath(leaves, Paint()..color = near(_leaf));
    final pins = Path(), tips = Path();
    for (var i = 0; i <= 12; i++) {
      final turn = (i / 12 - .5) * 3.3;
      final tip = head + Offset(math.sin(turn) * 5.4, -math.cos(turn) * 5 - .4);
      pins
        ..moveTo(head.dx, head.dy)
        ..quadraticBezierTo(
          head.dx + math.sin(turn) * 4.4,
          head.dy - math.cos(turn) * 2,
          tip.dx,
          tip.dy,
        );
      tips.addOval(Rect.fromCircle(center: tip, radius: .62));
    }
    c
      ..drawOval(
        Rect.fromCenter(
          center: head + const Offset(0, -1.6),
          width: 6.6,
          height: 5,
        ),
        Paint()..color = near(orange),
      )
      ..drawPath(pins, _stroke(orange, .85))
      ..drawPath(tips, Paint()..color = near(yellow));
  }
}
