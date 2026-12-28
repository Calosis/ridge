import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../scene_light.dart';
import 'subject_paper.dart';

const _cream = SubjectPaper.cream, _linen = SubjectPaper.linen;
const _straw = SubjectPaper.straw;
const _navy = SubjectPaper.navy, _slate = SubjectPaper.slate;
const _gold = SubjectPaper.gold;
const _coral = SubjectPaper.coral, _sky = SubjectPaper.sky;

/// A wheel with [teeth], of which one points to [turn]. Two of them fit when
/// [reach], up to the middle of the teeth, grows with their number.
Path _wheel(Offset at, double reach, int teeth, double turn) {
  final step = 2 * math.pi / teeth;
  final outer = reach + 1.9, inner = reach - 2.1;
  final points = <Offset>[];
  for (var i = 0; i < teeth; i++) {
    final a = turn + i * step;
    for (final (way, far) in [
      (-.31, inner),
      (-.17, outer),
      (.17, outer),
      (.31, inner),
    ]) {
      points.add(
        at + Offset(math.cos(a + way * step), math.sin(a + way * step)) * far,
      );
    }
  }
  return Path()..addPolygon(points, true);
}

/// Mechanical engineering: two wheels that turn each other.
void paintWheels(SubjectPaper p) {
  p.wall();
  const big = Offset(22.6, 35), way = -.72, module = 1.42;
  const bigTeeth = 12, smallTeeth = 8;
  const bigReach = bigTeeth * module, smallReach = smallTeeth * module;
  final small =
      big + Offset(math.cos(way), math.sin(way)) * (bigReach + smallReach + .3);
  // Where they meet, a tooth of one stands in a gap of the other.
  final one = _wheel(big, bigReach, bigTeeth, way);
  final other = _wheel(
    small,
    smallReach,
    smallTeeth,
    way + math.pi + math.pi / smallTeeth,
  );
  p
    ..cut(other, _cream)
    ..lay(oval(small.dx, small.dy, 5.4), _linen)
    ..lay(oval(small.dx, small.dy, 2.5), _navy)
    ..cut(one, _gold, lift: 1.2)
    ..shade(one, oval(big.dx + 7, big.dy + 9, 17), .08)
    ..lay(oval(big.dx, big.dy, 10.4), SubjectPaper.amber);
  for (var i = 0; i < 5; i++) {
    final a = way + i * 2 * math.pi / 5;
    p.line(
      Path()
        ..moveTo(big.dx, big.dy)
        ..lineTo(big.dx + math.cos(a) * 11, big.dy + math.sin(a) * 11),
      _gold,
      3.4,
      round: false,
    );
  }
  p
    ..lay(oval(big.dx, big.dy, 5), _gold)
    ..lay(oval(big.dx, big.dy, 2.6), _navy);
}

/// Civil engineering: an arch over a gorge carries a road.
void paintBridge(SubjectPaper p) {
  p.wall();
  double arch(double x) => 23.4 + 25 * math.pow((x - 30) / 23, 2);
  p
    ..lay(
      Path()
        ..moveTo(-1, 21)
        ..lineTo(5, 22)
        ..quadraticBezierTo(8, 40, 16, 61)
        ..lineTo(-1, 61)
        ..close(),
      mixed(p.ground, Colors.black, .30),
    )
    ..lay(
      Path()
        ..moveTo(61, 21)
        ..lineTo(55, 22)
        ..quadraticBezierTo(52, 40, 44, 61)
        ..lineTo(61, 61)
        ..close(),
      mixed(p.ground, Colors.black, .38),
    );
  p
    ..lay(corners([12.6, 52.6, 47.4, 52.6, 44, 61, 16, 61]), _sky)
    ..line(
      Path()
        ..moveTo(21, 56.4)
        ..relativeLineTo(7, 0)
        ..moveTo(33, 58)
        ..relativeLineTo(6, 0),
      _cream,
      1.1,
    );
  final curve = Path()..moveTo(7, arch(7));
  for (var x = 7.0; x <= 53; x += 1) {
    curve.lineTo(x, arch(x));
  }
  for (final x in const [7.0, 12.4, 17.8, 42.2, 47.6, 53.0]) {
    p.line(
      corners([x, 20, x, arch(x)], close: false),
      _linen,
      1.7,
      round: false,
    );
  }
  p
    ..strip(curve, _cream, 3.6, lift: .8)
    ..cut(box(-2, 17, 62, 21.4), _gold, lift: .9)
    ..lay(box(-2, 20, 62, 21.4), SubjectPaper.amber)
    // A road without cars is hard to tell from a wall.
    ..cut(box(21, 11, 31.4, 17, 1), _cream, lift: .5)
    ..cut(
      Path()
        ..moveTo(32.2, 17)
        ..lineTo(32.2, 12.4)
        ..lineTo(35.2, 12.4)
        ..lineTo(37, 14.6)
        ..lineTo(37, 17)
        ..close(),
      _coral,
      lift: .5,
    )
    ..dot(24, 17, 1.4, _navy)
    ..dot(29, 17, 1.4, _navy)
    ..dot(34.8, 17, 1.4, _navy);
}

/// Electrical engineering: a pylon and its wires.
void paintPylon(SubjectPaper p) {
  p
    ..wall(table: 50)
    ..foot(31, 53.4, 24, 3);
  const arms = [(15.0, 13.0), (24.0, 17.0)];
  for (final (y, half) in arms) {
    for (final side in const [-1.0, 1.0]) {
      final end = 30 + side * half;
      p.line(
        Path()
          ..moveTo(end, y + 4)
          ..quadraticBezierTo(end + side * 9, y + 10, end + side * 22, y + 8),
        _gold,
        1.5,
      );
    }
  }
  final legs = Path()
    ..moveTo(30, 5)
    ..lineTo(27, 24)
    ..lineTo(20, 53)
    ..moveTo(30, 5)
    ..lineTo(33, 24)
    ..lineTo(40, 53);
  final bars = Path();
  for (final (top, a, bottom, b) in const [
    (15.0, 1.6, 24.0, 3.0),
    (24.0, 3.0, 34.0, 5.4),
    (34.0, 5.4, 44.0, 7.8),
    (44.0, 7.8, 53.0, 10.0),
  ]) {
    bars
      ..moveTo(30 - a, top)
      ..lineTo(30 + b, bottom)
      ..moveTo(30 + a, top)
      ..lineTo(30 - b, bottom)
      ..moveTo(30 - b, bottom - .4)
      ..lineTo(30 + b, bottom - .4);
  }
  p
    ..line(bars, _linen, 1.15)
    ..strip(legs, _cream, 2.3, lift: .7);
  for (final (y, half) in arms) {
    p.cut(
      corners([30 - half, y, 30, y - 3.4, 30 + half, y, 30, y + 1]),
      _cream,
      lift: .7,
    );
    for (final side in const [-1.0, 1.0]) {
      final end = 30 + side * half;
      p
        ..line(corners([end, y, end, y + 3], close: false), _navy, 2.1)
        ..dot(end, y + 4, 1.4, _gold);
    }
  }
}

/// Chemical engineering: columns, a tank, and the pipes between them.
void paintPlant(SubjectPaper p) {
  p
    ..wall(table: 48)
    ..foot(30, 52, 56, 5);
  final pipes = Path()
    ..moveTo(15, 9)
    ..lineTo(15, 5.4)
    ..lineTo(27.6, 5.4)
    ..lineTo(27.6, 20)
    ..moveTo(33, 28)
    ..lineTo(44, 28)
    ..lineTo(44, 34)
    ..moveTo(19, 46)
    ..lineTo(40, 46);
  p.strip(pipes, _gold, 2.4, lift: .6);
  for (final (l, r, top, color) in const [
    (9.0, 21.0, 9.0, _cream),
    (24.0, 34.0, 19.0, _linen),
  ]) {
    final column = Path()
      ..moveTo(l, 52)
      ..lineTo(l, top + 4)
      ..quadraticBezierTo(l, top, (l + r) / 2, top)
      ..quadraticBezierTo(r, top, r, top + 4)
      ..lineTo(r, 52)
      ..close();
    p
      ..cut(column, color, lift: .8)
      ..shade(column, box(r - 3.6, 0, r, 60), .13);
    for (var y = top + 9; y < 50; y += 9) {
      p.line(
        corners([l - .9, y, r + .9, y], close: false),
        color == _cream ? _navy : _slate,
        1.4,
        round: false,
      );
    }
  }
  p
    ..line(corners([40.6, 43, 38.6, 52], close: false), _linen, 1.9)
    ..line(corners([49.4, 43, 51.4, 52], close: false), _linen, 1.9);
  final tank = oval(45, 39.6, 9.2);
  p
    ..cut(tank, _cream, lift: .8)
    ..shade(tank, oval(49, 43, 9.4), .1)
    ..line(
      Path()
        ..moveTo(36, 39.6)
        ..quadraticBezierTo(45, 43, 54, 39.6),
      _coral,
      2,
      round: false,
    );
}

/// Construction: a crane beside a house that is still growing.
void paintCrane(SubjectPaper p) {
  p
    ..wall(table: 50)
    ..foot(37, 53.4, 42, 4);
  // The building, floor by floor.
  for (var i = 0; i < 3; i++) {
    final y = 52.6 - i * 7.2;
    for (final x in const [30.0, 38.6, 47.2, 54.0]) {
      p.lay(box(x, y - 6, x + 1.9, y), _linen);
    }
    p.cut(box(28, y - 7.4, 58, y - 5.2, .5), _cream, lift: .4);
    if (i == 0) {
      p
        ..lay(box(32.4, y - 4.8, 38, y), _sky)
        ..lay(box(41, y - 4.8, 46.6, y), _sky);
    }
  }
  // The mast and its jib.
  final lattice = Path();
  for (var y = 14.0; y < 49; y += 5) {
    lattice
      ..moveTo(12, y)
      ..lineTo(17, y + 2.5)
      ..lineTo(12, y + 5);
  }
  for (var x = 18.0; x < 50; x += 5) {
    lattice
      ..moveTo(x, 13)
      ..lineTo(x + 2.5, 9.6)
      ..lineTo(x + 5, 13);
  }
  p
    ..line(lattice, _gold, 1)
    ..strip(corners([12, 13, 12, 52], close: false), _gold, 1.6, lift: .5)
    ..strip(corners([17, 13, 17, 52], close: false), _gold, 1.6, lift: .5)
    ..strip(corners([3, 13, 55, 13], close: false), _gold, 1.9, lift: .5)
    ..line(corners([17, 9.6, 52, 9.6, 55, 13], close: false), _gold, 1.4)
    ..line(corners([5, 12.4, 14.5, 4, 40, 9.4], close: false), _cream, 1.1)
    ..cut(corners([12, 12, 14.5, 3.4, 17, 12]), _gold, lift: .5)
    ..cut(box(1.6, 13, 8, 19.6, .8), _cream, lift: .5)
    ..cut(box(16.4, 14, 22, 20, 1), _cream, lift: .5)
    ..lay(box(18.6, 15.2, 21, 17.8, .4), _navy)
    // What it lifts.
    ..line(corners([43, 13, 43, 18.4], close: false), _cream, 1)
    ..line(corners([38, 22.6, 43, 18.4, 48, 22.6], close: false), _cream, 1)
    ..cut(box(36, 22, 50, 25.2, .5), _coral, lift: .6)
    ..lay(box(9, 50.4, 20, 54.4, .6), _straw);
}

/// Architecture: the plan of a small house, under a set square.
void paintPlan(SubjectPaper p) {
  p.wall();
  p.turned(29, 29, -6, () {
    p
      ..cut(box(-23, -21, 23, 21, 1), _cream, lift: 1.2)
      // Walls, with openings for doors and a window.
      ..line(
        Path()
          ..moveTo(-6, 15)
          ..lineTo(-17, 15)
          ..lineTo(-17, -15)
          ..lineTo(17, -15)
          ..lineTo(17, 15)
          ..lineTo(3, 15)
          ..moveTo(-17, -1)
          ..lineTo(-9, -1)
          ..moveTo(0, -15)
          ..lineTo(0, -1)
          ..lineTo(-1, -1),
        _navy,
        2.6,
        round: false,
      )
      ..line(
        Path()
          ..moveTo(3, 15)
          ..lineTo(3, 6)
          ..arcToPoint(
            const Offset(-6, 15),
            radius: const Radius.circular(9),
            clockwise: false,
          ),
        _coral,
        1.3,
      )
      ..line(corners([5, -15, 13, -15], close: false), _sky, 2.8, round: false);
  });
  // Half a square, with a window in it.
  p.turned(36.6, 36, 8, () {
    final square = Path()
      ..fillType = PathFillType.evenOdd
      ..addPolygon(const [
        Offset(20, -23),
        Offset(20, 18),
        Offset(-21, 18),
      ], true)
      ..addPolygon(const [
        Offset(13.4, -7),
        Offset(13.4, 11.4),
        Offset(-5, 11.4),
      ], true);
    p.cut(square, _gold, lift: 1.1);
    final marks = Path();
    for (var x = -14.0; x < 17; x += 3.6) {
      marks
        ..moveTo(x, 18)
        ..relativeLineTo(0, -2.6);
    }
    p.line(marks, SubjectPaper.amber, .9, round: false);
  });
}
