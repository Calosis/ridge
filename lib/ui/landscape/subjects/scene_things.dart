import 'package:material_ui/material_ui.dart';

import 'scene_paper.dart';

/// Small things that keep the others company. Each stands at 0, 0.

const _cream = SubjectPaper.cream, _linen = SubjectPaper.linen;
const _navy = SubjectPaper.navy, _slate = SubjectPaper.slate;
const _gold = SubjectPaper.gold, _amber = SubjectPaper.amber;
const _coral = SubjectPaper.coral, _sky = SubjectPaper.sky;
const _mint = SubjectPaper.mint, _leaf = SubjectPaper.leaf;

/// A line from point to point: x, y, x, y.
Path way(List<double> at) => corners(at, close: false);

const mug = SceneThing(8, 13, _mug);
const plant = SceneThing(16, 16, _plant);
const deskLamp = SceneThing(20, 12, _deskLamp);
const bookPile = SceneThing(22, 22, _bookPile);
const bookRow = SceneThing(20, 22, _bookRow);
const pencils = SceneThing(8, 8, _pencils);
const cactus = SceneThing(9, 9, _cactus);
const headphones = SceneThing(14, 14, _headphones);
const solderReel = SceneThing(9, 9, _solderReel);
const smallFlask = SceneThing(11, 11, _smallFlask);
const beaker = SceneThing(11, 12, _beaker);
const molecule = SceneThing(20, 20, _molecule);
const lawBooks = SceneThing(24, 24, _lawBooks);
const inkwell = SceneThing(10, 16, _inkwell);
const candleLamp = SceneThing(13, 13, _candleLamp);
const abacus = SceneThing(20, 20, _abacus);
const dice = SceneThing(15, 15, _dice);
const apple = SceneThing(9, 9, _apple);
const smallGlobe = SceneThing(13, 13, _smallGlobe);
const dish = SceneThing(15, 15, _dish);
const seedling = SceneThing(11, 11, _seedling);
const tubeStand = SceneThing(16, 16, _tubeStand);
const fewCoins = SceneThing(14, 14, _fewCoins);
const phone = SceneThing(9, 9, _phone);
const letterTray = SceneThing(18, 18, _letterTray);
const pillBox = SceneThing(12, 12, _pillBox);
const gauze = SceneThing(13, 13, _gauze);
const clock = SceneThing(12, 12, _clock);
const mapRolls = SceneThing(12, 12, _mapRolls);
const compassNeedle = SceneThing(11, 11, _compassNeedle);
const smallHouse = SceneThing(20, 20, _smallHouse);
const helmet = SceneThing(16, 18, _helmet);
const oilCan = SceneThing(12, 16, _oilCan);
const bolts = SceneThing(15, 15, _bolts);
const brushes = SceneThing(9, 9, _brushes);
const paintPots = SceneThing(20, 20, _paintPots);
const metronome = SceneThing(12, 12, _metronome);
const stool = SceneThing(13, 13, _stool);
const clapper = SceneThing(19, 19, _clapper);
const crates = SceneThing(18, 18, _crates);
const bicycle = SceneThing(24, 24, _bicycle);
const flowerPot = SceneThing(12, 12, _flowerPot);
const stonePieces = SceneThing(15, 15, _stonePieces);

void _mug(ScenePaper p) {
  p.foot(2, 0, 18, 3);
  final body = Path()
    ..moveTo(-7, -15)
    ..lineTo(7, -15)
    ..lineTo(6.2, -1.6)
    ..quadraticBezierTo(6, 0, 4.4, 0)
    ..lineTo(-4.4, 0)
    ..quadraticBezierTo(-6, 0, -6.2, -1.6)
    ..close();
  p
    ..line(
      Path()
        ..moveTo(6.6, -12)
        ..cubicTo(13, -13, 13, -3.6, 6.4, -4.6),
      _coral,
      2.2,
    )
    ..cut(body, _coral)
    ..shade(body, box(2.6, -16, 8, 0), .12)
    ..lay(oval(0, -15, 7, 1.7), _cream)
    ..lay(oval(0, -14.8, 5.4, 1), const Color(0xFF6B4636));
}

void _plant(ScenePaper p) {
  p.foot(1, 0, 22, 3.4);
  Path leaf(double long, double wide) => Path()
    ..moveTo(0, 0)
    ..cubicTo(-wide, -long * .35, -wide * .8, -long * .8, 0, -long)
    ..cubicTo(wide * .8, -long * .8, wide, -long * .35, 0, 0);
  for (final (turn, long, color) in const [
    (-58.0, 25.0, _leaf),
    (56.0, 26.0, _leaf),
    (-31.0, 34.0, Color(0xFF5BA777)),
    (30.0, 33.0, Color(0xFF5BA777)),
    (-3.0, 38.0, _mint),
  ]) {
    p.turned(0, -13, turn, () {
      p
        ..lay(leaf(long, 6.4), color)
        ..shade(leaf(long, 6.4), box(0, -40, 9, 0), .1);
    });
  }
  final pot = corners([-9.6, -15, 9.6, -15, 7.4, 0, -7.4, 0]);
  p
    ..cut(pot, _cream)
    ..shade(pot, box(3, -16, 12, 0), .1)
    ..lay(box(-10.6, -17, 10.6, -13.4, 1), _linen);
}

void _deskLamp(ScenePaper p) {
  if (p.dark) {
    paintGlow(p.canvas, const Offset(-12, -14), 44, 28, lampWarm, .55);
  }
  p
    ..foot(1, 0, 22, 3)
    ..line(corners([2, -2, 6, -25, -7, -45], close: false), _navy, 2.4)
    ..dot(6, -25, 2.2, _gold)
    ..cut(box(-8, -3, 11, 0, 1.5), _navy);
  p.turned(-10, -45, 24, () {
    final shade = Path()
      ..moveTo(-11, 7)
      ..quadraticBezierTo(-9.4, -7, 0, -7.6)
      ..quadraticBezierTo(9.4, -7, 11, 7)
      ..close();
    p
      ..cut(shade, _gold)
      ..shade(shade, box(3, -8, 12, 8), .12);
    p.canvas.drawOval(
      const Rect.fromLTRB(-9.6, 5.2, 9.6, 8.8),
      Paint()..color = p.dark ? lampNear : const Color(0xFFFFF3D6),
    );
  });
}

/// A book that lies, with its back to us.
void lyingBook(
  ScenePaper p,
  double l,
  double r,
  double foot,
  double high,
  Color color,
  Color band,
) {
  final back = box(l, foot - high, r, foot, 1.8);
  p
    ..cut(back, color)
    ..lay(box(l + 4, foot - high, l + 6.4, foot), band)
    ..lay(box(r - 6.4, foot - high, r - 4, foot), band)
    ..shade(back, box(l, foot - 2, r, foot), .13);
}

void _bookPile(ScenePaper p) {
  p.foot(2, 0, 46, 4);
  lyingBook(p, -21, 20, 0, 8.4, _navy, _gold);
  lyingBook(p, -17, 21, -8.4, 7, _coral, _cream);
  lyingBook(p, -20, 14, -15.4, 8, _cream, _sky);
  lyingBook(p, -12, 16, -23.4, 6.4, _gold, _navy);
}

void _bookRow(ScenePaper p) {
  p.foot(1, 0, 42, 4);
  var x = -20.0;
  for (final (wide, high, color, band) in const [
    (8.0, 36.0, _cream, _coral),
    (6.4, 30.0, _gold, _navy),
    (9.0, 39.0, _navy, _gold),
    (6.6, 32.0, _coral, _cream),
  ]) {
    final back = box(x, -high, x + wide, 0, .9);
    p
      ..cut(back, color)
      ..lay(box(x, -high + 4, x + wide, -high + 6), band)
      ..lay(box(x, -7, x + wide, -5), band)
      ..shade(back, box(x + wide - 1.8, -40, x + wide, 0), .13);
    x += wide + .4;
  }
  p.turned(12, 0, -13, () {
    final back = box(0, -33, 7.4, 0, .9);
    p
      ..cut(back, _sky)
      ..lay(box(0, -29, 7.4, -27), _cream)
      ..lay(box(0, -7, 7.4, -5), _cream);
  });
}

void _pencils(ScenePaper p) {
  p.foot(1, 0, 18, 3);
  for (final (turn, long, color, tip) in const [
    (-17.0, 33.0, _gold, _navy),
    (-4.0, 37.0, _coral, _navy),
    (9.0, 34.0, _sky, _navy),
    (20.0, 31.0, _cream, _coral),
  ]) {
    p.turned(0, -5, turn, () {
      p
        ..lay(box(-1.6, -long + 4, 1.6, 0), color)
        ..lay(corners([-1.6, -long + 4, 1.6, -long + 4, 0, -long]), _linen)
        ..lay(corners([-.7, -long + 1.8, .7, -long + 1.8, 0, -long]), tip);
    });
  }
  final jar = box(-7, -17, 7, 0, 1.6);
  p
    ..cut(jar, _slate)
    ..shade(jar, box(2.4, -18, 8, 0), .16)
    ..lay(box(-7, -13.4, 7, -11), _gold)
    ..lay(box(-7, -11, 7, -10.2), _amber);
}

void _cactus(ScenePaper p) {
  p.foot(1, 0, 18, 3);
  final body = box(-5, -30, 5, -10, 5);
  p
    ..lay(box(4, -24, 11, -20.4, 1.8), _leaf)
    ..lay(box(7.6, -28.6, 11, -20.4, 1.7), _leaf)
    ..cut(body, const Color(0xFF5BA777))
    ..shade(body, box(1.6, -31, 6, -8), .14);
  for (final (x, y) in const [(-2.4, -25.0), (0.0, -20.0), (-2.4, -15.6)]) {
    p.dot(x, y, .7, _cream);
  }
  final pot = corners([-8, -12.6, 8, -12.6, 6, 0, -6, 0]);
  p
    ..dot(-1, -30.6, 2.4, _coral)
    ..cut(pot, _gold)
    ..shade(pot, box(2.4, -14, 9, 0), .12)
    ..lay(box(-8.8, -13.8, 8.8, -10.8, .8), _amber);
}

void _headphones(ScenePaper p) {
  p.foot(1, 0, 22, 3);
  p
    ..cut(box(-9, -2.6, 9, 0, 1.2), _slate)
    ..lay(box(-1.4, -36, 1.4, -2), _slate)
    ..strip(
      Path()
        ..moveTo(-11, -16)
        ..cubicTo(-14, -42, 14, -42, 11, -16),
      _cream,
      3,
    )
    ..cut(box(-14.6, -22, -7.6, -8, 3), _coral)
    ..cut(box(7.6, -22, 14.6, -8, 3), _coral)
    ..lay(box(-8.6, -20.4, -6.4, -9.6, 1), _navy)
    ..lay(box(6.4, -20.4, 8.6, -9.6, 1), _navy);
}

void _solderReel(ScenePaper p) {
  p
    ..foot(1, 0, 18, 3)
    ..cut(box(-8.6, -18, 8.6, 0, 1.4), _slate)
    ..lay(box(-6.4, -15.6, 6.4, -2.4), const Color(0xFFC3CDD8));
  for (final y in const [-13.2, -10.6, -8.0, -5.4]) {
    p.line(way([-6, y, 6, y - .8]), const Color(0xFF95A3B3), .8);
  }
  p.line(
    Path()
      ..moveTo(6, -4)
      ..cubicTo(15, -6, 10, 2, 18, 0),
    const Color(0xFFC3CDD8),
    1.2,
  );
}

void _smallFlask(ScenePaper p) {
  p.foot(1, 0, 22, 3);
  final body = Path()
    ..moveTo(-3, -30)
    ..lineTo(-3, -20)
    ..arcToPoint(
      const Offset(3, -20),
      radius: const Radius.circular(10.6),
      largeArc: true,
      clockwise: false,
    )
    ..lineTo(3, -30)
    ..close();
  p
    ..area(body, Colors.white.withValues(alpha: p.dark ? .2 : .34))
    ..within(body, () => p.lay(box(-12, -12, 12, 1), _mint))
    ..rule(body, p.own(_cream), 1.4)
    ..lay(box(-4.4, -32, 4.4, -29.4, .8), _cream)
    ..lay(box(-6.4, -2, 6.4, .4, 1), _slate);
}

void _beaker(ScenePaper p) {
  p.foot(1, 0, 22, 3);
  final body = box(-9, -25, 9, 0, 2);
  p
    ..area(body, Colors.white.withValues(alpha: p.dark ? .2 : .34))
    ..within(body, () => p.lay(box(-10, -14, 10, 1), _sky))
    ..rule(body, p.own(_cream), 1.4);
  for (final y in const [-19.0, -14.0, -9.0]) {
    p.line(way([-6, y, -2, y]), _cream, 1);
  }
  // The rod that stirs.
  p.line(way([4, -6, 11, -33]), _cream, 1.4);
}

void _molecule(ScenePaper p) {
  const at = [
    (0.0, -24.0, 6.2, _navy),
    (-13.0, -33.0, 4.6, _cream),
    (13.0, -34.0, 5.4, _coral),
    (-9.0, -9.0, 4.6, _cream),
    (11.0, -10.0, 4.6, _gold),
  ];
  p.foot(1, 0, 34, 4);
  for (final (x, y, _, _) in at.skip(1)) {
    p.line(way([0, -24, x, y]), _linen, 2.4);
  }
  p
    ..line(way([-9, -9, -10, 0]), _linen, 1.6)
    ..line(way([11, -10, 12, 0]), _linen, 1.6);
  for (final (x, y, r, color) in at) {
    p
      ..cut(oval(x, y, r), color)
      ..shade(oval(x, y, r), oval(x + r * .5, y + r * .5, r), .12)
      ..dot(x - r * .34, y - r * .38, r * .22, Colors.white);
  }
}

void _lawBooks(ScenePaper p) {
  p.foot(2, 0, 50, 4);
  lyingBook(p, -23, 22, 0, 10, const Color(0xFF9C3F38), _gold);
  lyingBook(p, -20, 23, -10, 8.4, const Color(0xFF34548A), _gold);
  // An open one on top of them.
  final left = Path()
    ..moveTo(0, -20)
    ..quadraticBezierTo(-9, -25, -19, -21.4)
    ..lineTo(-19, -18.4)
    ..lineTo(0, -18.4)
    ..close();
  p.cut(left, _cream);
  p.cut(
    Path()
      ..moveTo(0, -20)
      ..quadraticBezierTo(9, -25, 20, -21.4)
      ..lineTo(20, -18.4)
      ..lineTo(0, -18.4)
      ..close(),
    _linen,
  );
}

void _inkwell(ScenePaper p) {
  p
    ..foot(1, 0, 20, 3)
    ..cut(box(-8, -10, 8, 0, 2.4), _navy)
    ..lay(box(-5, -13, 5, -9, 1), _gold);
  p.turned(1, -11, 24, () {
    final feather = Path()
      ..moveTo(0, -8)
      ..cubicTo(-7, -18, -5, -34, 3, -42)
      ..cubicTo(8, -32, 7, -18, 0, -8)
      ..close();
    p
      ..cut(feather, _cream)
      ..shade(feather, corners([1, -44, 10, -44, 10, -4, 0, -4]), .1)
      ..line(way([0, 0, 1.6, -36]), _linen, 1);
  });
}

void _candleLamp(ScenePaper p) {
  // The green lamp of the reading room.
  if (p.dark) paintGlow(p.canvas, const Offset(0, -10), 46, 26, lampWarm, .6);
  p
    ..foot(1, 0, 20, 3)
    ..cut(box(-8, -2.6, 8, 0, 1.2), _amber)
    ..lay(box(-1.2, -30, 1.2, -2), _gold);
  final shade = Path()
    ..moveTo(-13, -26)
    ..quadraticBezierTo(-11, -37, -5, -37)
    ..lineTo(5, -37)
    ..quadraticBezierTo(11, -37, 13, -26)
    ..close();
  p
    ..cut(shade, const Color(0xFF3F8A62))
    ..light(shade, corners([-13, -26, -6, -38, -2, -38, -7, -26]), .24);
  p.canvas.drawRect(
    const Rect.fromLTRB(-11.6, -26, 11.6, -24.6),
    Paint()..color = p.dark ? lampNear : const Color(0xFFFFF0C8),
  );
}

void _abacus(ScenePaper p) {
  p.foot(1, 0, 40, 4);
  p
    ..cut(box(-20, -34, -16.6, 0, .8), ScenePaper.wood)
    ..cut(box(16.6, -34, 20, 0, .8), ScenePaper.wood)
    ..cut(box(-20, -36, 20, -32.6, .8), ScenePaper.woodLight)
    ..cut(box(-20, -3.4, 20, 0, .8), ScenePaper.woodLight);
  for (final (i, (left, color)) in const [
    (3, _coral),
    (1, _gold),
    (4, _sky),
    (2, _mint),
  ].indexed) {
    final y = -27.6 + i * 6.4;
    p.line(way([-16.6, y, 16.6, y]), _linen, 1);
    for (var j = 0; j < 5; j++) {
      p.dot(j < left ? -14 + j * 5.0 : 14 - (4 - j) * 5.0, y, 2.6, color);
    }
  }
}

void _dice(ScenePaper p) {
  void one(double x, double foot, double turn, Color color, int eyes) {
    p.turned(x, foot - 7, turn, () {
      final side = box(-7, -7, 7, 7, 2);
      p
        ..cut(side, color)
        ..shade(side, box(3.6, -8, 8, 8), .1);
      final eye = color == _cream ? _navy : _cream;
      for (final (dx, dy) in [
        if (eyes.isOdd) (0.0, 0.0),
        if (eyes > 1) ...[(-3.6, -3.6), (3.6, 3.6)],
        if (eyes > 3) ...[(3.6, -3.6), (-3.6, 3.6)],
      ]) {
        p.dot(dx, dy, 1.3, eye);
      }
    });
  }

  p.foot(1, 0, 34, 4);
  one(-7.6, 0, 0, _coral, 5);
  one(7.8, 0, 0, _cream, 3);
  one(-1, -14, 0, _gold, 4);
}

void _apple(ScenePaper p) {
  p.foot(1, 0, 17, 3);
  final fruit = Path()
    ..moveTo(0, -14)
    ..cubicTo(-10, -18.6, -12, -4, -4.4, -.4)
    ..quadraticBezierTo(0, 1, 4.4, -.4)
    ..cubicTo(12, -4, 10, -18.6, 0, -14)
    ..close();
  p
    ..cut(fruit, _coral)
    ..shade(fruit, box(3, -18, 10, 1), .12)
    ..light(fruit, oval(-4.4, -10, 1.8, 3), .4)
    ..line(way([0, -14, 1, -18.6]), const Color(0xFF6B4636), 1.3)
    ..lay(
      Path()
        ..moveTo(1, -17)
        ..quadraticBezierTo(5, -21.4, 8.6, -18)
        ..quadraticBezierTo(5, -15.4, 1, -17)
        ..close(),
      _leaf,
    );
}

void _smallGlobe(ScenePaper p) {
  p
    ..foot(1, 0, 22, 3)
    ..cut(box(-8, -2.6, 8, 0, 1.2), _amber)
    ..lay(box(-1.2, -8, 1.2, -2), _amber)
    ..line(
      Path()..addArc(
        Rect.fromCircle(center: const Offset(0, -19), radius: 13),
        -1.2,
        3.2,
      ),
      _gold,
      1.8,
    )
    ..cut(oval(0, -19, 10.4), _sky)
    ..within(oval(0, -19, 10.4), () {
      p
        ..lay(oval(-3, -23, 5, 4), _mint)
        ..lay(oval(2, -14, 3.6, 5), _mint)
        ..area(oval(5, -15, 10), ScenePaper.shadeOf(.08));
    });
}

void _dish(ScenePaper p) {
  // Two of them, one on the other, with a lid.
  p.foot(1, 0, 32, 4);
  for (final (y, color) in const [(0.0, _coral), (-6.4, _mint)]) {
    p
      ..cut(box(-14, y - 5.6, 14, y, 1.4), _cream, lift: .6)
      ..lay(box(-12, y - 3.6, 12, y - 1.4, .8), color);
  }
}

void _seedling(ScenePaper p) {
  p.foot(1, 0, 18, 3);
  Path leaf(double way) => Path()
    ..moveTo(0, -24)
    ..cubicTo(way * 4, -33, way * 12, -34, way * 14, -31)
    ..cubicTo(way * 12, -24, way * 5, -22, 0, -24)
    ..close();
  final pot = corners([-8, -12, 8, -12, 6, 0, -6, 0]);
  p
    ..line(way([0, -11, 0, -26]), _leaf, 1.6)
    ..lay(leaf(-1), _mint)
    ..lay(leaf(1), const Color(0xFF5BA777))
    ..cut(pot, _coral)
    ..shade(pot, box(2.4, -13, 9, 0), .12)
    ..lay(box(-9, -13.6, 9, -10.6, .8), _amber);
}

void _tubeStand(ScenePaper p) {
  p.foot(1, 0, 32, 4);
  for (final (x, color) in const [(-9.0, _sky), (0.0, _coral), (9.0, _mint)]) {
    final tube = box(x - 2.8, -29, x + 2.8, -3, 2.8);
    p
      ..area(tube, Colors.white.withValues(alpha: p.dark ? .2 : .34))
      ..within(tube, () => p.lay(box(x - 3, -17, x + 3, 0), color))
      ..rule(tube, p.own(_cream), 1);
  }
  p
    ..cut(box(-16, -21, 16, -17.6, .8), ScenePaper.woodLight, lift: .6)
    ..cut(box(-16, -4, 16, 0, .8), ScenePaper.woodLight, lift: .6)
    ..cut(box(-16, -21, -13.6, 0, .6), ScenePaper.wood, lift: .4)
    ..cut(box(13.6, -21, 16, 0, .6), ScenePaper.wood, lift: .4);
}

void _fewCoins(ScenePaper p) {
  p.foot(1, 0, 32, 4);
  for (final (x, many) in const [(-7.0, 3), (7.4, 5)]) {
    for (var i = 0; i < many; i++) {
      p
        ..cut(box(x - 7, -4 - i * 4.0, x + 7, -i * 4.0, 1.8), _gold, lift: .4)
        ..lay(box(x - 7, -1.4 - i * 4.0, x + 7, -i * 4.0, .7), _amber);
    }
    p.lay(oval(x, -4.0 * many, 7, 1.9), const Color(0xFFFFDE8E));
  }
}

void _phone(ScenePaper p) {
  // On its little stand.
  p
    ..foot(1, 0, 18, 3)
    ..cut(corners([-7, -3, 7, -3, 9, 0, -9, 0]), _linen)
    ..cut(box(-8, -33, 8, -2, 2.4), _navy)
    ..lay(box(-6, -30, 6, -5, 1), _sky)
    ..lay(box(-4, -27, 4, -20, .8), _cream)
    ..lay(box(-4, -17.6, -.6, -13, .6), _coral)
    ..lay(box(.6, -17.6, 4, -13, .6), _gold)
    ..line(way([-3.4, -9, 3, -9]), _cream, 1.3);
}

void _letterTray(ScenePaper p) {
  // A tray with paper in it.
  p.foot(1, 0, 38, 4);
  for (final (y, x) in const [(-11.0, -15.0), (-9.4, -13.6), (-7.8, -15.4)]) {
    p.cut(box(x, y - 1.4, x + 29, y + 1, .4), _cream, lift: .4);
  }
  p
    ..cut(
      corners([
        -18,
        -9,
        -15,
        -9,
        -14,
        -3,
        14,
        -3,
        15,
        -9,
        18,
        -9,
        16,
        0,
        -16,
        0,
      ]),
      _slate,
    )
    ..lay(box(-6, -2.4, 6, -1, .6), _gold);
}

void _pillBox(ScenePaper p) {
  p.foot(1, 0, 24, 3);
  final jar = box(-8, -20, 8, 0, 2.4);
  p
    ..cut(jar, _sky)
    ..shade(jar, box(3, -21, 9, 1), .12)
    ..lay(box(-8, -14, 8, -6), _cream)
    ..line(way([-5, -11.6, 4, -11.6]), _slate, 1.2)
    ..line(way([-5, -8.6, 1, -8.6]), _slate, 1.2)
    ..cut(box(-9, -25, 9, -19.4, 1.4), _cream, lift: .5);
}

void _gauze(ScenePaper p) {
  p.foot(1, 0, 28, 4);
  p
    ..cut(box(-12, -15, 12, 0, 2), _cream)
    ..shade(box(-12, -15, 12, 0, 2), box(5, -16, 13, 1), .08)
    ..lay(oval(0, -15, 12, 3.4), _linen)
    ..line(oval(0, -15, 7.6, 2), const Color(0xFFCDB58E), .9)
    ..line(oval(0, -15, 3.6, 1), const Color(0xFFCDB58E), .9)
    ..lay(box(-12, -9, 12, -6), _mint);
}

void _clock(ScenePaper p) {
  p
    ..foot(1, 0, 22, 3)
    ..line(way([-7, -4, -10, 0]), _amber, 2.4)
    ..line(way([7, -4, 10, 0]), _amber, 2.4)
    ..cut(oval(0, -13, 11.4), _coral)
    ..lay(oval(0, -13, 8.8), _cream)
    ..line(way([0, -13, 0, -19.4]), _navy, 1.4)
    ..line(way([0, -13, 4.4, -10.6]), _navy, 1.4)
    ..cut(oval(-6.4, -25, 3.8, 2.8), _gold, lift: .5)
    ..cut(oval(6.4, -25, 3.8, 2.8), _gold, lift: .5);
}

void _mapRolls(ScenePaper p) {
  p.foot(1, 0, 20, 3);
  for (final (turn, long, color) in const [
    (-14.0, 40.0, _cream),
    (3.0, 44.0, _linen),
    (15.0, 38.0, _sky),
  ]) {
    p.turned(0, -6, turn, () {
      p
        ..cut(box(-3.4, -long, 3.4, 0, 1), color, lift: .5)
        ..shade(box(-3.4, -long, 3.4, 0, 1), box(1, -long, 4, 0), .1)
        ..lay(oval(0, -long, 3.4, 1.2), const Color(0xFFCDB58E));
    });
  }
  final pot = box(-9.4, -21, 9.4, 0, 2);
  p
    ..cut(pot, _amber)
    ..shade(pot, box(3, -22, 10, 1), .14)
    ..lay(box(-9.4, -16, 9.4, -13.6), _gold);
}

void _compassNeedle(ScenePaper p) {
  p
    ..foot(1, 0, 24, 3)
    ..cut(box(-8, -3, 8, 0, 1.2), ScenePaper.wood)
    ..cut(oval(0, -13, 11), _gold)
    ..lay(oval(0, -13, 8.6), _cream)
    ..lay(corners([-2, -13, 2, -13, 3.4, -20]), _coral)
    ..lay(corners([-2, -13, 2, -13, -3.4, -6]), _slate)
    ..dot(0, -13, 1.1, _navy);
}

void _smallHouse(ScenePaper p) {
  // A model of card, on its base.
  p
    ..foot(1, 0, 42, 4)
    ..cut(box(-20, -3, 20, 0, .8), ScenePaper.wood)
    ..cut(corners([-15, -3, -15, -17, -4, -26, 7, -17, 7, -3]), _cream)
    ..cut(corners([7, -3, 7, -17, 16, -15, 16, -3]), _linen, lift: .5)
    ..cut(
      corners([
        -17.4,
        -16,
        -4,
        -27.6,
        -1.4,
        -25.6,
        9,
        -16,
        7,
        -15.4,
        -4,
        -24.4,
        -15.4,
        -15,
      ]),
      _coral,
      lift: .6,
    )
    ..lay(box(-7, -11, -1, -3), _slate)
    ..lay(box(-12, -14, -8.4, -10), _sky)
    ..lay(box(1, -14, 4.6, -10), _sky)
    ..lay(box(10, -11.4, 13.4, -7.6), _sky);
}

void _helmet(ScenePaper p) {
  p.foot(1, 0, 34, 4);
  final shell = Path()
    ..moveTo(-14, -3)
    ..cubicTo(-14, -25, 14, -25, 14, -3)
    ..close();
  p
    ..cut(shell, _gold)
    ..shade(shell, box(5, -22, 15, 0), .1)
    ..cut(box(-3, -20.6, 3, -3, 2.4), const Color(0xFFFFD98A), lift: .4)
    ..cut(box(-16, -4, 18, 0, 1.8), _amber);
}

void _oilCan(ScenePaper p) {
  final can = corners([-10, 0, -8, -13, 8, -13, 10, 0]);
  p
    ..foot(1, 0, 22, 3)
    ..strip(way([5, -13, 15, -27]), _slate, 2)
    ..line(
      Path()
        ..moveTo(-8, -11)
        ..cubicTo(-17, -12, -16, -3, -10, -2),
      _slate,
      2,
    )
    ..cut(can, _coral)
    ..shade(can, box(3, -14, 11, 1), .13)
    ..cut(corners([-8, -13, 8, -13, 3, -19, -3, -19]), _coral, lift: .5)
    ..lay(box(-8.6, -8, 8.6, -5), _cream);
}

void _bolts(ScenePaper p) {
  p.foot(1, 0, 32, 4);
  void nut(double x, double y, double r, Color color) => p
    ..cut(
      Path()
        ..addPolygon([
          for (final (dx, dy) in const [
            (-1.0, 0.0),
            (-.5, -.87),
            (.5, -.87),
            (1.0, 0.0),
            (.5, .87),
            (-.5, .87),
          ])
            Offset(x + dx * r, y + dy * r),
        ], true)
        ..addOval(Rect.fromCircle(center: Offset(x, y), radius: r * .44))
        ..fillType = PathFillType.evenOdd,
      color,
      lift: .6,
    );

  nut(-7, -6.4, 7.4, _gold);
  nut(7.4, -5, 5.8, const Color(0xFFAEBBC8));
  p
    ..cut(box(-1.8, -19, 3.8, -12, .8), const Color(0xFFAEBBC8), lift: .5)
    ..lay(box(-.2, -13, 2.2, -10.6), _slate);
}

void _brushes(ScenePaper p) {
  p.foot(1, 0, 18, 3);
  for (final (turn, long, color) in const [
    (-20.0, 38.0, _coral),
    (-6.0, 43.0, _sky),
    (8.0, 40.0, _gold),
    (21.0, 36.0, _mint),
  ]) {
    p.turned(0, -5, turn, () {
      p
        ..lay(box(-1.1, -long + 10, 1.1, 0), ScenePaper.woodLight)
        ..lay(
          box(-1.7, -long + 7, 1.7, -long + 12, .4),
          const Color(0xFFAEBBC8),
        )
        ..lay(
          Path()
            ..moveTo(-2.4, -long + 7)
            ..quadraticBezierTo(-3, -long + 2, 0, -long)
            ..quadraticBezierTo(3, -long + 2, 2.4, -long + 7)
            ..close(),
          color,
        );
    });
  }
  final jar = box(-8, -19, 8, 0, 2);
  p
    ..cut(jar, _cream)
    ..shade(jar, box(3, -20, 9, 1), .1)
    ..lay(box(-8, -8, 8, -5.4), _coral);
}

void _paintPots(ScenePaper p) {
  p.foot(1, 0, 40, 4);
  for (final (x, color) in const [
    (-13.0, _coral),
    (0.0, _gold),
    (13.0, _sky),
  ]) {
    p
      ..cut(box(x - 5.6, -11, x + 5.6, 0, 1), _cream, lift: .6)
      ..lay(oval(x, -11, 5.6, 1.7), color)
      ..lay(box(x - 5.6, -6.4, x + 5.6, -3.6), color);
  }
}

void _metronome(ScenePaper p) {
  final body = corners([-11, 0, -5, -34, 5, -34, 11, 0]);
  p
    ..foot(1, 0, 24, 3)
    ..cut(body, const Color(0xFF9C5A35))
    ..shade(body, corners([1, -34, 5, -34, 11, 0, 4, 0]), .14)
    ..lay(corners([-6, -9, -3.6, -29, 3.6, -29, 6, -9]), _cream);
  for (var i = 0; i < 5; i++) {
    p.line(way([-1.4, -26.0 + i * 3.6, 1.4, -26.0 + i * 3.6]), _slate, .7);
  }
  p.turned(0, -8, 17, () {
    p
      ..line(way([0, 0, 0, -30]), _navy, 1.5)
      ..cut(corners([-3, -22, 3, -22, 2, -17, -2, -17]), _gold, lift: .5);
  });
  p.lay(box(-9.4, -8, 9.4, -5.4), _amber);
}

void _stool(ScenePaper p) {
  p
    ..foot(1, 0, 28, 4)
    ..cut(box(-9.6, -28, -7, 0, .6), _navy)
    ..cut(box(7, -28, 9.6, 0, .6), _navy)
    ..lay(box(-8, -13, 8, -11), _navy)
    ..cut(box(-13, -34, 13, -26.6, 3), _coral);
}

void _clapper(ScenePaper p) {
  void stripes(Path bar, double top) => p
    ..cut(bar, _cream, lift: .6)
    ..within(bar, () {
      for (var x = -26.0; x < 24; x += 9.4) {
        p.lay(
          corners([x, top, x + 4.7, top, x + 8.7, top + 6, x + 4, top + 6]),
          _navy,
        );
      }
    });
  p.foot(1, 0, 38, 4);
  p.turned(-17, -24, -13, () {
    p.canvas.translate(17, 24);
    stripes(box(-18, -31, 18, -25), -31);
  });
  p
    ..cut(box(-18, -24, 18, 0, 1.4), _navy)
    ..line(way([-14, -11, 14, -11]), _slate, 1)
    ..line(way([-3, -16, -3, -4]), _slate, 1)
    ..lay(corners([4, -8.6, 4, -3, 9, -5.8]), _coral);
  stripes(box(-18, -24, 18, -18), -24);
  p.dot(-15.4, -24, 1.5, _gold);
}

void _crates(ScenePaper p) {
  p.foot(1, 0, 38, 4);
  for (final x in const [-10.6, -4.0, 2.6, 9.2]) {
    p.dot(x + 1, -17, 4.2, x < 0 ? _coral : _gold);
  }
  p.dot(-6, -20.6, 4.2, _coral);
  p.dot(6, -20.6, 4.2, _gold);
  for (final y in const [-16.0, -10.4, -4.8]) {
    p.cut(box(-17, y, 17, y + 4.6, .6), ScenePaper.woodLight, lift: .4);
  }
  p
    ..lay(box(-17, -16, -13.4, 0, .4), ScenePaper.wood)
    ..lay(box(13.4, -16, 17, 0, .4), ScenePaper.wood);
}

void _bicycle(ScenePaper p) {
  p.foot(1, 0, 48, 3);
  for (final x in const [-14.0, 14.0]) {
    p
      ..line(oval(x, -9.4, 9), _navy, 1.8)
      ..line(way([x - 6, -15, x + 6, -4]), _linen, .6)
      ..line(way([x + 6, -15, x - 6, -4]), _linen, .6)
      ..dot(x, -9.4, 1.4, _navy);
  }
  p
    ..line(way([-14, -9.4, -7, -21, 8, -21, -1, -9.4]), _coral, 2.2)
    ..line(way([-14, -9.4, -1, -9.4, -8, -24]), _coral, 2.2)
    ..line(way([14, -9.4, 7, -27, 11, -28]), _coral, 2.2)
    ..line(way([-12, -25, -5, -25]), _navy, 2.6);
}

void _flowerPot(ScenePaper p) {
  p.foot(1, 0, 20, 3);
  for (final (x, y, color) in const [
    (-6.4, -23.0, _coral),
    (6.4, -24.0, _coral),
    (0.0, -29.0, _gold),
    (-9.0, -16.6, _leaf),
    (9.0, -17.0, _leaf),
    (0.0, -19.0, _leaf),
  ]) {
    p.lay(oval(x, y, 4.8, 4.2), color);
  }
  final pot = corners([-9, -14, 9, -14, 7, 0, -7, 0]);
  p
    ..cut(pot, _slate)
    ..shade(pot, box(3, -15, 10, 1), .14);
}

void _stonePieces(ScenePaper p) {
  p.foot(1, 0, 32, 4);
  final large = corners([-14, 0, -15, -9, -7, -16, 1, -13, 4, 0]);
  p
    ..cut(large, _linen)
    ..shade(large, corners([-7, -16, 1, -13, 4, 0, -4, 0]), .12)
    ..cut(corners([5, 0, 4, -7, 10, -10, 15, -5, 15, 0]), _coral, lift: .6);
}
