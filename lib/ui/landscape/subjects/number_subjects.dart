import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'subject_paper.dart';

const _cream = SubjectPaper.cream, _linen = SubjectPaper.linen;
const _straw = SubjectPaper.straw;
const _navy = SubjectPaper.navy, _slate = SubjectPaper.slate;
const _gold = SubjectPaper.gold, _amber = SubjectPaper.amber;
const _coral = SubjectPaper.coral, _sky = SubjectPaper.sky;
const _mint = SubjectPaper.mint;

/// Computing: a laptop with a few lines of code.
void paintLaptop(SubjectPaper p) {
  p
    ..wall(table: 40)
    ..foot(31, 49, 56, 5)
    ..cut(box(10, 11, 50, 41, 3), _cream)
    ..lay(box(12.8, 13.8, 47.2, 38.4, 1.4), _navy);
  const code = [
    (0.0, 11.0, _gold),
    (4.0, 17.0, _sky),
    (4.0, 11.0, _mint),
    (8.0, 13.0, _coral),
    (0.0, 7.0, _gold),
  ];
  for (final (i, (indent, long, color)) in code.indexed) {
    final x = 17 + indent, y = 17.6 + i * 4.25;
    p.line(corners([x, y, x + long, y], close: false), color, 2.3);
  }
  p
    ..lay(corners([10, 40.4, 50, 40.4, 55, 46.4, 5, 46.4]), _linen)
    ..lay(corners([15, 41.6, 45, 41.6, 47, 44, 13, 44]), _straw)
    ..lay(
      Path()
        ..moveTo(5, 46.4)
        ..lineTo(55, 46.4)
        ..quadraticBezierTo(54.6, 49, 52, 49)
        ..lineTo(8, 49)
        ..quadraticBezierTo(5.4, 49, 5, 46.4)
        ..close(),
      _cream,
    );
}

/// Computing: data in the shape of a tree, on a screen.
void paintTreeOnScreen(SubjectPaper p) {
  p
    ..wall(table: 41)
    ..foot(30, 47.4, 28, 4)
    ..lay(corners([26, 36, 34, 36, 35.4, 46, 24.6, 46]), _straw)
    ..cut(box(20, 45, 40, 48, 1.5), _linen)
    ..cut(box(7, 8, 53, 39, 3), _cream)
    ..lay(box(9.8, 10.8, 50.2, 36.2, 1.4), _navy);
  const root = Offset(30, 15.4);
  const twigs = [Offset(20, 23.6), Offset(40, 23.6)];
  const leaves = [
    Offset(14.6, 31.8),
    Offset(25.2, 31.8),
    Offset(34.8, 31.8),
    Offset(45.4, 31.8),
  ];
  final edges = Path();
  for (final (i, twig) in twigs.indexed) {
    edges
      ..moveTo(root.dx, root.dy)
      ..lineTo(twig.dx, twig.dy);
    for (final leaf in leaves.skip(i * 2).take(2)) {
      edges
        ..moveTo(twig.dx, twig.dy)
        ..lineTo(leaf.dx, leaf.dy);
    }
  }
  p
    ..line(edges, _cream, 1.4)
    ..dot(root.dx, root.dy, 3.3, _gold);
  for (final at in twigs) {
    p.dot(at.dx, at.dy, 3, _sky);
  }
  for (final at in leaves) {
    p.dot(at.dx, at.dy, 2.7, at == leaves[2] ? _coral : _mint);
  }
}

/// Computing: a chip, and the tracks that lead to it.
void paintChip(SubjectPaper p) {
  p.wall();
  final tracks = Path();
  for (final (from, to) in const [(23.0, 15.0), (30.0, 30.0), (37.0, 45.0)]) {
    final bend = (to - from).abs();
    tracks
      // Left and right.
      ..moveTo(14, from)
      ..lineTo(13, from)
      ..lineTo(13 - bend * .5, from + (to - from) * .5)
      ..lineTo(-2, from + (to - from) * .5)
      ..moveTo(46, from)
      ..lineTo(47, from)
      ..lineTo(47 + bend * .5, from + (to - from) * .5)
      ..lineTo(62, from + (to - from) * .5)
      // Up and down.
      ..moveTo(from, 14)
      ..lineTo(from, 13)
      ..lineTo(from + (to - from) * .5, 13 - bend * .5)
      ..lineTo(from + (to - from) * .5, -2)
      ..moveTo(from, 46)
      ..lineTo(from, 47)
      ..lineTo(from + (to - from) * .5, 47 + bend * .5)
      ..lineTo(from + (to - from) * .5, 62);
  }
  p.canvas.drawPath(
    tracks,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..color = p.own(_gold),
  );
  final pins = Path();
  for (final at in const [23.0, 30.0, 37.0]) {
    pins
      ..addRect(Rect.fromLTRB(11, at - 1.6, 49, at + 1.6))
      ..addRect(Rect.fromLTRB(at - 1.6, 11, at + 1.6, 49));
  }
  p
    ..cut(box(15, 15, 45, 45, 3), _navy)
    ..lay(pins, _cream)
    ..lay(box(15, 15, 45, 45, 3), _navy)
    ..lay(box(17, 17, 43, 43, 1.6), _slate)
    ..cut(box(22.5, 22.5, 37.5, 37.5, 1.6), _cream, lift: .6)
    ..lay(box(26, 26, 34, 34, 1), _gold)
    ..shade(box(26, 26, 34, 34, 1), corners([34, 26, 34, 34, 26, 34]));
}

/// Information systems: what is stored, and the phone that asks for it.
void paintStoreAndPhone(SubjectPaper p) {
  p
    ..wall(table: 42)
    ..foot(25, 50, 38, 7)
    ..foot(43, 52, 16, 3);
  Path drum(double top, double bottom) => Path()
    ..moveTo(8, top)
    ..lineTo(8, bottom)
    ..arcToPoint(
      Offset(38, bottom),
      radius: const Radius.elliptical(15, 4.6),
      clockwise: false,
    )
    ..lineTo(38, top)
    ..close();
  const bands = [
    (38.0, 47.0, _cream),
    (27.0, 36.0, _gold),
    (16.0, 25.0, _cream),
  ];
  for (final (top, bottom, color) in bands) {
    final body = drum(top, bottom);
    p
      ..lay(body, color)
      ..shade(body, box(29, 0, 40, 60), .12)
      ..shade(body, box(34, 0, 40, 60), .10)
      ..lay(oval(23, top, 15, 4.6), color == _gold ? _amber : _linen);
  }
  p
    ..lay(oval(23, 16, 15, 4.6), _cream)
    ..lay(oval(23, 16, 11.6, 3), _linen)
    ..dot(13, 45.4, 1.2, _coral)
    ..dot(13, 34.4, 1.2, _cream)
    ..dot(13, 23.4, 1.2, _coral)
    ..cut(box(33, 21, 52, 53, 3.4), _navy)
    ..lay(box(35, 24.6, 50, 49.4, 1.2), _sky)
    ..lay(box(37, 27, 48, 33.6, 1), _cream)
    ..lay(box(37, 35.4, 42, 40.4, 1), _coral)
    ..lay(box(43.4, 35.4, 48, 40.4, 1), _gold)
    ..line(corners([38, 43.4, 47, 43.4], close: false), _cream, 1.7)
    ..line(corners([38, 46.6, 44, 46.6], close: false), _cream, 1.7);
}

/// Information systems: how the parts of it work together, on a sheet.
void paintFlowSheet(SubjectPaper p) {
  p.wall();
  p.turned(30, 30.5, -4, () {
    p.cut(box(-23, -22, 23, 22, 2), _cream, lift: 1.2);
    final ways = Path()
      ..moveTo(0, -12)
      ..lineTo(0, 0)
      ..moveTo(0, 1)
      ..lineTo(-14, 1)
      ..lineTo(-14, 13)
      ..moveTo(0, 1)
      ..lineTo(14, 1)
      ..lineTo(14, 13);
    p
      ..line(ways, _navy, 1.8)
      ..lay(box(-9, -18, 9, -9.6, 4.2), _coral)
      ..lay(corners([0, -5.6, 7, 1, 0, 7.6, -7, 1]), _gold)
      ..lay(box(-20, 9.6, -7.6, 17.6, 1.2), const Color(0xFF3D73B4))
      ..lay(box(7.6, 9.6, 20, 17.6, 1.2), const Color(0xFF3F8A74));
  });
}

/// Mathematics: a pair of compasses, and the circle that it draws.
void paintCompasses(SubjectPaper p) {
  p.wall();
  // Lying flat, so the needle stands in the middle of a true circle.
  const needle = Offset(24, 36.5), wide = 19.0, turn = .42;
  final pencil = needle + Offset(math.cos(turn) * wide, math.sin(turn) * wide);
  p
    ..canvas.drawArc(
      Rect.fromCircle(center: needle, radius: wide),
      turn,
      5.1,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..color = p.own(_gold),
    )
    ..dot(needle.dx, needle.dy, 1.7, _gold);
  const long = 33.0;
  final up = math.sqrt(long * long - wide * wide / 4);
  final hinge =
      (needle + pencil) / 2 + Offset(math.sin(turn) * up, -math.cos(turn) * up);
  Path leg(Offset to, double from, double until, double wide, double narrow) {
    final along = (to - hinge) / long, across = Offset(-along.dy, along.dx);
    final a = hinge + along * from, b = hinge + along * until;
    return Path()..addPolygon([
      a + across * wide,
      b + across * narrow,
      b - across * narrow,
      a - across * wide,
    ], true);
  }

  p
    ..cut(leg(needle, long - 9, long, 1.2, .1), _cream, lift: .8)
    ..cut(leg(needle, 0, long - 8, 2.7, 2.1), _cream)
    ..lay(leg(pencil, long - 5, long, 2.2, .1), _linen)
    ..lay(leg(pencil, long - 2, long, .9, .1), _navy)
    ..cut(leg(pencil, long - 14, long - 4.6, 2.2, 2.2), _coral, lift: .8)
    ..cut(leg(pencil, 0, long - 12, 2.7, 2.4), _cream)
    ..lay(leg(pencil, long - 14, long - 11.2, 3.3, 3.3), _navy)
    ..turned(hinge.dx, hinge.dy, turn * 180 / math.pi, () {
      p.cut(box(-1.8, -9, 1.8, -2, 1.4), _navy);
    })
    ..cut(oval(hinge.dx, hinge.dy, 4.8), _gold)
    ..dot(hinge.dx, hinge.dy, 1.7, _navy);
}

/// Mathematics: squares that grow by the sum of the two before, and the spiral
/// through them.
void paintSpiral(SubjectPaper p) {
  p.wall();
  p.turned(30, 30.5, -5, () {
    // Thirteen by eight.
    const unit = 3.9;
    p.canvas
      ..translate(-6.5 * unit, -4 * unit)
      ..scale(unit);
    final sheet = box(0, 0, 13, 8);
    p.cut(sheet, _cream, lift: .34);
    for (final (l, t, long, color) in const [
      (0.0, 0.0, 8.0, _cream),
      (8.0, 0.0, 5.0, _gold),
      (10.0, 5.0, 3.0, _sky),
      (8.0, 6.0, 2.0, _coral),
      (8.0, 5.0, 1.0, _cream),
      (9.0, 5.0, 1.0, _mint),
    ]) {
      p.lay(box(l, t, l + long, t + long), color);
    }
    Radius r(double wide) => Radius.circular(wide);
    p.canvas.drawPath(
      Path()
        ..moveTo(0, 8)
        ..arcToPoint(const Offset(8, 0), radius: r(8))
        ..arcToPoint(const Offset(13, 5), radius: r(5))
        ..arcToPoint(const Offset(10, 8), radius: r(3))
        ..arcToPoint(const Offset(8, 6), radius: r(2))
        ..arcToPoint(const Offset(9, 5), radius: r(1))
        ..arcToPoint(const Offset(10, 6), radius: r(1)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .56
        ..strokeCap = StrokeCap.round
        ..color = p.own(_navy),
    );
  });
}

/// Mathematics: a solid with twenty faces, each in its own light.
void paintSolid(SubjectPaper p) {
  p
    ..wall(table: 43)
    ..foot(31, 47.6, 32, 7);
  final golden = (1 + math.sqrt(5)) / 2;
  final points = [
    for (final a in [-1.0, 1.0])
      for (final b in [-golden, golden]) ...[
        [0.0, a, b],
        [a, b, 0.0],
        [b, 0.0, a],
      ],
  ];
  // Turned until three faces look at us and no two edges fall together.
  List<double> turn(List<double> v) {
    const up = .36, around = .30;
    final x = v[0] * math.cos(around) + v[2] * math.sin(around);
    final z = -v[0] * math.sin(around) + v[2] * math.cos(around);
    return [
      x,
      v[1] * math.cos(up) - z * math.sin(up),
      v[1] * math.sin(up) + z * math.cos(up),
    ];
  }

  final at = [for (final v in points) turn(v)];
  double gap(List<double> a, List<double> b) => math.sqrt(
    math.pow(a[0] - b[0], 2) +
        math.pow(a[1] - b[1], 2) +
        math.pow(a[2] - b[2], 2),
  );
  const size = 11.4;
  for (var i = 0; i < 12; i++) {
    for (var j = i + 1; j < 12; j++) {
      for (var k = j + 1; k < 12; k++) {
        final (a, b, c) = (at[i], at[j], at[k]);
        if (gap(a, b) > 2.01 || gap(b, c) > 2.01 || gap(a, c) > 2.01) continue;
        final middle = [for (var n = 0; n < 3; n++) (a[n] + b[n] + c[n]) / 3];
        if (middle[2] <= 0) continue;
        final long = math.sqrt(
          middle.fold<double>(0, (sum, value) => sum + value * value),
        );
        final lit =
            (-.55 * middle[0] - .62 * middle[1] + .56 * middle[2]) / long;
        final face = Path()
          ..addPolygon([
            for (final v in [a, b, c])
              Offset(30 + v[0] * size, 29.4 + v[1] * size),
          ], true);
        final tone = ((lit + .35) / 1.35).clamp(0.0, 1.0);
        final color = tone > .6
            ? Color.lerp(_sky, _cream, ((tone - .6) / .3).clamp(0, 1))!
            : Color.lerp(_slate, _sky, tone / .6)!;
        p
          ..lay(face, color)
          ..line(Path.from(face), color, .5);
      }
    }
  }
}

/// Statistics: how often each value came up, and the curve behind it.
void paintBell(SubjectPaper p) {
  p.wall(table: 50);
  const tall = [5.0, 12.0, 24.0, 33.0, 27.0, 15.0, 6.0];
  for (final (i, high) in tall.indexed) {
    final x = 6.6 + i * 6.8;
    p.cut(box(x, 50 - high, x + 5.6, 50, .8), _cream, lift: .8);
    p.shade(box(x, 50 - high, x + 5.6, 50, .8), box(x + 4, 0, x + 6, 60), .1);
  }
  final curve = Path();
  for (var x = 2.0; x <= 58; x += 1) {
    final y = 48.6 - 38 * math.exp(-math.pow((x - 30.4) / 11.6, 2) / 1.6);
    x == 2 ? curve.moveTo(x, y) : curve.lineTo(x, y);
  }
  p.strip(curve, _gold, 2.6, lift: .8);
}

/// Statistics: many points, and the line that they lie along.
void paintScatter(SubjectPaper p) {
  p.wall();
  p.turned(30, 30.5, 4, () {
    p
      ..cut(box(-23, -22, 23, 22, 2), _cream, lift: 1.2)
      ..line(corners([-17, -16, -17, 16, 17.6, 16], close: false), _navy, 1.8)
      ..line(corners([-13, 10.4, 16, -13.4], close: false), _coral, 2.4);
    for (final (x, y) in const [
      (-11.4, 4.4),
      (-7.0, 9.6),
      (-4.6, -1.2),
      (-.4, 4.4),
      (2.0, -6.2),
      (6.4, 1.0),
      (8.6, -12.4),
      (13.6, -5.2),
    ]) {
      p.dot(x, y, 2.1, const Color(0xFF3D73B4));
    }
  });
}

/// Statistics: balls that fall through rows of pins pile up like a bell.
void paintPinBoard(SubjectPaper p) {
  p
    ..wall()
    ..cut(box(10, 5, 50, 55, 3.4), _cream, lift: 1.2)
    ..lay(corners([22, 5, 38, 5, 32.4, 11, 27.6, 11]), _straw);
  for (var row = 0; row < 5; row++) {
    for (var i = 0; i <= row + 1; i++) {
      p.dot(30 + (i - (row + 1) / 2) * 5.7, 16 + row * 4.3, 1.05, _navy);
    }
  }
  p
    ..dot(30, 9.2, 1.9, _amber)
    ..dot(33, 21.8, 1.9, _amber);
  const piles = [1, 2, 4, 3, 2, 1];
  for (final (i, many) in piles.indexed) {
    final x = 15.7 + i * 5.72;
    for (var n = 0; n < many; n++) {
      p.dot(x, 50.8 - n * 3.7, 1.9, _amber);
    }
  }
  final walls = Path();
  for (var i = 0; i <= 6; i++) {
    walls
      ..moveTo(12.84 + i * 5.72, 38.4)
      ..lineTo(12.84 + i * 5.72, 52.6);
  }
  p.line(walls, _navy, .9);
}
