import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'subject_paper.dart';

const _cream = SubjectPaper.cream, _linen = SubjectPaper.linen;
const _navy = SubjectPaper.navy, _slate = SubjectPaper.slate;
const _gold = SubjectPaper.gold, _amber = SubjectPaper.amber;
const _coral = SubjectPaper.coral, _sky = SubjectPaper.sky;
const _mint = SubjectPaper.mint;

/// Health: a stethoscope. Two ear tubes meet in one, and that ends in the
/// piece that listens.
void paintStethoscope(SubjectPaper p) {
  p.wall();
  final tube = Path()
    ..moveTo(25, 30)
    ..cubicTo(25, 44, 22, 53, 32, 53)
    ..cubicTo(43, 53, 36.4, 30, 43, 26)
    ..cubicTo(45.4, 24.6, 47.6, 26, 48, 29);
  final ears = Path()
    ..moveTo(14.6, 7.4)
    ..cubicTo(7, 10, 10, 22, 25, 31)
    ..moveTo(35.4, 7.4)
    ..cubicTo(43, 10, 40, 22, 25, 31);
  p
    ..strip(ears, _gold, 2.5, lift: .8)
    ..strip(tube, _cream, 4)
    ..line(corners([25, 29, 25, 34], close: false), _cream, 5)
    ..turned(15.6, 7, -20, () => p.cut(box(-2, -2.4, 4, 2.4, 2.2), _navy))
    ..turned(34.4, 7, 20, () => p.cut(box(-4, -2.4, 2, 2.4, 2.2), _navy))
    ..lay(box(45.4, 26.6, 50.8, 31, 1), _navy)
    ..cut(oval(48.4, 36, 8), _gold)
    ..lay(oval(48.4, 36, 5.6), _cream)
    ..light(oval(48.4, 36, 8), corners([40, 40, 40, 26, 54, 26]), .22);
}

/// Health: a steady heart on a screen.
void paintHeartbeat(SubjectPaper p) {
  p
    ..wall(table: 45)
    ..foot(31, 52.4, 44, 5)
    ..lay(box(14, 47, 20, 52.4, 1), _navy)
    ..lay(box(40, 47, 46, 52.4, 1), _navy)
    ..cut(box(5, 9, 55, 49, 4), _cream)
    ..lay(box(9, 13, 51, 38.4, 1.8), _navy)
    ..canvas.save()
    ..canvas.clipRect(const Rect.fromLTRB(9, 13, 51, 38.4));
  p
    ..line(
      Path()
        ..moveTo(8, 28)
        ..lineTo(15, 28)
        ..quadraticBezierTo(17.2, 24, 19.4, 28)
        ..lineTo(22, 28)
        ..lineTo(23.6, 30.4)
        ..lineTo(27, 16.6)
        ..lineTo(30.4, 34.6)
        ..lineTo(32.4, 28)
        ..lineTo(35, 28)
        ..quadraticBezierTo(38.4, 21.6, 41.8, 28)
        ..lineTo(52, 28),
      _mint,
      2.2,
    )
    ..canvas.restore();
  p
    ..dot(13, 43.6, 2.3, _coral)
    ..dot(20, 43.6, 2.3, _gold)
    ..line(corners([32, 43.6, 47, 43.6], close: false), _linen, 2.4);
}

/// Health: a bottle of medicine and two capsules.
void paintMedicine(SubjectPaper p) {
  p
    ..wall(table: 42)
    ..foot(25, 51, 32, 5);
  final bottle = Path()
    ..moveTo(17, 14)
    ..lineTo(31, 14)
    ..lineTo(31, 17)
    ..quadraticBezierTo(38, 19, 38, 25)
    ..lineTo(38, 48)
    ..quadraticBezierTo(38, 51, 35, 51)
    ..lineTo(13, 51)
    ..quadraticBezierTo(10, 51, 10, 48)
    ..lineTo(10, 25)
    ..quadraticBezierTo(10, 19, 17, 17)
    ..close();
  p
    ..cut(bottle, _gold)
    ..shade(bottle, box(31, 10, 40, 60), .14)
    ..cut(box(14.6, 6, 33.4, 14.6, 1.8), _cream, lift: .6)
    ..shade(box(14.6, 6, 33.4, 14.6, 1.8), box(28, 0, 34, 15), .1)
    ..lay(box(10, 27, 38, 44, 0), _cream)
    ..shade(box(10, 27, 38, 44), box(31, 20, 40, 50), .1)
    ..lay(box(10, 27, 38, 31, 0), _coral)
    ..line(corners([14, 35.4, 27, 35.4], close: false), _slate, 1.7)
    ..line(corners([14, 39.4, 22, 39.4], close: false), _slate, 1.7);
  for (final (x, y, turn, half) in const [
    (44.6, 42.0, -58.0, _coral),
    (45.0, 51.6, 8.0, _navy),
  ]) {
    p.turned(x, y, turn, () {
      final whole = box(-7.4, -3.4, 7.4, 3.4, 3.4);
      p
        ..cut(whole, _cream, lift: .8)
        ..canvas.save()
        ..canvas.clipRect(const Rect.fromLTRB(-9, -5, 0, 5));
      p
        ..lay(whole, half)
        ..canvas.restore();
    });
  }
}

/// Psychology: what goes on in a head, layer under layer.
void paintMind(SubjectPaper p) {
  p.wall();
  final head = Path()
    ..moveTo(17, 62)
    ..cubicTo(18.4, 54, 17, 49, 13, 43)
    ..cubicTo(3, 28, 11, 7, 29.6, 6.4)
    ..cubicTo(41, 6, 48.4, 13.6, 48.8, 22.6)
    ..cubicTo(48.8, 24.8, 48.2, 26, 48.8, 27.4)
    ..cubicTo(49.8, 30, 52.6, 32.6, 53.4, 34.8)
    ..cubicTo(53.8, 36.2, 51.6, 37, 50.2, 37.4)
    ..cubicTo(50.4, 38.8, 51.2, 39.6, 50.8, 40.6)
    ..cubicTo(50.5, 41.4, 49.4, 41.6, 49.4, 42)
    ..cubicTo(49.6, 42.8, 50.6, 43, 50.2, 44.2)
    ..cubicTo(49.8, 45.4, 48.4, 45.4, 48.6, 46.8)
    ..cubicTo(49.2, 50, 48, 52.4, 44.6, 52.6)
    ..cubicTo(41.4, 52.8, 38.6, 52, 37.4, 53.4)
    ..cubicTo(36.2, 55, 36.6, 58, 37, 62)
    ..close();
  p.cut(head, _cream, lift: 1.2);
  // Openings in the paper, each a little deeper.
  for (final (x, y, scale, color) in const [
    (28.4, 25.6, 1.0, _navy),
    (27.0, 26.2, .77, _coral),
    (25.4, 26.8, .54, _gold),
    (23.8, 27.2, .30, _cream),
  ]) {
    p.canvas
      ..save()
      ..translate(x, y)
      ..scale(scale);
    final gap = Path()
      ..moveTo(-15, 3)
      ..cubicTo(-17, -9, -7, -15, 2, -14.4)
      ..cubicTo(11, -13.8, 16.6, -7, 14.6, .6)
      ..cubicTo(13, 7, 7, 6.6, 3.4, 10)
      ..cubicTo(-1, 14.6, -13, 14, -15, 3)
      ..close();
    p
      ..lay(gap, color)
      ..shade(
        gap,
        Path.combine(
          PathOperation.difference,
          gap,
          gap.shift(const Offset(1.5, 2)),
        ),
        .2,
      )
      ..canvas.restore();
  }
}

/// Psychology: an ink blot on a sheet that was folded.
void paintInkBlot(SubjectPaper p) {
  p.wall();
  p.turned(30, 30.4, 3, () {
    p.cut(box(-23, -21, 23, 21, 1.6), _cream, lift: 1.2);
    p.shade(box(-23, -21, 23, 21, 1.6), box(0, -21, 23, 21), .05);
    for (final way in const [1.0, -1.0]) {
      p.canvas
        ..save()
        ..scale(way, 1);
      p
        ..lay(
          Path()
            ..moveTo(-.2, -8)
            ..cubicTo(3, -8, 3, -13, 7, -15.4)
            ..cubicTo(11, -17.4, 18.6, -14.6, 17.8, -8.6)
            ..cubicTo(17.2, -4, 12, -5, 11.6, -2)
            ..cubicTo(11.2, .8, 16.4, .6, 15.6, 5)
            ..cubicTo(15, 9, 9.6, 8.4, 7, 6.4)
            ..cubicTo(4.4, 5, 4, 9, 3.4, 12)
            ..cubicTo(2.8, 14.6, 1, 14.4, -.2, 14.4)
            ..close(),
          _navy,
        )
        ..lay(
          Path()
            ..moveTo(7.4, 10.4)
            ..cubicTo(10, 8.6, 15.6, 9.6, 15, 13.4)
            ..cubicTo(14.4, 17, 10, 18.2, 8, 16)
            ..cubicTo(6.4, 14.4, 5.6, 11.8, 7.4, 10.4)
            ..close(),
          _coral,
        )
        ..dot(19, -1.6, 1.2, _navy)
        ..dot(18.4, 9.4, .9, _coral)
        ..dot(3.4, -14.6, 1.3, _navy)
        ..canvas.restore();
    }
    p.line(corners([0, -21, 0, 21], close: false), _linen, .8, round: false);
  });
}

/// The inside of cells: the thread of life, wound to the right as it is.
void paintHelix(SubjectPaper p) {
  p.wall();
  p.turned(30, 30, 24, () {
    const turnHigh = 41.0, wide = 11.6, from = -40.0, to = 40.0;
    // Towards us where [near] is above zero.
    (double, double) at(double y, double shift) {
      final a = y / turnHigh * 2 * math.pi + shift;
      return (wide * math.cos(a), math.sin(a));
    }

    const shifts = [.5, 3.1];
    void strands({required bool near}) {
      for (final (i, shift) in shifts.indexed) {
        Path? piece;
        final pieces = <Path>[];
        for (var y = from; y <= to; y += .5) {
          final (x, z) = at(y, shift);
          if ((z >= 0) == near) {
            if (piece == null) {
              pieces.add(piece = Path()..moveTo(x, y));
            } else {
              piece.lineTo(x, y);
            }
          } else {
            piece = null;
          }
        }
        for (final piece in pieces) {
          if (near) {
            p.strip(piece, i == 0 ? _cream : _gold, 4.4, lift: .7);
          } else {
            p.line(piece, i == 0 ? _linen : _amber, 4.4);
          }
        }
      }
    }

    strands(near: false);
    var n = 0;
    for (var y = from; y <= to; y += 5.1, n++) {
      final (a, _) = at(y, shifts[0]);
      final (b, _) = at(y, shifts[1]);
      final middle = (a + b) / 2;
      final colors = n.isEven ? (_sky, _coral) : (_mint, _navy);
      p
        ..line(corners([a, y, middle, y], close: false), colors.$1, 2)
        ..line(
          corners([middle, y, b, y], close: false),
          colors.$2,
          2,
          round: false,
        );
    }
    strands(near: true);
  });
}
