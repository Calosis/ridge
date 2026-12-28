import 'package:material_ui/material_ui.dart';

import 'icon_paper.dart';

// What one uses, and what stands for help, time, money and sport.

const _cream = IconPaper.cream, _linen = IconPaper.linen;
const _straw = IconPaper.straw, _navy = IconPaper.navy;
const _gold = IconPaper.gold, _coral = IconPaper.coral;
const _leaf = IconPaper.leaf;

void paintBell(IconPaper p, {bool ringing = false}) {
  if (ringing) {
    p
      ..line(bow(30, 25, 24, 158, 44), p.stand, 4)
      ..line(bow(30, 25, 24, -22, 44), p.stand, 4);
  }
  p.turned(30, 30, ringing ? 10 : -6, () {
    final bell = Path()
      ..moveTo(-19, 14)
      ..quadraticBezierTo(-12.6, 8, -12.6, -4)
      ..cubicTo(-12.6, -23, 12.6, -23, 12.6, -4)
      ..quadraticBezierTo(12.6, 8, 19, 14)
      ..close();
    p
      ..cut(oval(0, 18.6, 6), _gold)
      ..cut(oval(0, -19.4, 4), p.main)
      ..cut(bell, p.main)
      ..shade(bell, without(bell, oval(-7, 0, 15, 26)))
      ..cut(box(-21, 11.6, 21, 17.4, 2.9), _cream, lift: .5);
  });
}

void _dial(IconPaper p, double x, double y, double r, {bool ring = true}) {
  if (ring) p.ball(x, y, r + 5.4, p.main);
  ring ? p.lay(oval(x, y, r), _cream) : p.cut(oval(x, y, r), _cream);
  for (var i = 0; i < 4; i++) {
    p.turned(
      x,
      y,
      i * 90,
      () => p.line(way([0, 3.6 - r, 0, 5 - r]), p.ink, 2.8),
    );
  }
}

void paintClock(IconPaper p) {
  _dial(p, 30, 30, 17.6);
  p
    ..line(way([30, 30, 30, 19.6]), _navy, 4)
    ..line(way([30, 30, 38, 35]), _navy, 4);
}

/// What was before.
void paintClockBack(IconPaper p) {
  _dial(p, 31, 31, 15, ring: false);
  p
    ..line(way([31, 31, 31, 22]), _navy, 3.8)
    ..line(way([31, 31, 38, 35]), _navy, 3.8)
    ..strip(bow(31, 31, 21, -145, 285), p.main, 5, lift: .6)
    ..cut(corners([8, 10.6, 24, 15.4, 11.6, 27]), p.main, lift: .6);
}

void paintTimer(IconPaper p) {
  p
    ..cut(box(25.4, 4, 34.6, 14, 2), p.stand)
    ..turned(47, 15, 45, () => p.cut(box(-3, -4, 3, 5, 1.6), p.stand))
    ..ball(30, 33, 21, p.main)
    ..lay(oval(30, 33, 15.4), _cream)
    ..lay(
      Path()
        ..moveTo(30, 33)
        ..lineTo(30, 21.4)
        ..arcToPoint(
          const Offset(40, 38.8),
          radius: const Radius.circular(11.6),
        )
        ..close(),
      _gold,
    )
    ..line(way([30, 33, 30, 22]), _navy, 3.6);
}

void paintHourglass(IconPaper p) {
  final glass = Path()
    ..moveTo(17.6, 11)
    ..lineTo(42.4, 11)
    ..cubicTo(42.4, 24, 33, 25, 33, 30)
    ..cubicTo(33, 35, 42.4, 36, 42.4, 49)
    ..lineTo(17.6, 49)
    ..cubicTo(17.6, 36, 27, 35, 27, 30)
    ..cubicTo(27, 25, 17.6, 24, 17.6, 11)
    ..close();
  p
    ..cut(glass, _cream)
    ..lay(both(glass, box(0, 19, 60, 29.4)), _gold)
    ..lay(both(glass, oval(30, 50, 12, 10)), _gold)
    ..line(way([30, 28, 30, 42]), _gold, 2)
    ..cut(box(12, 6, 48, 13, 3), p.main)
    ..cut(box(12, 47, 48, 54, 3), p.main);
}

void paintMagnifier(IconPaper p) => p
  ..turned(41, 41, -45, () => p.cut(box(-4.4, -3, 4.4, 17, 4), _gold))
  ..strip(oval(25, 25, 15), p.main, 6.4)
  ..lay(oval(25, 25, 12), const Color(0xFFDDEDF0))
  ..line(bow(25, 25, 7.6, 175, 85), Colors.white, 3.2);

void paintLock(IconPaper p) {
  final body = box(11, 25, 49, 53, 6);
  p
    ..strip(
      Path()
        ..moveTo(20, 28)
        ..lineTo(20, 18)
        ..arcToPoint(const Offset(40, 18), radius: const Radius.circular(10))
        ..lineTo(40, 28),
      p.stand,
      6.4,
      lift: .7,
    )
    ..cut(body, p.main)
    ..rightSide(body, 40, .1)
    ..lay(oval(30, 36.4, 4.6), p.onMain)
    ..line(way([30, 38, 30, 44.4]), p.onMain, 4);
}

void paintKey(IconPaper p) => p
  ..strip(way([26, 26, 49, 49]), _gold, 6, lift: .7)
  ..strip(way([40, 40, 46, 34]), _gold, 5.4, lift: .7)
  ..strip(way([47.4, 47.4, 52.6, 42.2]), _gold, 5.4, lift: .7)
  ..strip(oval(20, 20, 9.4), p.main, 7.4);

void paintPassword(IconPaper p) {
  p.cut(box(5, 18, 55, 43, 6), _cream);
  for (var i = 0; i < 3; i++) {
    p.dot(14.8 + i * 11, 30.5, 4.4, p.ink);
  }
  p.line(way([46, 24.6, 46, 36.4]), _coral, 3.4);
}

void paintPhone(IconPaper p) {
  p
    ..line(bow(35, 25, 9, -86, 82), _gold, 4)
    ..line(bow(35, 25, 17.6, -84, 78), _gold, 4)
    ..turned(28.4, 31.6, -135, () {
      final bridge = Path()
        ..moveTo(-24, 6)
        ..cubicTo(-24, -15, 24, -15, 24, 6)
        ..lineTo(10, 6)
        ..cubicTo(9, -1, -9, -1, -10, 6)
        ..close();
      final ends = joined(box(-25, 1, -9, 13, 4), box(9, 1, 25, 13, 4));
      p.cut(joined(bridge, ends), p.main);
    });
}

void paintMobile(IconPaper p) => p.turned(30, 30, 5, () {
  p
    ..cut(box(-14.6, -25, 14.6, 25, 5), _navy)
    ..lay(box(-11.4, -20.6, 11.4, 20.6, 2), _cream)
    ..lay(box(-11.4, -20.6, 11.4, -8.6, 2), p.ink)
    ..words(-6.6, -14.6, const [8], color: _cream)
    ..words(-6.4, -1.6, const [13, 9], gap: 6.6)
    ..lay(box(-7.6, 9.6, 7.6, 15.6, 3), p.ink);
});

void paintScreen(IconPaper p) => p
  ..lay(corners([25, 40, 35, 40, 36.6, 50, 23.4, 50]), _straw)
  ..cut(box(17, 48.6, 43, 53, 2), p.stand)
  ..cut(box(5, 8, 55, 43, 4), _cream)
  ..lay(box(8.6, 11.6, 51.4, 39.4, 1.8), p.ink)
  ..cut(box(14, 16.4, 34, 33.6, 1.8), _cream, lift: .5)
  ..words(18.6, 22, const [11, 7], gap: 6)
  ..words(39.4, 19, const [7, 7, 5], gap: 6.6, color: _cream);

void paintComputer(IconPaper p) => p
  ..cut(box(38, 10, 55, 52, 3), p.main)
  ..rightSide(box(38, 10, 55, 52, 3), 50, .1)
  ..words(43, 17.4, const [7, 7], gap: 6, color: p.onMain, wide: 2.8)
  ..dot(46.5, 43, 2.8, p.onMain)
  ..lay(corners([17, 40, 24, 40, 25, 49, 16, 49]), _straw)
  ..cut(box(10, 48, 31, 52, 1.8), p.stand)
  ..cut(box(4, 14, 37, 42, 3.4), _cream)
  ..lay(box(7.2, 17.2, 33.8, 38.8, 1.6), p.ink)
  ..words(12, 23.6, const [11, 16, 8], gap: 5, color: _cream, wide: 2.6);

void paintPrinter(IconPaper p) {
  final body = box(6, 21, 54, 43, 5);
  p
    ..cut(box(16, 7, 44, 26, 2), _linen)
    ..cut(body, p.main)
    ..lowerSide(body, 34, .1)
    ..dot(46.4, 27.6, 2.4, p.onMain)
    ..lay(box(12, 33, 48, 37.4, 2), p.deep)
    ..cut(box(16, 35, 44, 54, 1.6), _cream, lift: .6)
    ..words(21.4, 41.4, const [17, 11], gap: 6);
}

void paintWifi(IconPaper p) {
  for (final radius in const [33.0, 22.4]) {
    p.strip(bow(30, 47, radius, -132, 84), p.main, 6.8, lift: .7);
  }
  p
    ..strip(bow(30, 47, 11.8, -132, 84), p.stand, 6.8, lift: .7)
    ..ball(30, 47, 4.8, _gold, lift: .7);
}

void paintRadio(IconPaper p) {
  final body = box(6, 19, 54, 51, 6);
  p
    ..line(way([38, 20, 50, 6]), p.stand, 3.4)
    ..dot(50, 6, 2.8, p.stand)
    ..cut(body, p.main)
    ..lowerSide(body, 45, .1)
    ..lay(oval(20.6, 35, 10.4), _cream)
    ..line(oval(20.6, 35, 5.4), p.rule, 2.6)
    ..dot(20.6, 35, 2.2, p.ink)
    ..lay(box(36, 25, 49, 32, 1.8), _cream)
    ..line(way([44.4, 26, 44.4, 31]), _coral, 2.4)
    ..dot(38.8, 41.6, 3, p.onMain)
    ..dot(47, 41.6, 3, p.onMain);
}

void paintCamera(IconPaper p) {
  final body = box(5, 15, 40, 46, 6);
  p
    ..cut(
      Path()
        ..moveTo(38, 28)
        ..lineTo(51.6, 19)
        ..quadraticBezierTo(55, 17.4, 55, 21)
        ..lineTo(55, 40)
        ..quadraticBezierTo(55, 43.6, 51.6, 42)
        ..lineTo(38, 33)
        ..close(),
      _cream,
    )
    ..cut(body, p.main)
    ..lowerSide(body, 38, .1)
    ..lay(corners([18, 23.4, 30, 30.5, 18, 37.6]), p.onMain)
    ..dot(11, 21, 2, _coral);
}

/// A wallet that has something in it.
void paintWallet(IconPaper p) {
  final body = box(6, 18, 52, 51, 6);
  p
    ..turned(27, 20, -7, () {
      p
        ..cut(box(-17, -11, 17, 12, 2), _cream)
        ..words(-11, -5, const [14]);
    })
    ..cut(body, p.main)
    ..shade(body, box(6, 18, 52, 23.6), .14)
    ..cut(box(36, 28.6, 55, 41.4, 5), p.deep, lift: .6)
    ..dot(43.4, 35, 3, _gold);
}

void paintBankCard(IconPaper p) => p.turned(30, 30, -9, () {
  final card = box(-24, -16, 24, 16, 4.6);
  p
    ..cut(card, p.main)
    ..lay(box(-24, -10, 24, -3.4), p.deep)
    ..lay(box(-18, 2, -8, 9.4, 1.8), _gold)
    ..words(3, 9, const [14], color: p.onMain, wide: 3.2);
});

/// An open hand that holds something out.
void _hand(IconPaper p) {
  final hand = Path()
    ..moveTo(13, 38)
    ..cubicTo(19, 34, 25, 36.4, 29, 40)
    ..lineTo(37, 40)
    ..cubicTo(41.6, 40.4, 41, 46, 37, 46)
    ..lineTo(48, 40.4)
    ..cubicTo(53, 38.6, 55.4, 42.6, 51.6, 45.4)
    ..cubicTo(46, 50, 41, 53, 34, 53)
    ..lineTo(13, 53)
    ..close();
  p
    ..cut(hand, IconPaper.skins[1])
    ..line(way([28, 46.4, 37, 46.4]), const Color(0xFF9A6242), 2)
    ..cut(box(5, 34.6, 15, 55, 2.4), p.main, lift: .6);
}

void paintCoins(IconPaper p) {
  _hand(p);
  for (final (x, y, r) in const [(25.0, 21.0, 10.4), (42.0, 28.0, 8.0)]) {
    p
      ..ball(x, y, r, _gold)
      ..line(oval(x, y, r * .56), IconPaper.amber, 2);
  }
}

void paintCare(IconPaper p) {
  _hand(p);
  final whole = heart(33, 21, 14);
  p
    ..cut(whole, _coral)
    ..shade(whole, without(whole, oval(28, 16, 15, 17)));
}

void paintWave(IconPaper p) {
  p.turned(29, 32, -12, () {
    final skin = IconPaper.skins[2];
    final hand =
        [
          for (final (x, top, turn) in const [
            (-8.4, -17.0, -9.0),
            (-2.8, -21.0, -3.0),
            (2.9, -20.4, 3.0),
            (8.4, -15.6, 9.0),
          ])
            (Matrix4.rotationZ(turn * .01745)..setTranslationRaw(x, 0, 0), top),
        ].fold(box(-11, -4, 11, 15, 7), (path, finger) {
          final (at, top) = finger;
          return joined(
            path,
            box(-2.7, top, 2.7, 6, 2.7).transform(at.storage),
          );
        });
    final thumb = box(-2.9, -13, 2.9, 5, 2.9).transform(
      (Matrix4.rotationZ(.86)..setTranslationRaw(13, 4.6, 0)).storage,
    );
    p
      ..cut(joined(hand, thumb), skin)
      ..cut(box(-9.6, 13, 9.6, 23, 2.6), p.main, lift: .5);
  });
}

void paintBriefcase(IconPaper p) {
  final body = box(5, 17, 55, 50, 5);
  p
    ..strip(
      Path()
        ..moveTo(21, 20)
        ..lineTo(21, 13)
        ..quadraticBezierTo(21, 9.6, 24.4, 9.6)
        ..lineTo(35.6, 9.6)
        ..quadraticBezierTo(39, 9.6, 39, 13)
        ..lineTo(39, 20),
      p.stand,
      4.6,
      lift: .6,
    )
    ..cut(body, p.main)
    ..lowerSide(body, 33, .16)
    ..lay(box(25.4, 29, 34.6, 38, 1.8), _gold);
}

void paintWrench(IconPaper p) => p.turned(28, 32, 45, () {
  final head = without(oval(0, -16, 11.4), box(-4, -30, 4, -14.6, 1.6));
  final whole = joined(head, box(-4.6, -8, 4.6, 24, 4.6));
  p
    ..cut(whole, p.main)
    ..rightSide(whole, 1.4, .1)
    ..dot(0, 18.6, 2, p.tile);
});

void paintPalette(IconPaper p) {
  final wood = without(
    Path()
      ..moveTo(30, 8)
      ..cubicTo(46, 8, 55, 18, 54.6, 29)
      ..cubicTo(54, 39, 43, 33.6, 40.4, 39)
      ..cubicTo(38, 44, 43, 52, 31, 52)
      ..cubicTo(15, 52, 5.6, 42, 5.6, 30)
      ..cubicTo(5.6, 17, 16, 8, 30, 8)
      ..close(),
    oval(31.6, 43.6, 3.4),
  );
  p
    ..cut(wood, _cream)
    ..dot(16, 30, 4.6, p.ink)
    ..dot(21.6, 19, 4.6, _coral)
    ..dot(34.4, 16.6, 4.6, _gold)
    ..dot(45, 24, 4.6, _leaf);
}

void paintPushPin(IconPaper p) => p.turned(30, 29, 35, () {
  final neck = corners([-6, -15, 6, -15, 8.6, 1, -8.6, 1]);
  p
    ..cut(corners([-1.9, 4, 1.9, 4, 0, 25]), p.stand, lift: .6)
    ..cut(neck, p.main)
    ..rightSide(neck, 1.4, .18)
    ..cut(box(-13, -.6, 13, 5.6, 3), p.main, lift: .6)
    ..cut(box(-10, -21, 10, -13.8, 3), p.main, lift: .6);
});

/// A coffee to go, for a short break.
void paintCoffee(IconPaper p) {
  final cup = corners([15.6, 21, 44.4, 21, 40.6, 53, 19.4, 53]);
  p
    ..cut(cup, _cream)
    ..rightSide(cup, 34, .1)
    ..lay(both(cup, box(0, 29, 60, 43)), p.main)
    ..shade(both(cup, box(34, 29, 60, 43)), box(34, 0, 60, 60), .12)
    ..lay(heart(30, 36.4, 4), p.onMain)
    ..cut(box(17.4, 9.6, 42.6, 17, 3), p.deep, lift: .5)
    ..cut(box(13, 14.6, 47, 22, 3), p.deep, lift: .6);
}

/// A sandwich in its paper and an apple, for the break at midday.
void paintLunch(IconPaper p) {
  final bread = corners([6, 45, 30, 14, 54, 45]);
  final paper = corners([6, 45, 54, 45, 48.6, 53, 11.4, 53]);
  p
    ..cut(bread, _gold)
    ..lay(corners([11.4, 41.6, 30, 17.6, 48.6, 41.6]), _cream)
    ..strip(way([12, 40.4, 48, 40.4]), IconPaper.leaf, 4.4, lift: .3)
    ..line(way([14, 36, 46, 36]), _coral, 3.6)
    ..cut(paper, p.main, lift: .6)
    ..rightSide(paper, 34, .12);
}

/// A bench under a pine, for a break that is long enough to sit outside.
void paintShade(IconPaper p) {
  final crown = joined(
    joined(oval(17, 20, 11, 7), oval(29, 14.6, 13, 8.4)),
    oval(42, 19.4, 12, 7.4),
  );
  p
    ..lay(box(4, 50.6, 56, 54.6, 2), p.dim)
    ..strip(
      Path()
        ..moveTo(23, 51)
        ..quadraticBezierTo(26, 38, 27.6, 22)
        ..moveTo(26.6, 32)
        ..lineTo(37, 22),
      p.stand,
      3.4,
      lift: .5,
    )
    ..cut(crown, IconPaper.leaf)
    ..lowerSide(crown, 21, .14)
    ..cut(box(34, 37.6, 54, 41.2, 1.4), _gold, lift: .5)
    ..cut(box(33, 43.6, 55, 47, 1.4), _gold, lift: .5)
    ..line(way([37, 46, 37, 51.6]), p.stand, 2.4)
    ..line(way([51, 46, 51, 51.6]), p.stand, 2.4);
}

void paintBasket(IconPaper p) {
  final basket = corners([8, 29, 52, 29, 46, 52, 14, 52]);
  p
    ..strip(bow(30, 30, 19, 180, 180), p.stand, 4.4, lift: .6)
    ..turned(39, 22, 24, () => p.cut(box(-4.4, -13, 4.4, 14, 4.4), _gold))
    ..ball(22, 24, 7.4, _coral)
    ..cut(basket, p.main)
    ..words(16.6, 37, const [26.8], color: p.onMain)
    ..words(18.6, 44.4, const [22.8], color: p.onMain)
    ..cut(box(5.4, 26.6, 54.6, 32, 2.6), p.main, lift: .5);
}

void paintLifebuoy(IconPaper p) {
  p.strip(oval(30, 30, 16.4), _cream, 13);
  for (var i = 0; i < 4; i++) {
    p.canvas.drawArc(
      const Rect.fromLTRB(13.6, 13.6, 46.4, 46.4),
      (-68.0 + i * 90) * .01745,
      46 * .01745,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..color = p.main,
    );
  }
  final ring = without(oval(30, 30, 22.9), oval(30, 30, 9.9));
  p.shade(ring, without(ring, oval(26, 25.4, 23)), .12);
}

void paintBall(IconPaper p) {
  final whole = oval(30, 30, 22.6);
  p
    ..cut(whole, _cream)
    ..canvas.save()
    ..canvas.clipPath(whole);
  for (var i = 0; i < 5; i++) {
    p.turned(30, 30, i * 72, () {
      p
        ..line(way([0, -7, 0, -17]), p.stand, 2.6)
        ..line(way([0, -17, 11, -21]), p.stand, 2.6)
        ..line(way([0, -17, -11, -21]), p.stand, 2.6)
        ..lay(star(0, -23.6, 8.4, .81), p.ink);
    });
  }
  p
    ..lay(star(30, 30, 9.4, .81), p.ink)
    ..canvas.restore()
    ..shade(whole, without(whole, oval(25.6, 24.6, 22.6)), .1);
}

void paintBarbell(IconPaper p) => p.turned(30, 30, -24, () {
  p.cut(box(-27, -2.6, 27, 2.6, 2.6), p.stand);
  for (final side in const [-1.0, 1.0]) {
    final inner = box(side * 15 - 4, -17, side * 15 + 4, 17, 3);
    p
      ..cut(box(side * 22.4 - 3.4, -11, side * 22.4 + 3.4, 11, 2.8), _cream)
      ..cut(inner, p.main)
      ..rightSide(inner, side * 15 + 1);
  }
});

void paintCap(IconPaper p) {
  final board = corners([3.6, 23, 30, 11, 56.4, 23, 30, 35]);
  final head = Path()
    ..moveTo(15, 26)
    ..lineTo(45, 26)
    ..lineTo(45, 41)
    ..quadraticBezierTo(30, 52, 15, 41)
    ..close();
  p
    ..cut(head, p.dim)
    ..cut(board, p.main)
    ..shade(board, corners([30, 11, 56.4, 23, 30, 35]), .1)
    ..line(way([30, 23, 50.6, 27, 50.6, 42]), _gold, 3)
    ..cut(corners([48, 40, 53.2, 40, 55, 49, 46.2, 49]), _gold, lift: .4);
}

void paintShield(IconPaper p) {
  final shield = Path()
    ..moveTo(30, 6)
    ..cubicTo(37, 11, 44, 13, 51, 13)
    ..cubicTo(52, 34, 45, 47, 30, 54)
    ..cubicTo(15, 47, 8, 34, 9, 13)
    ..cubicTo(16, 13, 23, 11, 30, 6)
    ..close();
  p
    ..cut(shield, p.main)
    ..rightSide(shield, 30, .12)
    ..tick(30, 29.4, 9.4, p.onMain, 5.6);
}

void paintHeartbeat(IconPaper p) {
  final whole = heart(30, 31, 24);
  p
    ..cut(whole, p.main)
    ..shade(whole, without(whole, oval(23, 22, 25, 29)), .12)
    ..line(
      way([10, 29, 20.6, 29, 25, 20, 32, 38.6, 36.4, 29, 50, 29]),
      p.onMain,
      4,
    );
}

void paintStethoscope(IconPaper p) => p
  ..strip(
    Path()
      ..moveTo(12, 9)
      ..lineTo(12, 20)
      ..arcToPoint(
        const Offset(34, 20),
        radius: const Radius.circular(11),
        clockwise: false,
      )
      ..lineTo(34, 9),
    p.stand,
    4.6,
    lift: .6,
  )
  ..strip(
    Path()
      ..moveTo(23, 31)
      ..lineTo(23, 41)
      ..cubicTo(23, 55, 46, 55, 46, 38),
    p.stand,
    4.6,
    lift: .6,
  )
  ..ball(46, 30, 9, p.main)
  ..lay(oval(46, 30, 4.4), _cream)
  ..line(way([12, 9, 15.6, 9]), _coral, 5)
  ..line(way([34, 9, 30.4, 9]), _coral, 5);

void paintSeal(IconPaper p) => p
  ..cut(star(30, 30, 24.6, .87, 12), p.main)
  ..lay(oval(30, 30, 16), _cream)
  ..tick(30, 30.4, 8.4, p.ink, 5.4);

void _disc(IconPaper p) => p.ball(30, 30, 23, p.main);

void paintDone(IconPaper p) {
  _disc(p);
  p.tick(30, 30.6, 11, p.onMain, 6.2);
}

void paintInfo(IconPaper p) {
  _disc(p);
  p
    ..dot(30, 19.4, 3.7, p.onMain)
    ..line(way([30, 29.4, 30, 42]), p.onMain, 6.4);
}

void paintQuestion(IconPaper p) {
  _disc(p);
  p
    ..line(
      Path()
        ..moveTo(22.4, 24)
        ..cubicTo(22.4, 13.6, 37.6, 13.6, 37.6, 24)
        ..cubicTo(37.6, 29.6, 30, 29.6, 30, 35),
      p.onMain,
      5.6,
    )
    ..dot(30, 43.6, 3.5, p.onMain);
}

void paintMinus(IconPaper p) {
  _disc(p);
  p.line(way([19.6, 30, 40.4, 30]), p.onMain, 6.4);
}

void paintPlay(IconPaper p) {
  _disc(p);
  p
    ..lay(corners([24, 19, 42, 30, 24, 41]), p.onMain)
    ..line(corners([24, 19, 42, 30, 24, 41]), p.onMain, 3);
}

void paintProhibited(IconPaper p) => p
  ..ball(30, 30, 23, _cream)
  ..line(way([17, 17, 43, 43]), p.ink, 6.6)
  ..line(oval(30, 30, 19.6), p.ink, 6.8);

void paintConfetti(IconPaper p) {
  p.turned(22, 38, 42, () {
    final cone = corners([-11, -12, 11, -12, 0, 20]);
    p
      ..cut(cone, p.main)
      ..lay(both(cone, corners([-14, -3, 14, -9, 14, -3, -14, 3])), _cream)
      ..lay(both(cone, corners([-14, 7, 14, 1, 14, 7, -14, 13])), _cream)
      ..lay(oval(0, -12, 11, 4), p.deep);
  });
  for (final (x, y, turn, color) in [
    (20.0, 12.0, 20.0, _coral),
    (47.0, 38.0, -30.0, _coral),
    (43.0, 26.0, 40.0, p.stand),
    (33.0, 17.6, -20.0, _gold),
    (50.0, 14.0, 15.0, _gold),
  ]) {
    p.turned(x, y, turn, () => p.cut(box(-3, -3, 3, 3, 1), color, lift: .4));
  }
  p.line(
    Path()
      ..moveTo(35, 25)
      ..cubicTo(33, 17, 43, 18, 40, 9),
    p.main,
    3.4,
  );
}

void paintMoon(IconPaper p) {
  final moon = without(oval(26, 31, 21), oval(36.4, 23.6, 18));
  p
    ..cut(moon, p.main)
    ..shade(moon, without(moon, oval(23.6, 27, 21)), .12)
    ..cut(star(42.6, 19, 7.4, .42), _gold, lift: .5)
    ..cut(star(47, 38, 5, .42), _gold, lift: .5);
}

/// Not reached.
void paintCloudSlash(IconPaper p) {
  final cloud = joined(
    joined(oval(23, 31, 12), oval(37, 28, 14)),
    box(7, 28, 54, 46, 9),
  );
  p
    ..cut(cloud, _cream)
    ..lowerSide(cloud, 39, .07)
    ..strip(way([12, 9, 48, 53]), p.main, 5.6, lift: .6);
}

void paintShuffle(IconPaper p) => p
  ..strip(
    Path()
      ..moveTo(8, 42)
      ..lineTo(15, 42)
      ..cubicTo(28, 42, 30, 19, 43, 19)
      ..lineTo(51, 19)
      ..moveTo(44.6, 11.6)
      ..lineTo(52, 19)
      ..lineTo(44.6, 26.4),
    p.main,
    6,
    lift: .7,
  )
  ..strip(
    Path()
      ..moveTo(8, 19)
      ..lineTo(15, 19)
      ..cubicTo(28, 19, 30, 42, 43, 42)
      ..lineTo(51, 42)
      ..moveTo(44.6, 34.6)
      ..lineTo(52, 42)
      ..lineTo(44.6, 49.4),
    _cream,
    6,
    lift: .7,
  );

/// Once more.
void paintAgain(IconPaper p) => p
  ..strip(bow(30, 32, 18, -150, 300), p.main, 7)
  ..cut(corners([5, 14, 26, 14.6, 12, 32]), p.main, lift: .7);

void paintScales(IconPaper p) {
  p
    ..cut(box(27.6, 9, 32.4, 51, 2), p.stand)
    ..cut(box(17, 48.6, 43, 53.6, 2.4), p.stand)
    ..strip(way([11, 17, 49, 13]), p.main, 5, lift: .6);
  for (final (x, y) in const [(12.6, 34.0), (47.4, 30.0)]) {
    final pan = Path()
      ..moveTo(x - 9.6, y)
      ..lineTo(x + 9.6, y)
      ..arcToPoint(Offset(x - 9.6, y), radius: const Radius.elliptical(9.6, 8))
      ..close();
    p
      ..line(way([x - 8, y, x, y - 16, x + 8, y]), p.stand, 1.8)
      ..cut(pan, _gold, lift: .6);
  }
  p.dot(30, 13, 4, p.main);
}

/// Everything there is, next to each other.
void paintSquares(IconPaper p) => p
  ..cut(box(8, 8, 28, 28, 4.6), p.main)
  ..cut(box(32, 8, 52, 28, 4.6), _cream)
  ..cut(box(8, 32, 28, 52, 4.6), _cream)
  ..turned(42, 42, 8, () => p.cut(box(-10, -10, 10, 10, 4.6), _gold));

void paintStack(IconPaper p) {
  for (final (y, color) in [(41.0, p.dim), (31.6, _cream), (22.0, p.main)]) {
    p.cut(corners([5, y, 30, y - 13, 55, y, 30, y + 13]), color, lift: .6);
  }
}

void paintBoard(IconPaper p) => p
  ..line(way([18, 44, 13, 54]), p.stand, 4)
  ..line(way([42, 44, 47, 54]), p.stand, 4)
  ..cut(box(5, 8, 55, 45, 3.4), _linen)
  ..lay(box(8.8, 11.8, 51.2, 41.2, 1.6), p.deep)
  ..line(
    Path()
      ..moveTo(15, 34)
      ..quadraticBezierTo(22, 14, 30, 27)
      ..quadraticBezierTo(33, 32, 37, 21),
    _cream,
    3.2,
  )
  ..words(35, 34, const [10], color: _gold)
  ..cut(box(20, 43, 40, 47, 1.6), _cream, lift: .4);

void paintAccess(IconPaper p) => p
  ..strip(bow(27, 39, 12, 14, 196), p.main, 5)
  ..strip(
    way([22, 21, 24, 33.6, 37.6, 33.6, 43, 46.6, 49.4, 44.6]),
    p.stand,
    5.6,
    lift: .6,
  )
  ..line(way([23, 26.4, 34, 26.4]), p.stand, 4.6)
  ..dot(21, 11.6, 5.4, p.stand);

void paintPerson(IconPaper p) {
  final hair = oval(30, 18.6, 11.4, 10.6);
  p
    ..cut(hair, _navy)
    ..person(30, 21, 1.14, IconPaper.skins[2], p.main)
    ..lay(
      both(
        oval(30, 21, 9.1),
        Path()
          ..moveTo(18, 6)
          ..lineTo(42, 6)
          ..lineTo(42, 21)
          ..quadraticBezierTo(33, 20, 27.4, 14.6)
          ..quadraticBezierTo(24, 19, 18, 21)
          ..close(),
      ),
      _navy,
    );
}

/// Polls and shares: bars that lie.
void paintShares(IconPaper p) {
  p.cut(box(6, 8, 54, 52, 5), _cream);
  for (final (i, long) in const [34.0, 22.0, 13.0].indexed) {
    final y = 15.4 + i * 11;
    p
      ..lay(box(13, y, 47, y + 7, 3), p.rule)
      ..lay(box(13, y, 13 + long, y + 7, 3), p.ink);
  }
}

void paintCalculator(IconPaper p) => p.turned(30, 30, -4, () {
  final body = box(-16, -23, 16, 23, 4);
  p
    ..cut(body, p.main)
    ..rightSide(body, 0)
    ..lay(box(-11.4, -18, 11.4, -8.6, 2), _cream)
    ..line(way([2.6, -13.3, 7.4, -13.3]), p.ink, 3);
  for (var i = 0; i < 9; i++) {
    final (x, y) = (-8.2 + i % 3 * 8.2, -2.2 + i ~/ 3 * 8.6);
    p.dot(x, y, 3, i == 8 ? _gold : p.onMain);
  }
});

/// The school bag of "Start of the year", which has it in
/// `lib/features/start/art/start_things.dart`.
void paintBackpack(IconPaper p) {
  final body = Path()
    ..moveTo(13, 52)
    ..cubicTo(9, 36, 9, 10, 30, 10)
    ..cubicTo(51, 10, 51, 36, 47, 52)
    ..close();
  final pocket = box(17.4, 32, 42.6, 48.6, 4);
  p
    ..strip(bow(30, 11, 5.6, 180, 180), p.stand, 3.6, lift: .6)
    ..strip(bow(13.6, 39, 7.4, 100, 160), p.stand, 3.8, lift: .6)
    ..strip(bow(46.4, 39, 7.4, -80, 160), p.stand, 3.8, lift: .6)
    ..cut(body, p.main)
    ..rightSide(body, 36)
    ..line(bow(30, 31, 14.6, 205, 130), p.onMain, 2.4)
    ..cut(pocket, p.dim, lift: .5)
    ..line(way([22, 37.6, 38, 37.6]), _cream, 2.4)
    ..lay(box(32.4, 37.4, 36.4, 44.4, 1.6), _gold);
}
