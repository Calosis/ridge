import 'package:material_ui/material_ui.dart';

import 'subject_paper.dart';

const _cream = SubjectPaper.cream, _linen = SubjectPaper.linen;
const _navy = SubjectPaper.navy, _slate = SubjectPaper.slate;
const _gold = SubjectPaper.gold, _amber = SubjectPaper.amber;
const _coral = SubjectPaper.coral, _sky = SubjectPaper.sky;
const _mint = SubjectPaper.mint;

/// Finance: three piles of coins, one higher than the other.
void paintCoins(SubjectPaper p) {
  p.wall(table: 43);
  for (final (x, foot, many) in const [
    (13.6, 50.0, 2),
    (30.0, 52.0, 4),
    (46.4, 50.0, 7),
  ]) {
    const rx = 8.4, ry = 2.7, high = 4.6;
    p.foot(x, foot + .6, rx * 2.3, ry * 2.3);
    for (var i = 0; i < many; i++) {
      final y = foot - i * high;
      // Nobody piles them up quite straight.
      final at = x + const [0.0, .7, -.4, .5, -.6, .3, -.2][i];
      final edge = Path()
        ..moveTo(at - rx, y - high)
        ..lineTo(at - rx, y)
        ..arcToPoint(
          Offset(at + rx, y),
          radius: const Radius.elliptical(rx, ry),
          clockwise: false,
        )
        ..lineTo(at + rx, y - high)
        ..close();
      p
        ..lay(edge, i.isEven ? _gold : const Color(0xFFEFAE3A))
        ..shade(edge, box(at + rx * .35, 0, at + rx, 60), .13)
        ..line(
          Path()
            ..moveTo(at - rx, y)
            ..arcToPoint(
              Offset(at + rx, y),
              radius: const Radius.elliptical(rx, ry),
              clockwise: false,
            ),
          _amber,
          .9,
          round: false,
        )
        ..lay(oval(at, y - high, rx, ry), const Color(0xFFFFD98A));
      if (i == many - 1) {
        p.canvas.drawPath(
          oval(at, y - high, rx - 2.2, ry - .8),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = .9
            ..color = p.own(_amber),
        );
      }
    }
  }
}

/// Economics: what is offered and what is wanted meet at a price.
void paintMarket(SubjectPaper p) {
  p.wall();
  const meet = Offset(32.4, 30.4);
  final guides = Path();
  for (var x = 12.0; x < meet.dx - 2; x += 5) {
    guides
      ..moveTo(x, meet.dy)
      ..relativeLineTo(2, 0);
  }
  for (var y = meet.dy + 5; y < 49; y += 5) {
    guides
      ..moveTo(meet.dx, y)
      ..relativeLineTo(0, 2);
  }
  p
    ..line(guides, _cream, 1.5)
    ..strip(corners([9, 7, 9, 51, 54, 51], close: false), _cream, 2.6, lift: .7)
    ..strip(
      Path()
        ..moveTo(16, 11)
        ..cubicTo(19, 24, 33, 35, 52, 40),
      _cream,
      3.8,
      lift: .9,
    )
    ..strip(
      Path()
        ..moveTo(16, 42)
        ..cubicTo(30, 38, 44, 26, 50, 10),
      _gold,
      3.8,
      lift: .9,
    )
    ..cut(oval(meet.dx, meet.dy, 4), _navy, lift: .6);
}

/// Accounting: a calculator, and the strip of paper that adds it up.
void paintCalculator(SubjectPaper p) {
  p.wall();
  p.turned(30, 30, -5, () {
    p.cut(
      Path()
        ..moveTo(2, -25)
        ..lineTo(21, -25)
        ..lineTo(21, 19)
        ..lineTo(18.6, 16.8)
        ..lineTo(16.2, 19)
        ..lineTo(13.8, 16.8)
        ..lineTo(11.4, 19)
        ..lineTo(9, 16.8)
        ..lineTo(6.6, 19)
        ..lineTo(4.2, 16.8)
        ..lineTo(2, 19)
        ..close(),
      _cream,
      lift: 1.2,
    );
    for (final (i, long) in const [4.0, 5.4, 3.2, 5.0, 4.2].indexed) {
      final y = -19.0 + i * 5;
      p.line(corners([18, y, 18 - long, y], close: false), _slate, 1.7);
    }
    p
      ..line(corners([9.6, 6.6, 18, 6.6], close: false), _coral, 2.2)
      ..cut(box(-21, -19, 8, 24, 3.4), _navy, lift: 1.1)
      ..lay(box(-17.6, -15.4, 4.6, -7, 1.4), _mint);
    for (var row = 0; row < 4; row++) {
      for (var i = 0; i < 3; i++) {
        final x = -17.6 + i * 7.8, y = -3.2 + row * 6.3;
        p.lay(
          box(x, y, x + 6.4, y + 4.6, 1.3),
          i == 2 ? (row == 3 ? _coral : _gold) : _linen,
        );
      }
    }
  });
}

/// Accounting: an account book, with a column of figures on each side.
void paintLedger(SubjectPaper p) {
  p.wall();
  p.turned(30, 31, -4, () {
    p
      ..cut(box(-25, -18.6, 25, 20.4, 2.4), _navy, lift: 1.2)
      ..lay(box(-23, -20, 0, 18, 1.4), _cream)
      ..lay(box(0, -20, 23, 18, 1.4), _cream)
      ..shade(box(-23, -20, 0, 18, 1.4), box(-3.4, -20, 0, 18), .10)
      ..shade(box(-23, -20, 0, 18, 1.4), box(-1.6, -20, 0, 18), .10)
      ..line(corners([-9.6, -14.6, -9.6, 14], close: false), _coral, 1.1)
      ..line(corners([13.6, -14.6, 13.6, 14], close: false), _coral, 1.1);
    const left = [7.0, 5.4, 8.2, 6.0, 7.4], right = [7.4, 8.4, 5.2, 7.0, 6.0];
    for (var i = 0; i < 5; i++) {
      final y = -13.0 + i * 6.2;
      p
        ..line(corners([-20, y, -20 + left[i], y], close: false), _slate, 1.8)
        ..line(corners([-6.6, y, -3.6, y], close: false), _slate, 1.8)
        ..line(corners([3, y, 3 + right[i], y], close: false), _slate, 1.8)
        ..line(corners([16.4, y, 20, y], close: false), _slate, 1.8);
    }
  });
  p.turned(43, 41, -52, () {
    p
      ..cut(box(-10, -2.3, 14, 2.3, 1), _gold, lift: 1)
      ..shade(box(-10, -2.3, 14, 2.3, 1), box(-10, .5, 14, 3), .14)
      ..lay(corners([-10, -2.3, -10, 2.3, -16, 0]), _linen)
      ..lay(corners([-13.9, -.8, -13.9, .8, -16, 0]), _navy);
  });
}

/// Finance: how a price went, day by day.
void paintPrices(SubjectPaper p) {
  p.wall();
  p.turned(30, 30, 3, () {
    p
      ..cut(box(-25.6, -22.4, 25.6, 22.4, 3), _cream, lift: 1.2)
      ..lay(box(-23, -19.8, 23, 19.8, 1.4), _navy)
      ..line(corners([-20, -9, 20, -9], close: false), _slate, .9)
      ..line(corners([-20, 4, 20, 4], close: false), _slate, .9);
    for (final (i, (low, high, top, foot, up)) in const [
      (15.0, 3.0, 5.6, 12.6, true),
      (12.0, .4, 2.6, 9.4, true),
      (13.6, 1.6, 4.0, 11.0, false),
      (8.0, -7.0, -4.0, 5.4, true),
      (2.0, -9.6, -7.4, -.6, false),
      (-2.0, -17.0, -14.4, -4.6, true),
    ].indexed) {
      final x = -16.6 + i * 6.6;
      final color = up ? _mint : _coral;
      p
        ..line(corners([x, low, x, high], close: false), color, 1.2)
        ..lay(box(x - 2.1, top, x + 2.1, foot, .7), color);
    }
  });
}

/// Economics: a stall on a market.
void paintStall(SubjectPaper p) {
  p
    ..wall(table: 47)
    ..foot(31, 53, 50, 5)
    ..lay(box(10, 20, 12.6, 53), _linen)
    ..lay(box(47.4, 20, 50, 53), _linen)
    ..shade(box(12.6, 22, 47.4, 36), box(12.6, 22, 47.4, 36), .16);
  // What is for sale, behind the counter.
  for (final (x, y, color) in const [
    (18.0, 32.6, _coral),
    (23.4, 32.6, _coral),
    (20.7, 28.4, _coral),
    (31.6, 33.0, _gold),
    (36.2, 33.0, _gold),
    (40.8, 33.0, _gold),
    (33.9, 29.2, _gold),
    (38.5, 29.2, _gold),
    (36.2, 25.4, _gold),
  ]) {
    p
      ..dot(x, y, 2.9, color)
      ..dot(x - .9, y - 1, .8, _cream);
  }
  p
    ..cut(box(7, 35, 53, 53, 1.2), _cream)
    ..lay(box(7, 35, 53, 38.4, 1), _linen)
    ..line(corners([18.5, 38.4, 18.5, 53], close: false), _linen, 1)
    ..line(corners([30, 38.4, 30, 53], close: false), _linen, 1)
    ..line(corners([41.5, 38.4, 41.5, 53], close: false), _linen, 1);
  // The awning, cut in tongues.
  const wide = 50 / 6;
  final cloth = Path(), stripes = Path();
  for (var i = 0; i < 6; i++) {
    final l = 5 + i * wide;
    final top = 11 + i * 38 / 6;
    final tongue = Path()
      ..moveTo(top, 7)
      ..lineTo(top + 38 / 6, 7)
      ..lineTo(l + wide, 18)
      ..arcToPoint(
        Offset(l, 18),
        radius: const Radius.elliptical(wide / 2, 4.4),
      )
      ..close();
    (i.isEven ? stripes : cloth).addPath(tongue, Offset.zero);
  }
  p
    ..cut(Path.from(stripes)..addPath(cloth, Offset.zero), _cream)
    ..lay(stripes, _coral);
}

/// Law: a pair of scales, level.
void paintScales(SubjectPaper p) {
  p
    ..wall(table: 45)
    ..foot(31, 52.6, 30, 4)
    ..cut(corners([28.4, 14, 31.6, 14, 32.4, 48, 27.6, 48]), _cream, lift: .8)
    ..cut(box(18, 48.6, 42, 52.6, 1.6), _cream, lift: .8)
    ..lay(corners([25, 45.6, 35, 45.6, 38, 48.6, 22, 48.6]), _linen);
  for (final x in const [12.6, 47.4]) {
    p.line(
      corners([x - 8, 33.6, x, 14.6, x + 8, 33.6], close: false),
      _cream,
      1.1,
    );
    final pan = Path()
      ..moveTo(x - 9.4, 33)
      ..lineTo(x + 9.4, 33)
      ..quadraticBezierTo(x + 7.6, 40.4, x, 40.4)
      ..quadraticBezierTo(x - 7.6, 40.4, x - 9.4, 33)
      ..close();
    p
      ..cut(pan, _gold, lift: .8)
      ..shade(pan, box(x + 3, 30, x + 10, 42), .12);
  }
  p
    ..strip(
      Path()
        ..moveTo(11.6, 14)
        ..quadraticBezierTo(21, 16.4, 30, 11.4)
        ..quadraticBezierTo(39, 16.4, 48.4, 14),
      _cream,
      2.7,
      lift: .8,
    )
    ..cut(oval(30, 10.6, 4), _gold, lift: .6)
    ..dot(12.6, 14.4, 1.7, _gold)
    ..dot(47.4, 14.4, 1.7, _gold);
}

/// Law: thick books on top of each other, with a mark where it matters.
void paintLawBooks(SubjectPaper p) {
  p
    ..wall(table: 43)
    ..foot(31, 52.4, 52, 5);
  // Two spines, and between them a book that shows its pages.
  void spine(double l, double t, double r, double b, Color color, Color band) {
    final back = box(l, t, r, b, 2.6);
    p
      ..cut(back, color, lift: .8)
      ..lay(box(l + 5, t, l + 7.4, b), band)
      ..lay(box(r - 7.4, t, r - 5, b), band)
      ..lay(box(l + 14, t + 3.4, r - 14, b - 3.4, .8), band)
      ..shade(back, box(l, b - 2.6, r, b), .12);
  }

  spine(6, 40, 53, 52.4, _navy, _gold);
  final pages = box(12, 29.4, 52, 38.6);
  p
    ..cut(box(10, 27.6, 54, 40, 1.6), _coral, lift: .8)
    ..lay(pages, _cream)
    ..shade(pages, box(12, 29.4, 52, 31), .14);
  for (final y in const [33.4, 36.0]) {
    p.line(corners([14, y, 50, y], close: false), _linen, .9);
  }
  spine(7.6, 16.4, 48, 27.6, _gold, _navy);
  p.cut(corners([40, 30, 44, 30, 44, 45, 42, 42.6, 40, 45]), _sky, lift: .5);
}

/// Law: an agreement with its seal, and the pen that signs it.
void paintContract(SubjectPaper p) {
  p.wall();
  p.turned(27, 30, -5, () {
    p.cut(box(-18, -24, 18, 24, 1.4), _cream, lift: 1.2);
    for (final (y, long) in const [
      (-17.0, 16.0),
      (-11.0, 26.0),
      (-5.6, 26.0),
      (-.2, 22.0),
    ]) {
      p.line(
        corners([-13, y, -13 + long, y], close: false),
        y == -17 ? _navy : const Color(0xFF8E9AA8),
        y == -17 ? 2.6 : 1.7,
      );
    }
    p
      ..cut(
        corners([-10.6, 13, -7.4, 13, -6, 23.4, -8.6, 21, -11, 23]),
        _amber,
        lift: .4,
      )
      ..cut(
        corners([-6, 13, -2.6, 13, 1, 22, -2.4, 21, -4, 23.6]),
        _amber,
        lift: .4,
      )
      ..cut(oval(-6.6, 11, 6.2), _coral, lift: .7)
      ..lay(oval(-6.6, 11, 3.8), const Color(0xFFCC5F43));
    // A name nobody can read.
    p.line(
      Path()
        ..moveTo(4, 14)
        ..cubicTo(6, 9, 8, 9, 7.4, 13)
        ..cubicTo(8, 15, 10, 9, 11.6, 13)
        ..quadraticBezierTo(12.6, 14.4, 14, 13),
      _navy,
      1.4,
    );
  });
  p.turned(43.2, 41.4, -52, () {
    p
      ..cut(box(5, -2.7, 24, 2.7, 1.4), _navy, lift: 1)
      ..lay(box(8, -2.7, 9.8, 2.7), _gold)
      ..cut(
        Path()
          ..moveTo(5, -2.3)
          ..lineTo(5, 2.3)
          ..quadraticBezierTo(0, 2, -3.4, 0)
          ..quadraticBezierTo(0, -2, 5, -2.3)
          ..close(),
        _gold,
        lift: .6,
      )
      ..line(corners([-3, 0, 2, 0], close: false), _navy, .7);
  });
}

/// Management: a bag for papers.
void paintBag(SubjectPaper p) {
  p
    ..wall(table: 43)
    ..foot(31, 52.6, 52, 5)
    ..strip(
      Path()
        ..moveTo(21.4, 20)
        ..lineTo(21.4, 13)
        ..quadraticBezierTo(21.4, 9.6, 24.8, 9.6)
        ..lineTo(35.2, 9.6)
        ..quadraticBezierTo(38.6, 9.6, 38.6, 13)
        ..lineTo(38.6, 20),
      _cream,
      3,
      lift: .7,
    );
  final bag = box(6, 18, 54, 52.4, 4.4);
  final flap = Path()
    ..moveTo(6, 22.4)
    ..quadraticBezierTo(6, 18, 10.4, 18)
    ..lineTo(49.6, 18)
    ..quadraticBezierTo(54, 18, 54, 22.4)
    ..lineTo(54, 33)
    ..quadraticBezierTo(42, 37, 30, 37)
    ..quadraticBezierTo(18, 37, 6, 33)
    ..close();
  p
    ..cut(bag, _gold)
    ..shade(bag, box(6, 46, 54, 53), .10)
    ..canvas.save()
    ..canvas.clipPath(bag);
  p
    ..cut(flap, const Color(0xFFFFCF73), lift: .9)
    ..canvas.restore();
  for (final x in const [15.0, 40.0]) {
    p
      ..lay(box(x, 18, x + 5, 38.6, .8), _navy)
      ..cut(box(x - .9, 36, x + 5.9, 41.6, 1), _cream, lift: .4)
      ..lay(box(x + 1.4, 37.8, x + 3.6, 39.8, .4), _navy);
  }
}

/// Management: a plan on a wall, one note for each thing to do.
void paintNotes(SubjectPaper p) {
  p.wall();
  p
    ..cut(box(4, 7, 56, 53, 2), _cream, lift: 1.2)
    ..line(corners([21.4, 11, 21.4, 49], close: false), _linen, 1.4)
    ..line(corners([38.6, 11, 38.6, 49], close: false), _linen, 1.4);
  for (final (x, y, turn, color) in const [
    (12.7, 17.4, -3.0, _gold),
    (12.7, 30.4, 2.0, _coral),
    (12.7, 43.4, -2.0, _sky),
    (30.0, 17.4, 2.0, _mint),
    (30.0, 30.4, -2.0, _gold),
    (47.3, 17.4, -2.0, _sky),
  ]) {
    p.turned(x, y, turn, () {
      p
        ..cut(box(-5.6, -5.4, 5.6, 5.4, .4), color, lift: .5)
        ..line(corners([-3, -1.4, 3, -1.4], close: false), _navy, 1)
        ..line(corners([-3, 1.6, 1, 1.6], close: false), _navy, 1);
    });
  }
  // One is on its way to where the finished ones hang.
  p.turned(46, 35, 13, () {
    p
      ..cut(box(-5.6, -5.4, 5.6, 5.4, .4), _coral, lift: 1.3)
      ..line(corners([-3, -1.4, 3, -1.4], close: false), _navy, 1)
      ..line(corners([-3, 1.6, 1, 1.6], close: false), _navy, 1);
  });
}
