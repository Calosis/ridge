import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../scene_light.dart';
import 'subject_paper.dart';

const _cream = SubjectPaper.cream, _linen = SubjectPaper.linen;
const _straw = SubjectPaper.straw;
const _navy = SubjectPaper.navy, _slate = SubjectPaper.slate;
const _gold = SubjectPaper.gold, _amber = SubjectPaper.amber;
const _coral = SubjectPaper.coral, _sky = SubjectPaper.sky;
const _mint = SubjectPaper.mint;

/// Languages: a pen, and the line that it writes.
void paintPen(SubjectPaper p) {
  p.wall();
  p.turned(29, 32, -5, () {
    p
      ..cut(box(-23, -20, 21, 22, 1.4), _cream, lift: 1.2)
      ..line(corners([-18, -13, 4, -13], close: false), _linen, 2)
      ..line(corners([-18, -6.4, 0, -6.4], close: false), _linen, 2);
    // A line of writing, too small for letters.
    final writing = Path()..moveTo(-18, 7);
    for (final (i, high) in const [5.0, 3.0, 6.4, 3.4, 4.4].indexed) {
      final x = -18.0 + i * 4.1;
      writing
        ..quadraticBezierTo(x + 1, 7 - high * 1.5, x + 2, 7)
        ..quadraticBezierTo(x + 3, 7 + high * .5, x + 4.1, 7);
    }
    p
      ..line(writing, const Color(0xFF3D73B4), 1.9)
      ..line(corners([-18, 15.4, 12, 15.4], close: false), _linen, 2);
  });
  p.turned(33.4, 38.8, -49, () {
    final nib = Path()
      ..moveTo(9.4, -4)
      ..lineTo(9.4, 4)
      ..cubicTo(5, 3.8, 1.6, 1.8, -1.6, 0)
      ..cubicTo(1.6, -1.8, 5, -3.8, 9.4, -4)
      ..close();
    p
      ..cut(box(12, -4.4, 42, 4.4, 2), _navy, lift: 1.2)
      ..light(box(12, -4.4, 42, 4.4), box(12, -3.2, 42, -1.8), .2)
      ..lay(box(16, -4.4, 18.4, 4.4), _gold)
      ..cut(box(9, -3.5, 13, 3.5, .6), _slate, lift: .6)
      ..cut(nib, _gold, lift: .7)
      ..line(corners([-1, 0, 5, 0], close: false), _navy, .9)
      ..dot(5.6, 0, 1, _navy);
  });
}

/// Languages: two who talk.
void paintTalk(SubjectPaper p) {
  p.wall();
  final first = Path()
    ..moveTo(11, 8)
    ..lineTo(37, 8)
    ..quadraticBezierTo(43, 8, 43, 14)
    ..lineTo(43, 24)
    ..quadraticBezierTo(43, 30, 37, 30)
    ..lineTo(20, 30)
    ..lineTo(11.6, 37.4)
    ..lineTo(12, 30)
    ..quadraticBezierTo(5, 30, 5, 24)
    ..lineTo(5, 14)
    ..quadraticBezierTo(5, 8, 11, 8)
    ..close();
  final second = Path()
    ..moveTo(26, 27)
    ..lineTo(49, 27)
    ..quadraticBezierTo(55, 27, 55, 33)
    ..lineTo(55, 40)
    ..quadraticBezierTo(55, 46, 49, 46)
    ..lineTo(48.4, 53.4)
    ..lineTo(40, 46)
    ..lineTo(26, 46)
    ..quadraticBezierTo(20, 46, 20, 40)
    ..lineTo(20, 33)
    ..quadraticBezierTo(20, 27, 26, 27)
    ..close();
  // Two languages: one flows, the other goes in steps.
  final waves = Path();
  for (final (y, many) in const [(15.4, 4), (22.6, 3)]) {
    waves.moveTo(12, y);
    for (var i = 0; i < many; i++) {
      final x = 12.0 + i * 6;
      waves
        ..quadraticBezierTo(x + 1.5, y - 3.4, x + 3, y)
        ..quadraticBezierTo(x + 4.5, y + 3.4, x + 6, y);
    }
  }
  final steps = Path();
  for (final (y, parts) in const [
    (33.4, [(27.0, 3.0), (34.6, 7.0), (46.0, 2.4)]),
    (39.8, [(27.0, 8.0), (39.6, 3.0)]),
  ]) {
    for (final (x, long) in parts) {
      steps
        ..moveTo(x, y)
        ..relativeLineTo(long, 0);
    }
  }
  p
    ..cut(first, _cream, lift: 1.1)
    ..line(waves, _navy, 2.2)
    ..cut(second, _gold, lift: 1.1)
    ..line(steps, _navy, 2.4);
}

/// History: an hourglass.
void paintHourglass(SubjectPaper p) {
  p
    ..wall(table: 43)
    ..foot(31, 53.4, 34, 4)
    ..lay(box(15, 9, 17.6, 51), _straw)
    ..lay(box(42.4, 9, 45, 51), _straw);
  final glass = Path()
    ..moveTo(19.6, 10)
    ..lineTo(40.4, 10)
    ..cubicTo(40.4, 22, 32, 25, 31.4, 30)
    ..cubicTo(32, 35, 40.4, 38, 40.4, 50)
    ..lineTo(19.6, 50)
    ..cubicTo(19.6, 38, 28, 35, 28.6, 30)
    ..cubicTo(28, 25, 19.6, 22, 19.6, 10)
    ..close();
  p.canvas
    ..drawPath(glass, Paint()..color = Colors.white.withValues(alpha: .30))
    ..save()
    ..clipPath(glass);
  p
    ..lay(box(15, 17.6, 45, 31), _gold)
    ..lay(oval(30, 17.6, 9, 1.5), const Color(0xFFFFD98A))
    ..line(corners([30, 28, 30, 48], close: false), _gold, 1.5)
    ..lay(
      Path()
        ..moveTo(18, 52)
        ..quadraticBezierTo(25, 45, 30, 38.6)
        ..quadraticBezierTo(35, 45, 42, 52)
        ..close(),
      _gold,
    )
    ..shade(glass, box(34.6, 5, 46, 55), .08)
    ..canvas.restore();
  p
    ..line(glass, _cream, 1.7)
    ..cut(box(12, 5.4, 48, 10.4, 1.8), _cream, lift: .8)
    ..cut(box(12, 49, 48, 54, 1.8), _cream, lift: .8);
}

/// Politics: a paper on its way into the ballot box. Nothing is on it yet.
void paintBallot(SubjectPaper p) {
  p
    ..wall(table: 42)
    ..foot(31, 53, 46, 5);
  p.turned(30.6, 27, 5, () {
    p
      ..cut(box(-9.6, -22, 9.6, 6, .8), _cream)
      ..line(corners([-6, -18, 2.4, -18], close: false), _slate, 1.8);
    for (final (i, y) in const [-12.6, -6.8].indexed) {
      p
        ..canvas.drawRRect(
          RRect.fromLTRBR(-6, y - 2, -2, y + 2, const Radius.circular(.5)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1
            ..color = p.own(_navy),
        )
        ..line(
          corners([.6, y, 5.6 - i, y], close: false),
          const Color(0xFF8E9AA8),
          1.6,
        );
    }
  });
  final front = box(8, 30, 52, 53, 1.6);
  p
    ..cut(front, _gold)
    ..shade(front, box(8, 30, 52, 32.4), .14)
    ..cut(
      corners([12.6, 24, 47.4, 24, 55, 30.4, 5, 30.4]),
      const Color(0xFFFFCF73),
      lift: .5,
    )
    ..lay(corners([18.6, 26, 41.4, 26, 43.4, 28.4, 16.6, 28.4]), _navy)
    ..lay(box(24, 36, 36, 46, 1.4), _navy)
    ..line(
      Path()
        ..moveTo(27.4, 38.6)
        ..lineTo(27.4, 36)
        ..arcToPoint(const Offset(32.6, 36), radius: const Radius.circular(2.6))
        ..lineTo(32.6, 38.6),
      _navy,
      1.9,
    )
    ..dot(30, 41, 1.5, _gold);
  // The part of the paper that is still outside hides the slot behind it.
  p.canvas
    ..save()
    ..clipRect(const Rect.fromLTRB(0, 23.4, 60, 27.4));
  p
    ..turned(30.6, 27, 5, () => p.lay(box(-9.6, -22, 9.6, 6), _cream))
    ..canvas.restore();
}

/// Society: people cut from one sheet, hand in hand.
void paintPaperChain(SubjectPaper p) {
  p.wall();
  // Each half figure is the mirror of the next, as folded paper gives it.
  final person = Path()
    ..addOval(Rect.fromCircle(center: const Offset(0, -13), radius: 4.7))
    ..addPath(
      Path()
        ..moveTo(-2, -8.6)
        ..lineTo(2, -8.6)
        ..cubicTo(6, -8, 7, -3, 9.2, -2.2)
        ..lineTo(9.2, 2)
        ..cubicTo(7, 2, 5.6, 0, 4.4, -2)
        ..lineTo(5.6, 8)
        ..lineTo(5, 19)
        ..lineTo(1.2, 19)
        ..lineTo(0, 9.4)
        ..lineTo(-1.2, 19)
        ..lineTo(-5, 19)
        ..lineTo(-5.6, 8)
        ..lineTo(-4.4, -2)
        ..cubicTo(-5.6, 0, -7, 2, -9.2, 2)
        ..lineTo(-9.2, -2.2)
        ..cubicTo(-7, -3, -6, -8, -2, -8.6)
        ..close(),
      Offset.zero,
    );
  const wide = 18.2;
  final all = [
    for (var i = -2; i <= 2; i++)
      person.shift(Offset(30 + i * wide, 31.4 + (i.isEven ? .7 : -.7))),
  ];
  final chain = Path();
  for (final one in all) {
    chain.addPath(one, Offset.zero);
  }
  p.cut(chain, _cream, lift: 1.3);
  for (final (i, one) in all.indexed) {
    // Gold at the edges: cream would run into a white card.
    p
      ..lay(one, i.isEven ? _gold : _cream)
      ..shade(one, box(30 + (i - 2) * wide, 0, 30 + (i - 1.5) * wide, 60), .09);
  }
}

/// Philosophy: three bars that can be drawn, and cannot be.
void paintImpossible(SubjectPaper p) {
  p.wall();
  const hole = 4.5, wide = 5.2;
  const r0 = hole, r1 = hole + wide, r2 = hole + 2 * wide;
  Offset normal(int side) {
    final a = (90 + side % 3 * 120) * math.pi / 180;
    return Offset(math.cos(a), math.sin(a));
  }

  // Where the line [a] away on one side meets the line [b] away on the other.
  Offset meet(int one, double a, int other, double b) {
    final m = normal(one), n = normal(other);
    final d = m.dx * n.dy - m.dy * n.dx;
    return Offset((a * n.dy - b * m.dy) / d, (b * m.dx - a * n.dx) / d) +
        const Offset(30, 34);
  }

  final bars = [
    for (var i = 0; i < 3; i++)
      Path()..addPolygon([
        meet(i, r2, i + 1, r1),
        meet(i, r2, i + 2, r1),
        meet(i, r1, i + 2, r2),
        meet(i, r1, i + 1, r0),
        meet(i + 1, r0, i + 2, r0),
        meet(i + 1, r1, i + 2, r0),
      ], true),
  ];
  p.cut(
    Path()
      ..addPath(bars[0], Offset.zero)
      ..addPath(bars[1], Offset.zero)
      ..addPath(bars[2], Offset.zero),
    _cream,
    lift: 1.3,
  );
  for (final (i, color) in const [_navy, _cream, _gold].indexed) {
    p
      ..lay(bars[i], color)
      ..line(bars[i], color, .4);
  }
}

/// Education: a board with drawings in chalk.
void paintBoard(SubjectPaper p) {
  p
    ..wall(table: 48)
    ..foot(30, 55, 44, 3)
    ..line(corners([15, 44, 11, 55], close: false), _straw, 2.8)
    ..line(corners([45, 44, 49, 55], close: false), _straw, 2.8)
    ..cut(box(4, 8, 56, 44.6, 2), _gold)
    ..lay(box(7.4, 11.4, 52.6, 41, .8), _navy)
    ..line(corners([12.6, 35, 20, 18.4, 27.4, 35]), _cream, 1.8)
    ..line(oval(38.4, 23.4, 7), _mint, 1.8)
    ..line(
      Path()
        ..moveTo(31.6, 37)
        ..quadraticBezierTo(33.8, 34.6, 36, 37)
        ..quadraticBezierTo(38.2, 39.4, 40.4, 37)
        ..quadraticBezierTo(42.6, 34.6, 44.8, 37),
      _coral,
      1.7,
    )
    ..cut(box(2, 43, 58, 47, 1.2), _amber, lift: .6)
    ..lay(box(12, 41, 18, 43.2, .8), _cream)
    ..lay(box(46, 40.4, 52, 43.2, .8), _slate);
}

/// Knowledge and libraries: books on a shelf.
void paintShelf(SubjectPaper p) {
  p.wall();
  void book(double x, double wide, double high, Color color, Color band) {
    final back = box(x, 47 - high, x + wide, 47, 1.1);
    p
      ..cut(back, color, lift: .7)
      ..lay(box(x, 47 - high + 4, x + wide, 47 - high + 6.2), band)
      ..lay(box(x, 40, x + wide, 42), band)
      ..shade(back, box(x + wide - 1.8, 0, x + wide, 60), .12);
  }

  book(4, 8.4, 34, _cream, _coral);
  book(12.8, 6.6, 28, _gold, _navy);
  book(19.8, 9.4, 37, _navy, _gold);
  book(29.6, 6.8, 30, _coral, _cream);
  // Leans on its neighbour.
  p.turned(44, 47, -13, () {
    final back = box(0, -32, 8.2, 0, 1.1);
    p
      ..cut(back, _sky, lift: .7)
      ..lay(box(0, -28, 8.2, -25.8), _cream)
      ..lay(box(0, -7, 8.2, -5), _cream)
      ..shade(back, box(6.4, -32, 8.2, 0), .12);
  });
  p
    ..cut(box(-2, 47, 62, 51.4), _gold, lift: .9)
    ..lay(box(-2, 49.8, 62, 51.4), _amber);
}

/// Art: a palette and a brush.
void paintPalette(SubjectPaper p) {
  p.wall();
  final board = Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(30, 9)
    ..cubicTo(45, 8, 56, 17, 55, 30)
    ..cubicTo(54.4, 38, 47, 38, 42, 37.4)
    ..cubicTo(37, 37, 34.6, 40, 36.6, 44)
    ..cubicTo(39, 49, 35, 52.4, 29, 52)
    ..cubicTo(14, 51, 4.6, 42, 5, 30)
    ..cubicTo(5.4, 18, 16, 10, 30, 9)
    ..close()
    ..addOval(
      Rect.fromCenter(center: const Offset(26.4, 43.4), width: 7.4, height: 6),
    );
  p
    ..cut(board, _cream, lift: 1.2)
    ..lay(oval(14.4, 34, 4.4, 4), _coral)
    ..lay(oval(15.4, 23, 4.2, 4), _gold)
    ..lay(oval(25.6, 16.4, 4.4, 3.8), const Color(0xFF3F8A74))
    ..lay(oval(37.4, 17, 4.2, 3.8), const Color(0xFF3D73B4))
    ..lay(oval(46.4, 24.6, 4, 4), _navy);
  p.turned(28, 31.4, 43, () {
    p
      ..cut(
        Path()
          ..moveTo(10, -2.1)
          ..lineTo(40, -1)
          ..lineTo(40, 1)
          ..lineTo(10, 2.1)
          ..close(),
        _amber,
        lift: 1.1,
      )
      ..cut(box(3, -2.4, 11, 2.4, .6), _linen, lift: .8)
      ..cut(
        Path()
          ..moveTo(3.4, -2.5)
          ..quadraticBezierTo(-3, -3.4, -7.4, 0)
          ..quadraticBezierTo(-3, 3.4, 3.4, 2.5)
          ..close(),
        _coral,
        lift: .7,
      );
  });
}

/// Music: a grand piano, as one sees it from the hall. The keys are on the
/// left, and the lid opens towards us.
void paintPiano(SubjectPaper p) {
  p
    ..wall(table: 45)
    ..canvas.drawOval(
      const Rect.fromLTRB(3, 49, 57, 57),
      Paint()..color = lampNear.withValues(alpha: .24),
    )
    ..cut(
      Path()
        ..moveTo(14.6, 30)
        ..lineTo(40, 9.6)
        ..quadraticBezierTo(51, 3.6, 54.4, 13)
        ..quadraticBezierTo(55.6, 21, 53, 30)
        ..close(),
      _cream,
    )
    ..lay(
      Path()
        ..moveTo(20.6, 29)
        ..lineTo(41, 12.4)
        ..quadraticBezierTo(49.4, 8, 51.6, 14.8)
        ..quadraticBezierTo(52.6, 21, 50.6, 29)
        ..close(),
      _amber,
    )
    ..lay(corners([31, 29, 45.2, 10.8, 49, 11.6, 38, 29]), _gold)
    ..line(corners([38, 30, 42.4, 13], close: false), _navy, 1.4)
    ..cut(corners([15, 29.4, 18, 20.6, 24, 20.6, 21.6, 29.4]), _sky, lift: .4);
  final body = Path()
    ..moveTo(5, 33)
    ..lineTo(12, 33)
    ..lineTo(13.4, 29)
    ..lineTo(52, 29)
    ..quadraticBezierTo(55, 29.4, 55, 33)
    ..lineTo(54.4, 39.4)
    ..lineTo(5, 39.4)
    ..close();
  for (final x in const [9.4, 34.0, 50.0]) {
    p
      ..lay(
        corners([x - 1.8, 38, x + 1.8, 38, x + 1, 52.4, x - 1, 52.4]),
        _linen,
      )
      ..dot(x, 53, 1.5, _gold);
  }
  p
    ..cut(body, _cream, lift: .8)
    ..shade(body, box(0, 36.6, 60, 40), .12)
    ..lay(box(5, 32, 12.6, 34.4), _navy)
    ..lay(box(13.4, 28.6, 53, 30), _navy);
}

/// Music: a marimba and its two sticks, seen from above.
void paintMarimba(SubjectPaper p) {
  p
    ..wall()
    ..strip(corners([5, 19, 56, 25], close: false), _navy, 2.8, lift: .8)
    ..strip(corners([5, 45, 56, 38], close: false), _navy, 2.8, lift: .8);
  const bars = 7;
  for (var i = 0; i < bars; i++) {
    final x = 5.4 + i * 7.2;
    final up = 13.4 + i * 1.3, down = 51 - i * 1.4;
    final bar = box(x, up, x + 5.8, down, 1.2);
    p
      ..cut(bar, i.isEven ? _cream : _gold, lift: .7)
      ..shade(bar, box(x + 4, 0, x + 6, 60), .1)
      ..dot(x + 2.9, 19 + (x + 2.9 - 5) * 6 / 51, .85, _navy)
      ..dot(x + 2.9, 45 - (x + 2.9 - 5) * 7 / 51, .85, _navy);
  }
  for (final (x, y, turn) in const [(23.0, 33.4, 62.0), (38.6, 30.0, 38.0)]) {
    p.turned(x, y, turn, () {
      p
        ..strip(corners([0, 0, 38, 0], close: false), _linen, 1.9, lift: 1.2)
        ..cut(oval(0, 0, 4.4), _coral, lift: 1.2)
        ..dot(-1.2, -1.2, 1.3, const Color(0xFFF3A48E));
    });
  }
}

/// Theatre and dance: the curtain is open, and the light is on.
void paintStage(SubjectPaper p) {
  p
    ..wall(table: 42)
    ..canvas.drawPath(
      corners([25, -1, 34, -1, 47, 49, 13, 49]),
      Paint()..color = lampNear.withValues(alpha: .34),
    )
    ..canvas.drawOval(
      const Rect.fromLTRB(12, 45, 48, 54),
      Paint()..color = lampNear.withValues(alpha: .62),
    )
    // A chair waits for whoever comes on.
    ..foot(30, 50.6, 14, 2.6)
    ..line(corners([26, 40, 25.4, 50.4], close: false), _navy, 1.6)
    ..line(corners([34, 40, 34.6, 50.4], close: false), _navy, 1.6)
    ..line(corners([26.6, 27, 26.6, 40], close: false), _navy, 1.6)
    ..line(corners([33.4, 27, 33.4, 40], close: false), _navy, 1.6)
    ..lay(box(25.8, 26, 34.2, 32, 1.4), _navy)
    ..lay(box(25, 38.6, 35, 41.4, 1), _navy);
  for (final right in const [false, true]) {
    p.canvas.save();
    if (right) {
      p.canvas
        ..translate(SubjectPaper.side, 0)
        ..scale(-1, 1);
    }
    final cloth = Path()
      ..moveTo(-1, -1)
      ..lineTo(23, -1)
      ..quadraticBezierTo(21, 20, 8.6, 31.6)
      ..quadraticBezierTo(12.6, 42, 12, 51)
      ..lineTo(-1, 51)
      ..close();
    p
      ..cut(cloth, _gold, lift: right ? .6 : 1)
      ..canvas.save()
      ..canvas.clipPath(cloth);
    for (final x in const [17.6, 11.4, 5.2]) {
      p.canvas.drawPath(
        Path()
          ..moveTo(x, -1)
          ..quadraticBezierTo(x * .9, 18, x * .38, 31.6)
          ..quadraticBezierTo(x * .56, 42, x * .54, 52),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = p.own(_amber),
      );
    }
    p
      ..lay(box(-1, 30, 10, 33.2), _coral)
      ..canvas.restore()
      ..canvas.restore();
  }
  final frill = Path()
    ..moveTo(-1, -1)
    ..lineTo(61, -1)
    ..lineTo(61, 7);
  for (var i = 0; i < 5; i++) {
    frill.quadraticBezierTo(55 - i * 12.2, 14, 49 - i * 12.2, 7);
  }
  p.cut(frill..close(), _coral, lift: .8);
}

/// Film and media: a clapper, open.
void paintClapper(SubjectPaper p) {
  p.wall();
  p.turned(30, 34, -5, () {
    p
      ..cut(box(-23, -9, 23, 19.6, 2), _cream, lift: 1.2)
      ..lay(box(-21, -9, 21, 17.6, 1), _navy);
    void stick(void Function() place) {
      p.canvas.save();
      place();
      final bar = box(0, -7, 46, 0, 1);
      p
        ..cut(bar, _cream, lift: .8)
        ..canvas.save()
        ..canvas.clipPath(bar);
      for (var x = -4.0; x < 50; x += 12) {
        p.lay(corners([x, 0, x + 5, -7, x + 11, -7, x + 6, 0]), _navy);
      }
      p.canvas
        ..restore()
        ..restore();
    }

    stick(() => p.canvas.translate(-23, -2));
    stick(
      () => p.canvas
        ..translate(-23, -9.4)
        ..rotate(-.30),
    );
    p
      ..dot(-19.6, -8.4, 2.2, _gold)
      ..line(corners([-18, 4.4, 18, 4.4], close: false), _slate, 1.2)
      ..line(corners([-18, 11, 18, 11], close: false), _slate, 1.2)
      ..line(corners([-4, 4.4, -4, 15.6], close: false), _slate, 1.2)
      ..lay(corners([5.4, 6.6, 5.4, 15.4, 12.6, 11]), _coral);
  });
}
