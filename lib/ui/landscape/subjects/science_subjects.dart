import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'subject_paper.dart';

const _cream = SubjectPaper.cream, _linen = SubjectPaper.linen;
const _navy = SubjectPaper.navy, _slate = SubjectPaper.slate;
const _gold = SubjectPaper.gold;
const _coral = SubjectPaper.coral, _sky = SubjectPaper.sky;
const _mint = SubjectPaper.mint, _leaf = SubjectPaper.leaf;

/// Glass on any pigment: what is behind it, a little lighter.
void _glass(SubjectPaper p, Path path) => p.canvas.drawPath(
  path,
  Paint()
    ..shader = ui.Gradient.linear(const Offset(14, 8), const Offset(46, 52), [
      Colors.white.withValues(alpha: .46),
      Colors.white.withValues(alpha: .20),
    ]),
);

/// Physics: five balls that pass on a push.
void paintCradle(SubjectPaper p) {
  p
    ..wall(table: 44)
    ..foot(31, 52, 56, 6);
  const r = 3.25, top = 8.6, rest = 38.0;
  final strings = Path(), balls = <Offset>[];
  for (var i = 0; i < 5; i++) {
    final x = 24.4 + i * r * 2;
    // The first one is about to fall back.
    final at = i == 0
        ? Offset(x - (rest - top) * .47, top + (rest - top) * .883)
        : Offset(x, rest);
    strings
      ..moveTo(x, top)
      ..lineTo(at.dx, at.dy);
    balls.add(at);
  }
  p.line(strings, _cream, .9);
  for (final at in balls) {
    final ball = oval(at.dx, at.dy, r);
    p
      ..cut(ball, _gold, lift: .5)
      ..shade(ball, oval(at.dx + 1.9, at.dy + 2, r * 1.05), .16)
      ..dot(at.dx - 1.1, at.dy - 1.2, .9, _cream);
  }
  p
    ..strip(
      corners([5, 49, 5, 8, 55, 8, 55, 49], close: false),
      _cream,
      2.8,
      lift: .7,
    )
    ..cut(box(2.6, 47, 57.4, 52.4, 1.8), _cream);
}

/// Physics: a prism takes white light apart. Red bends least, violet most.
void paintPrism(SubjectPaper p) {
  p.wall();
  const colors = [
    Color(0xFFE4604E),
    Color(0xFFF2994A),
    Color(0xFFF7D154),
    Color(0xFF7CC48D),
    Color(0xFF6FB0E6),
    Color(0xFF9A86DB),
  ];
  const top = Offset(27, 7), high = 41.0, half = 23.6;
  final prism = corners([27, 7, 27 + half, 48, 27 - half, 48]);
  p
    ..cut(prism, p.ground, lift: 1.3)
    ..canvas.drawPath(
      prism,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(12, 12),
          const Offset(44, 48),
          [
            Colors.white.withValues(alpha: .52),
            Colors.white.withValues(alpha: .16),
          ],
        ),
    );
  Offset side(double y, double way) =>
      Offset(top.dx + way * (y - top.dy) * half / high, y);
  // Into the left side, and out of the right one.
  final into = side(28.4, -1);
  for (final (i, color) in colors.indexed) {
    final a = side(24.4 + i * 1.5, 1), b = side(25.9 + i * 1.5, 1);
    p
      ..canvas.drawPath(
        Path()..addPolygon([into, a, b], true),
        Paint()..color = p.own(color).withValues(alpha: .55),
      )
      ..lay(
        Path()..addPolygon([
          a,
          Offset(62, 24.6 + i * 5),
          Offset(62, 24.6 + (i + 1) * 5 + .2),
          b,
        ], true),
        color,
      );
  }
  p
    ..line(
      Path()
        ..moveTo(-3, 36.8)
        ..lineTo(into.dx, into.dy),
      _cream,
      3,
    )
    ..line(prism, _cream, 2);
}

/// Chemistry: a conical flask, and something going on in it.
void paintFlask(SubjectPaper p) {
  p
    ..wall(table: 43)
    ..foot(31, 52, 42, 6);
  final body = Path()
    ..moveTo(25, 9)
    ..lineTo(25, 23)
    ..lineTo(11.4, 47)
    ..quadraticBezierTo(9, 52.4, 15, 52.4)
    ..lineTo(45, 52.4)
    ..quadraticBezierTo(51, 52.4, 48.6, 47)
    ..lineTo(35, 23)
    ..lineTo(35, 9)
    ..close();
  _glass(p, body);
  p.canvas
    ..save()
    ..clipPath(body);
  p
    ..lay(box(5, 35.4, 55, 60), _gold)
    ..lay(oval(30, 35.4, 12.4, 2), _cream)
    ..shade(box(5, 35.4, 55, 60), corners([42, 30, 60, 60, 38, 60]), .1);
  p.canvas.restore();
  p
    ..dot(22, 46, 2.6, _cream)
    ..dot(31, 42, 1.8, _cream)
    ..dot(36.4, 47.6, 2.2, _cream)
    ..dot(28.4, 28.6, 1.6, _cream)
    ..dot(32, 22, 1.2, _cream)
    ..line(body, _cream, 1.9)
    ..cut(box(22.4, 6.4, 37.6, 10.2, 1.9), _cream, lift: .6);
}

/// Chemistry: three tubes in a rack.
void paintTubes(SubjectPaper p) {
  p
    ..wall(table: 43)
    ..foot(31, 52.4, 52, 5);
  for (final (x, level, color) in const [
    (16.0, 27.0, _coral),
    (30.0, 19.0, _gold),
    (44.0, 32.0, _mint),
  ]) {
    Path tube(double top) => Path()
      ..moveTo(x - 4.2, top)
      ..lineTo(x - 4.2, 42.6)
      ..arcToPoint(
        Offset(x + 4.2, 42.6),
        radius: const Radius.circular(4.2),
        clockwise: false,
      )
      ..lineTo(x + 4.2, top)
      ..close();
    _glass(p, tube(8));
    p
      ..lay(tube(level), color)
      ..shade(tube(level), box(x + 1.4, 0, x + 6, 60), .1)
      ..line(tube(8), _cream, 1.5)
      ..lay(box(x - 6, 6, x + 6, 8.8, 1.4), _cream);
  }
  p
    ..cut(box(6, 20, 9.4, 51, 1), _linen, lift: .5)
    ..cut(box(50.6, 20, 54, 51, 1), _linen, lift: .5)
    ..cut(box(4.6, 22.4, 55.4, 27.4, 1.2), _cream, lift: .8)
    ..cut(box(4.6, 47, 55.4, 52.4, 1.4), _cream, lift: .8);
}

/// Biology: a microscope from the side. One looks into it from the left.
void paintMicroscope(SubjectPaper p) {
  p
    ..wall(table: 43)
    ..foot(33, 52.6, 44, 5);
  // The arm rises at the back, from the foot to the head.
  final arm = Path()
    ..moveTo(37, 48)
    ..lineTo(48.6, 48)
    ..cubicTo(52.6, 38, 51.6, 21, 42, 15)
    ..lineTo(35.4, 15)
    ..lineTo(35.4, 21.4)
    ..cubicTo(42.4, 24, 44.4, 34, 41, 41.4)
    ..close();
  p
    ..cut(arm, _cream)
    ..shade(
      arm,
      Path()
        ..moveTo(48.6, 48)
        ..cubicTo(52.6, 38, 51.6, 21, 42, 15)
        ..lineTo(39.6, 15)
        ..cubicTo(48, 23, 48.6, 36, 45, 48)
        ..close(),
      .1,
    )
    // The eyepiece, towards whoever looks.
    ..turned(31, 18.6, 36, () {
      p
        ..cut(box(-17, -3.3, 0, 3.3, .6), _cream, lift: .6)
        ..lay(box(-12, -3.3, -10, 3.3), _gold)
        ..lay(box(-21, -4.2, -16.4, 4.2, 1.2), _navy);
    })
    // The head, and under it the lens over the slide.
    ..cut(box(22, 11.4, 41, 20.4, 3), _cream, lift: .6)
    ..lay(box(24, 20, 34, 23.6, 1), _navy)
    ..lay(corners([25.8, 23.4, 32.2, 23.4, 31.4, 30.4, 26.6, 30.4]), _gold)
    ..lay(corners([27, 30.2, 31, 30.2, 30, 32.8, 28, 32.8]), _navy)
    // The table with a slide on it, and the lamp below.
    ..cut(box(16, 35, 43, 38.6, 1), _navy, lift: .7)
    ..lay(box(21, 33.4, 37, 35.2, .5), _sky)
    ..lay(corners([25, 38.6, 33, 38.6, 31.4, 41.6, 26.6, 41.6]), _slate)
    ..lay(box(23.6, 44, 34.4, 48, 1.4), _gold)
    ..cut(box(13, 47, 52, 52.8, 2.6), _cream, lift: .8)
    ..dot(43.8, 40, 3.8, _navy)
    ..dot(43.8, 40, 1.7, _gold);
}

/// Biology: a pressed fern on its sheet, as in a herbarium.
void paintHerbarium(SubjectPaper p) {
  p.wall();
  p.turned(30, 30, 5, () {
    p.cut(box(-20, -25, 20, 25, 1.4), _cream, lift: 1.3);
    final stem = Path()
      ..moveTo(-6, 20)
      ..cubicTo(-3, 8, -1, -6, 4, -19);
    p.line(stem, _leaf, 1.7);
    final metric = stem.computeMetrics().first;
    final light = Path(), dark = Path();
    for (var i = 0; i < 9; i++) {
      final way = .2 + i * .088;
      final at = metric.getTangentForOffset(metric.length * way)!;
      final long = 13.4 * (1 - (i - 1).abs() * .1);
      for (final left in const [true, false]) {
        p.canvas.save();
        final blade = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(long * .45, -2.9, long, 0)
          ..quadraticBezierTo(long * .45, 2.5, 0, 0)
          ..close();
        final turn = -at.angle + (left ? -1.12 : 1.12);
        final to = Matrix4.identity()
          ..translateByDouble(at.position.dx, at.position.dy, 0, 1)
          ..rotateZ(turn);
        (left ? light : dark).addPath(blade.transform(to.storage), Offset.zero);
        p.canvas.restore();
      }
    }
    p
      ..lay(light, const Color(0xFF5BA777))
      ..lay(dark, _leaf)
      ..turned(-4.4, 13.4, 14, () => p.lay(box(-5, -1.4, 5, 1.4), _gold))
      ..lay(box(5, 15, 16, 21, .6), _linen);
  });
}
