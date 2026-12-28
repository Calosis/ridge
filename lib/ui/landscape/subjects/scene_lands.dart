import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart' show RidgeType;
import '../campus_sky.dart';
import '../paper_trees.dart';
import '../scene_light.dart' show SceneLight;
import 'building_subjects.dart' show paintCrane, paintPlant;
import 'scene_paper.dart';
import 'scene_rooms.dart' show column;
import 'scene_things.dart' show way;

const _cream = SubjectPaper.cream, _linen = SubjectPaper.linen;
const _navy = SubjectPaper.navy;
const _gold = SubjectPaper.gold;
const _coral = SubjectPaper.coral, _sky = SubjectPaper.sky;
const _mint = SubjectPaper.mint, _straw = SubjectPaper.straw;
const _slate = SubjectPaper.slate, _amber = SubjectPaper.amber;

/// The sky of a course: its pigment above, for words, running out into the
/// light over the land.
void _openSky(ScenePaper p, double horizon, {double sunAt = 26}) {
  final low = p.dark
      ? mixed(p.ground, const Color(0xFFFFB98A), .52)
      : mixed(p.ground, const Color(0xFFFFF0D2), .86);
  p
    ..fill(-2, -p.above - 2, p.wide + 2, 2, p.lit)
    ..slope(
      Rect.fromLTRB(-2, 0, p.wide + 2, horizon + 6),
      [
        p.lit,
        mixed(p.lit, low, p.dark ? .22 : .34),
        mixed(p.lit, low, .74),
        low,
      ],
      const [0, .34, .74, 1],
    );
  final sun = Offset(p.from(p.narrow ? 30 : 58, 0), sunAt);
  // It ends below the words.
  paintGlow(p.canvas, sun, sunAt, sunAt, lampNear, p.dark ? .3 : .5);
  p.canvas.drawCircle(
    sun,
    8,
    Paint()..color = p.dark ? const Color(0xFFFFE3B0) : const Color(0xFFFFFBEC),
  );
}

/// The mountain, in the pigment and the air before it.
void _mountain(ScenePaper p, double foot, {double size = 1}) {
  final long = (p.wide * 1.04).clamp(236.0, 340.0) * size;
  p.ridge(
    (p.wide - long) * (.1 + .7 * p.crop),
    foot,
    long,
    long / 6.4,
    p.dark
        ? mixed(p.ground, const Color(0xFF2A2350), .45)
        : mixed(p.ground, const Color(0xFFD5E2EC), .36),
  );
}

Path _hill(ScenePaper p, double y, double bow, double turn) {
  final path = Path()..moveTo(-2, 104);
  for (var x = -2.0; x <= p.wide + 6; x += 6) {
    path.lineTo(x, y - bow * math.sin((x / 190 + turn) * 2 * math.pi));
  }
  return path
    ..lineTo(p.wide + 6, 104)
    ..close();
}

const _far = Color(0xFF8DAE9A), _green = Color(0xFF5E8A70);
const _deep = Color(0xFF3C6552);

/// Civil engineering: an arch carries the road over a gorge.
void paintGorge(ScenePaper p) {
  _openSky(p, 50, sunAt: 14);
  _mountain(p, 48, size: .78);
  final x = p.lead, half = p.narrow ? 52.0 : 66.0;
  const road = 40.0;
  final l = x - half, r = x + half;
  p
    ..area(_hill(p, 47, 4, p.crop), p.land(_far))
    ..area(_hill(p, 54, -3, p.crop + .4), p.land(_green))
    ..area(_hill(p, 61, 2, p.crop + .2), p.land(_deep));
  // The river comes out of the hills and towards us.
  final river = Path()
    ..moveTo(x - 7, 61)
    ..cubicTo(x + 16, 66, x + 12, 70, x - 5, 74)
    ..cubicTo(x - 24, 80, x - 34, 88, x - 38, 104)
    ..lineTo(x + 36, 104)
    ..cubicTo(x + 34, 90, x + 28, 82, x + 14, 77)
    ..cubicTo(x + 24, 70, x + 18, 64, x + 1, 61)
    ..close();
  final water = p.dark ? const Color(0xFF52679A) : const Color(0xFF86C0D8);
  p.area(river, water);
  final glints = Path();
  for (final (from, y, long) in const [
    (-4.0, 78.0, 9.0),
    (-18.0, 84.0, 14.0),
    (8.0, 87.0, 12.0),
    (-22.0, 93.0, 18.0),
    (10.0, 96.0, 16.0),
  ]) {
    glints
      ..moveTo(x + from, y)
      ..relativeLineTo(long, 0);
  }
  p.rule(glints, Colors.white.withValues(alpha: p.dark ? .22 : .6), 1.2);
  // Rock on both sides, in steps, and in the light on the right.
  Path cliff(double from, double way, double out) => Path()
    ..addPolygon([
      Offset(out, road + 2),
      Offset(from + 4 * way, road + 2),
      Offset(from + 7 * way, 52),
      Offset(from + 3 * way, 57),
      Offset(from + 10 * way, 66),
      Offset(from + 8 * way, 74),
      Offset(from + 17 * way, 84),
      Offset(from + 15 * way, 91),
      Offset(from + 25 * way, 104),
      Offset(out, 104),
    ], true);
  final rock = p.land(mixed(const Color(0xFFD0A06C), p.ground, .14));
  for (final right in const [false, true]) {
    final from = right ? r : l, way = right ? -1.0 : 1.0;
    final path = cliff(from, way, right ? p.wide + 6 : -6);
    p
      ..area(path, right ? rock : mixed(rock, Colors.black, .2))
      ..within(path, () {
        // Layers of rock, some lighter and some darker, each a little uneven.
        const layers = [
          (47.0, 55.0, .10),
          (62.0, 66.0, .08),
          (72.0, 81.0, .13),
          (89.0, 94.0, .09),
        ];
        for (final (top, foot, strong) in layers) {
          final layer = Path()..moveTo(-8, top);
          for (var at = -8.0; at < p.wide + 16; at += 12) {
            layer.lineTo(at, top + math.sin(at * .043 + top) * 1.7);
          }
          for (var at = p.wide + 16; at > -20; at -= 12) {
            layer.lineTo(at, foot + math.sin(at * .037 + foot) * 2.1);
          }
          p.area(layer..close(), ScenePaper.shadeOf(strong));
        }
        // Where it has broken.
        final some = p.random(right ? 21 : 22), cracks = Path();
        for (var at = 4.0; at < p.wide; at += 15 + some.nextInt(16)) {
          final top = 46.0 + some.nextInt(40);
          cracks
            ..moveTo(at, top)
            ..relativeLineTo(1.6, 4)
            ..relativeLineTo(-1.2, 3.4 + some.nextInt(4));
        }
        p.rule(cracks, ScenePaper.shadeOf(.2), .9);
      });
  }
  // The arch, and the posts that stand on it.
  final foot = half - 7;
  double arch(double at) => road + 6.4 + 41 * math.pow((at - x) / foot, 2);
  final curve = Path()..moveTo(x - foot, arch(x - foot));
  for (var i = 1; i <= 40; i++) {
    final at = x - foot + i * foot / 20;
    curve.lineTo(at, arch(at));
  }
  final posts = Path();
  for (var i = -5; i <= 5; i++) {
    final at = x + i * foot / 5;
    if (i.abs() < 2) continue;
    posts.addRect(Rect.fromLTRB(at - 1.2, road, at + 1.2, arch(at)));
  }
  for (final side in const [-1.0, 1.0]) {
    p.lay(
      corners([
        x + side * (foot - 4),
        arch(x - foot) - 3,
        x + side * (foot + 7),
        arch(x - foot) - 5,
        x + side * (foot + 7),
        arch(x - foot) + 7,
        x + side * (foot - 1),
        arch(x - foot) + 5,
      ]),
      const Color(0xFFD5C09B),
    );
  }
  p
    ..lay(posts, _linen)
    ..strip(curve, _cream, 5.4, lift: 1.8)
    ..rule(curve.shift(const Offset(0, 1.9)), ScenePaper.shadeOf(.12), 1.6)
    ..cut(box(-6, road - 2, p.wide + 6, road + 3.6), _cream, lift: 1.4)
    ..fill(
      -6,
      road + 1.8,
      p.wide + 6,
      road + 3.6,
      p.own(const Color(0xFFD5C09B)),
    )
    ..fill(-6, road - 7.6, p.wide + 6, road - 6.6, p.own(_cream));
  final rails = Path();
  for (var at = 2.0; at < p.wide; at += 6) {
    rails.addRect(Rect.fromLTWH(at, road - 7, .9, 5.4));
  }
  p.lay(rails, _cream);
  p
    ..at(x - 14, road - 1.6, 1.3, () => _truck(p))
    ..at(x + 38, road - 1.6, 1.25, () => _car(p, _sky));
  if (!p.narrow) {
    p.at(x - 118 * p.sense, road - 1.6, 1.25, () => _car(p, _coral));
  }
  // Near by: the edge that one looks from, with what grows on it.
  final near = Path()
    ..moveTo(p.from(-4, 0), 86)
    ..quadraticBezierTo(
      p.from(p.wide * .18, 0),
      85,
      p.from(p.wide * .34, 0),
      104,
    )
    ..lineTo(p.from(-4, 0), 104)
    ..close();
  p.area(near, p.land(const Color(0xFF2F5546)));
  p
    ..at(p.from(p.narrow ? 20 : 50, 0), 97, 1.1, () => _aloe(p))
    ..frontOf(p.land(_deep));
}

void _truck(ScenePaper p) {
  p
    ..cut(box(-15, -15, 7, -2.6, 1), _gold, lift: .8)
    ..fill(-15, -7, 7, -5, p.own(_cream))
    ..cut(
      Path()
        ..moveTo(8, -2.6)
        ..lineTo(8, -12)
        ..lineTo(13, -12)
        ..lineTo(16.4, -7.4)
        ..lineTo(16.4, -2.6)
        ..close(),
      _coral,
      lift: .8,
    )
    ..lay(corners([10, -10.4, 12.6, -10.4, 14.6, -7.4, 10, -7.4]), _sky);
  for (final x in const [-10.6, -5.0, 11.6]) {
    p
      ..dot(x, -2.4, 2.4, _navy)
      ..dot(x, -2.4, .9, _linen);
  }
}

void _car(ScenePaper p, Color color) {
  p
    ..cut(
      Path()
        ..moveTo(-9, -2.4)
        ..lineTo(-9, -5.6)
        ..lineTo(-5, -6.4)
        ..lineTo(-2.6, -9.6)
        ..lineTo(3.4, -9.6)
        ..lineTo(6, -6.4)
        ..lineTo(9, -5.6)
        ..lineTo(9, -2.4)
        ..close(),
      color,
      lift: .8,
    )
    ..lay(corners([-3.4, -6.4, -1.8, -8.6, 2.8, -8.6, 4.4, -6.4]), _navy)
    ..dot(-5, -2.2, 1.9, _navy)
    ..dot(5, -2.2, 1.9, _navy);
}

/// An aloe in flower.
void _aloe(ScenePaper p) {
  Path leaf(double long, double wide) => Path()
    ..moveTo(-wide, 0)
    ..quadraticBezierTo(-wide * .9, -long * .6, 0, -long)
    ..quadraticBezierTo(wide * .9, -long * .6, wide, 0)
    ..close();
  p.line(way([0, -10, 2, -34]), const Color(0xFF8A5638), 1.8);
  final flower = Path()
    ..moveTo(-3.4, -28)
    ..quadraticBezierTo(-4, -40, 3, -48)
    ..quadraticBezierTo(8.4, -40, 6.4, -27)
    ..close();
  p
    ..cut(flower, const Color(0xFFE2603F), lift: .8)
    ..light(flower, corners([-4, -28, 3, -48, 1.4, -28]), .24);
  for (final (turn, long, light) in const [
    (-74.0, 22.0, false),
    (72.0, 23.0, false),
    (-48.0, 26.0, true),
    (46.0, 26.0, false),
    (-22.0, 28.0, false),
    (20.0, 28.0, true),
    (-2.0, 24.0, true),
  ]) {
    p.turned(0, 0, turn, () {
      final path = leaf(long, 3.6);
      p.area(
        path,
        p.land(light ? const Color(0xFF7FB08E) : const Color(0xFF5B8F74)),
      );
    });
  }
}

/// Outside, under the ridge: only the sky and the land,
/// with the [letters] of the course cut out of paper and set up in it.
void paintLand(ScenePaper p, String letters) {
  _openSky(p, 60);
  _mountain(p, 62);
  p
    ..area(_hill(p, 60, 5, p.crop), p.land(_far))
    ..area(_hill(p, 70, -4, p.crop + .3), p.land(_green));
  _pines(p, 72);
  _letters(p, letters);
  p
    ..area(_hill(p, 91, 3, p.crop + .6), p.land(_deep))
    ..frontOf(p.land(_deep));
}

/// They stand in the grass like a sign, with their feet hidden by it.
void _letters(ScenePaper p, String letters) {
  if (letters.isEmpty) return;
  TextPainter words(Color color) => TextPainter(
    text: TextSpan(
      text: letters,
      style: RidgeType.figure(letters.length > 1 ? 50 : 64, color: color),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final face = words(p.own(_cream));
  final shade = words(ScenePaper.shadeOf(.24));
  final at = Offset(p.lead - face.width / 2, 98 - face.height);
  shade.paint(p.canvas, at + Offset(2.6 * p.sense, 2.2));
  face.paint(p.canvas, at);
  shade.dispose();
  face.dispose();
}

/// The light on the trees. The sky here is that of the course, at no hour.
const _morning = SceneLight(
  CampusSky(
    top: Color(0xFF8FBBE6),
    mid: Color(0xFFBCD7EF),
    bottom: Color(0xFFF3E6D6),
    back: Color(0xFFA6BACF),
    ridge: Color(0xFF7C96B4),
    light: Color(0xFFF6DFC4),
    shade: Color(0xFF3F5F70),
    cloud: Color(0xFFFFF8EE),
    sun: Color(0xFFFFF6DF),
    text: Color(0xFF0F1C2E),
    stars: 0,
  ),
  0,
);
const _evening = SceneLight(
  CampusSky(
    top: Color(0xFF23274F),
    mid: Color(0xFF3E457E),
    bottom: Color(0xFFB67E9B),
    back: Color(0xFF735D8B),
    ridge: Color(0xFF463E6D),
    light: Color(0xFFDFBEB6),
    shade: Color(0xFF1C2443),
    cloud: Color(0xFFCEC4CB),
    sun: Color(0xFFFFE3AD),
    text: Color(0xFFF5EEE2),
    stars: 0,
  ),
  .4,
);

/// Umbrella pines on a slope.
void _pines(ScenePaper p, double foot) {
  final some = p.random(15), trees = PaperTrees();
  for (var x = 8.0 + some.nextInt(20); x < p.wide; x += 26 + some.nextInt(34)) {
    trees.pine(x, foot + some.nextInt(3), 15.0 + some.nextInt(7), x.round());
  }
  trees.paint(p.canvas, p.dark ? _evening : _morning);
}

// --- A street and a terrace --------------------------------------------------

/// Houses in every colour under the mountain, as they stand on its slopes.
void paintStreet(
  ScenePaper p,
  SceneThing lead,
  List<SceneThing> small, {
  bool flags = false,
}) {
  _openSky(p, 56, sunAt: 20);
  _mountain(p, 54);
  final some = p.random(17);
  const paints = [
    Color(0xFFE98A6B),
    Color(0xFFF5D491),
    Color(0xFF86C3B4),
    Color(0xFF9DBFE3),
    Color(0xFFE79BA8),
    Color(0xFFBFD08A),
  ];
  var i = some.nextInt(6);
  for (var x = -8.0; x < p.wide + 4; i++) {
    final broad = 42.0 + some.nextInt(3) * 6, high = 33.0 + some.nextInt(3) * 5;
    _house(p, x, x + broad, 82 - high, paints[i % 6], i);
    x += broad;
  }
  if (flags) {
    // From house to house over the street.
    final line = Path()..moveTo(-2, 30);
    const step = 11.0;
    double hang(double x) =>
        30 + 9 * math.sin(math.pi * ((x + 2) / (p.wide + 4) * 2 % 1));
    for (var x = 0.0; x < p.wide + 4; x += 3) {
      line.lineTo(x, hang(x));
    }
    p.line(line, _linen, .8);
    const colors = [_coral, _cream, _gold, _mint, _sky];
    for (var x = 3.0, j = 0; x < p.wide; x += step, j++) {
      p.lay(
        corners([x, hang(x), x + 8, hang(x + 8), x + 4, hang(x + 4) + 9]),
        colors[j % 5],
      );
    }
  }
  // The pavement and the street.
  final stone = p.own(mixed(const Color(0xFFD8C3A3), p.ground, .1));
  p
    ..fill(-2, 82, p.wide + 2, 102, stone)
    ..fill(-2, 82, p.wide + 2, 83.6, ScenePaper.shadeOf(.2));
  final joints = Path();
  for (final (row, y) in const [84.0, 88.4, 93.4].indexed) {
    joints
      ..moveTo(-2, y + 4.4)
      ..lineTo(p.wide + 2, y + 4.4);
    for (var x = row * 7.0 - 4; x < p.wide; x += 17 + row * 2) {
      joints
        ..moveTo(x, y)
        ..relativeLineTo(-1.4, 4.4);
    }
  }
  p
    ..rule(joints, ScenePaper.shadeOf(.1), .8)
    ..setOut(lead, small, foot: 96)
    ..frontOf(stone);
}

/// A flat front with steps along the top, a door and two windows.
void _house(ScenePaper p, double l, double r, double top, Color paint, int i) {
  final color = p.own(mixed(paint, p.ground, .1)), wide = r - l;
  final front = Path()
    ..moveTo(l, 84)
    ..lineTo(l, top);
  if (i % 3 == 0) {
    front
      ..lineTo(l + wide * .26, top)
      ..lineTo(l + wide * .26, top - 5)
      ..lineTo(l + wide * .74, top - 5)
      ..lineTo(l + wide * .74, top)
      ..lineTo(r, top);
  } else if (i % 3 == 1) {
    front
      ..lineTo(l + wide * .3, top)
      ..quadraticBezierTo(l + wide * .5, top - 11, l + wide * .7, top)
      ..lineTo(r, top);
  } else {
    front.lineTo(r, top);
  }
  front
    ..lineTo(r, 84)
    ..close();
  p
    ..area(front, color)
    ..rule(front, mixed(color, Colors.white, .3), 1)
    ..fill(r - 2.4, top, r, 84, ScenePaper.shadeOf(.12))
    ..fill(l, top + 3, r, top + 5, p.own(_cream));
  final door = l + wide * (i.isEven ? .5 : .2);
  p
    ..lay(box(door - 1.2, 61, door + 10.2, 84, .6), _cream)
    ..lay(box(door, 62.4, door + 9, 84), i.isEven ? _navy : _coral)
    ..dot(door + 7, 74, .8, _gold);
  for (final at in i.isEven ? const [.1] : const [.5]) {
    final x = l + wide * at;
    p
      ..lay(box(x - 1.2, 59, x + 13.2, 73.4, .6), _cream)
      ..area(
        box(x, 60.2, x + 12, 72),
        p.dark ? const Color(0xFFFFD48A) : const Color(0xFF6F93AE),
      )
      ..fill(x + 5.4, 60.2, x + 6.6, 72, p.own(_cream))
      ..lay(box(x - 2, 73, x + 14, 74.8, .6), _cream);
  }
}

/// A terrace with columns, open to the land.
void paintColonnade(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  _openSky(p, 60, sunAt: 24);
  _mountain(p, 62);
  p
    ..area(_hill(p, 61, 5, p.crop), p.land(_far))
    ..area(_hill(p, 70, -4, p.crop + .3), p.land(_green));
  _pines(p, 73);
  // A low wall between them.
  final stone = p.own(const Color(0xFFE2CFAC));
  p
    ..fill(-2, 72, p.wide + 2, 83, stone)
    ..fill(-2, 72, p.wide + 2, 74.4, p.own(_cream))
    ..fill(-2, 74.4, p.wide + 2, 76, ScenePaper.shadeOf(.12));
  for (final (i, at) in [
    for (
      var x = p.narrow ? 13.0 : 22.0;
      x < p.wide + 8;
      x += p.narrow ? 128 : 86
    )
      x,
  ].indexed) {
    // The second one has lost its top.
    column(p, p.from(at, 0), top: i == 1 && !p.narrow ? 30 : 4, foot: 84);
  }
  p
    ..desk(
      top: const Color(0xFFD9C6A4),
      light: _cream,
      body: mixed(p.ground, const Color(0xFF6B5A44), .4),
    )
    ..setOut(lead, small);
}

// --- Geology, the sea, the past, the sky ------------------------------------

/// A cliff in folds, with the hammer that stands before it.
void paintStrata(ScenePaper p) {
  _openSky(p, 48, sunAt: 15);
  _mountain(p, 46, size: .74);
  double fold(double x, double depth) =>
      42 +
      depth -
      10 *
          (1 - depth / 90) *
          math.sin((x * p.sense / 150 + p.crop) * 2 * math.pi) -
      4 * math.sin((x / 61 + p.crop) * 2 * math.pi);
  final some = p.random(18);
  const rock = [
    _gold,
    _coral,
    _linen,
    Color(0xFF9C5A4A),
    Color(0xFFE2A268),
    _slate,
    _straw,
    _amber,
    Color(0xFF7A4B45),
  ];
  for (final (i, color) in rock.indexed) {
    final layer = Path()..moveTo(-4, 106);
    for (var x = -4.0; x <= p.wide + 8; x += 3) {
      layer.lineTo(x, fold(x, i * 7.0));
    }
    layer
      ..lineTo(p.wide + 8, 106)
      ..close();
    p
      ..area(layer, p.own(mixed(color, p.ground, .06)))
      ..within(layer, () {
        // A little shade under the edge of the layer above.
        final edge = Path();
        for (var x = -4.0; x <= p.wide + 8; x += 3) {
          x < -3
              ? edge.moveTo(x, fold(x, i * 7.0))
              : edge.lineTo(x, fold(x, i * 7.0));
        }
        p.rule(edge, ScenePaper.shadeOf(.12), 1.6);
      });
    for (var n = 0; n < p.wide / 46; n++) {
      final x = some.nextDouble() * p.wide;
      if (i == 2 && n < 2) {
        _shell(p, x, fold(x, i * 7.0 + 4));
      } else {
        p.area(
          oval(x, fold(x, i * 7.0 + 3.8), 2.2, 1),
          ScenePaper.shadeOf(.14),
        );
      }
    }
  }
  // A ledge to stand on.
  final ledge = p.own(mixed(const Color(0xFF8A5B47), p.ground, .2));
  p
    ..area(_hill(p, 90, 2, p.crop + .1), ledge)
    ..area(_hill(p, 95, 1.4, p.crop + .5), mixed(ledge, Colors.black, .14));
  p
    ..at(p.lead + 16 * p.sense, 95, 1, () {
      p
        ..shadow(-17, 19, 0, 14)
        ..cut(
          corners([-20, 1, -17, -13, -5, -19, 11, -16, 20, -6, 21, 1]),
          _straw,
        )
        ..shade(
          corners([-20, 1, -17, -13, -5, -19, 11, -16, 20, -6, 21, 1]),
          corners([-5, -19, 11, -16, 20, -6, 21, 1, 3, 1]),
          .16,
        );
    })
    ..at(p.lead - 12 * p.sense, 95, 1, () => _hammer(p));
  if (!p.narrow) {
    p.at(p.from(66, 0), 95, 1, () => _rucksack(p));
  }
  p.frontOf(mixed(ledge, Colors.black, .14));
}

/// It leans, with its head up.
void _hammer(ScenePaper p) {
  p
    ..foot(0, 0, 14, 3)
    ..turned(0, 0, 13 * p.sense, () {
      final head = Path()
        ..moveTo(-17, -72)
        ..lineTo(-8, -72)
        ..lineTo(-6, -70)
        ..lineTo(6, -70)
        ..quadraticBezierTo(20, -70, 28, -58)
        ..quadraticBezierTo(17, -63, 6, -60)
        ..lineTo(-6, -60)
        ..lineTo(-8, -58)
        ..lineTo(-17, -58)
        ..close();
      p
        ..cut(box(-3.4, -66, 3.4, 0, 2), _gold, lift: 1.2)
        ..shade(box(-3.4, -66, 3.4, 0, 2), box(.8, -66, 4, 0), .12)
        ..cut(box(-4, -25, 4, 0, 2.4), _navy, lift: .8)
        ..cut(head, _cream, lift: 1.4)
        ..shade(head, corners([-18, -63, 30, -63, 30, -56, -18, -56]), .14)
        ..lay(box(-4.4, -74, 4.4, -69, 1), _navy);
    });
}

void _rucksack(ScenePaper p) {
  p
    ..shadow(-15, 16, 0, 14)
    ..line(
      Path()
        ..moveTo(-5, -33)
        ..quadraticBezierTo(0, -42, 5, -33),
      _navy,
      2.4,
    )
    ..cut(box(-16, -35, 16, 0, 9), _coral, lift: 1.2)
    ..shade(box(-16, -35, 16, 0, 9), box(6, -36, 18, 1), .12)
    ..cut(box(-10.6, -17, 10.6, -2, 3), _amber, lift: .6)
    ..cut(box(-14, -31, 14, -20, 5), _gold, lift: .6)
    ..lay(box(-2, -23, 2, -14, .8), _navy);
}

/// Something that has been in the rock for a long time.
void _shell(ScenePaper p, double x, double y) {
  final spiral = Path()..moveTo(x, y);
  for (var a = 0.0; a < 15; a += .3) {
    spiral.lineTo(x + math.cos(a) * a * .34, y + math.sin(a) * a * .26);
  }
  p.rule(spiral, p.own(const Color(0xFF8A5638)), 1);
}

/// The sea: a whale goes down in front of the evening sun.
void paintSea(ScenePaper p) {
  _openSky(p, 56, sunAt: 17);
  _mountain(p, 54, size: .86);
  final x = p.lead;
  final water = p.dark
      ? const [
          Color(0xFF3F5F90),
          Color(0xFF35527F),
          Color(0xFF2B4570),
          Color(0xFF22385F),
        ]
      : const [
          Color(0xFF7DB7D6),
          Color(0xFF5FA0C8),
          Color(0xFF4486B3),
          Color(0xFF356F9B),
        ];
  Path wave(double y, double long, double high, double shift) {
    final path = Path()..moveTo(-4, 106);
    for (var at = -4.0; at <= p.wide + 6; at += 2) {
      path.lineTo(
        at,
        y -
            high *
                math.pow(math.sin(((at + shift) / long) * math.pi).abs(), .7),
      );
    }
    return path
      ..lineTo(p.wide + 6, 106)
      ..close();
  }

  p
    ..fill(-2, 54, p.wide + 2, 104, water[0])
    ..fill(-2, 54, p.wide + 2, 55, Colors.white.withValues(alpha: .3));
  final sun = p.from(p.narrow ? 30 : 58, 0), glints = Path();
  final some = p.random(19);
  for (var i = 0; i < 12; i++) {
    final half = 3 + i * 1.1;
    glints
      ..moveTo(sun - half + some.nextInt(7) - 3, 57 + i * 2.1)
      ..relativeLineTo(half * 1.6, 0);
  }
  p
    ..rule(glints, lampNear.withValues(alpha: p.dark ? .4 : .75), 1)
    ..area(wave(68, 27, 2.6, 5), water[1]);
  // A boat, small, so that one sees how large the tail is.
  if (!p.narrow) {
    p.at(p.from(116, 0), 66, 1, () {
      p
        ..cut(corners([-1, -20, -1, -4, -12, -4]), _cream, lift: .5)
        ..cut(corners([1, -17, 1, -4, 9, -4]), _coral, lift: .5)
        ..cut(corners([-13, -3, 12, -3, 8, 2.4, -9, 2.4]), _navy, lift: .5);
    });
  }
  // Smooth edges and a notch in the middle, like a southern right whale.
  final half = Path()
    ..moveTo(0, -13.4)
    ..cubicTo(3, -16.4, 9, -15.6, 14, -17.6)
    ..cubicTo(18.4, -19.4, 21, -22, 23.6, -22.6)
    ..cubicTo(24, -15.4, 17.4, -6.4, 9, -3.6)
    ..cubicTo(5.6, -2.4, 4.4, 2, 6.4, 24)
    ..lineTo(0, 24)
    ..close();
  final tail = Path()
    ..addPath(half, Offset.zero)
    ..addPath(
      half.transform(Matrix4.diagonal3Values(-1, 1, 1).storage),
      Offset.zero,
    );
  p.at(x, 55, 1.95, () {
    const skin = Color(0xFF22385A);
    p
      ..cut(tail, skin, lift: .8)
      ..light(
        tail,
        Path()
          ..moveTo(-24, -24)
          ..lineTo(0, -14)
          ..lineTo(0, -9.4)
          ..quadraticBezierTo(-12, -10, -24, -19)
          ..close(),
        .16,
      )
      ..light(tail, box(-5, -6, -1.8, 24), .07);
    for (final (x, y, r) in const [
      (-7.0, 9.0, 1.1),
      (8.0, 6.0, .9),
      (-9.0, 4.0, .8),
      (6.4, 12.0, .7),
    ]) {
      p.lay(oval(x, y, r, r * 1.3), _cream);
    }
  });
  p
    ..area(wave(84, 31, 4, 12), water[2])
    ..rule(
      Path()..addArc(
        Rect.fromCenter(center: Offset(x, 83), width: 54, height: 9),
        .2,
        2.7,
      ),
      Colors.white.withValues(alpha: .55),
      1.6,
    )
    ..area(wave(95, 37, 4.4, 27), water[3])
    ..frontOf(water[3]);
}

/// A dig: the ground in steps, strings that say where, and what came to light.
void paintDigSite(ScenePaper p) {
  _openSky(p, 50, sunAt: 15);
  _mountain(p, 50, size: .8);
  p
    ..area(_hill(p, 49, 4, p.crop), p.land(_far))
    ..area(_hill(p, 56, -3, p.crop + .4), p.land(_green));
  _pines(p, 58);
  final earth = p.own(mixed(const Color(0xFFB9774E), p.ground, .12));
  final x = p.lead;
  Path step(double y, double half, double slant) => corners([
    -4, y, x - half, y, x - half + slant, 106, //
    -4, 106,
  ]);
  Path other(double y, double half, double slant) => corners([
    p.wide + 4, y, x + half, y, x + half - slant, 106, //
    p.wide + 4, 106,
  ]);
  // The back wall of the pit, with its layers, and the floor.
  p
    ..fill(-2, 59, p.wide + 2, 104, mixed(earth, Colors.black, .30))
    ..fill(-2, 66, p.wide + 2, 71, mixed(earth, Colors.black, .22))
    ..fill(-2, 75, p.wide + 2, 82, mixed(earth, Colors.black, .38))
    ..fill(-2, 84, p.wide + 2, 104, mixed(earth, Colors.black, .12));
  for (final side in [step(59, 62, 9), other(59, 58, 9)]) {
    p.area(side, earth);
  }
  p
    ..area(step(74, 76, 6), mixed(earth, Colors.black, .10))
    ..area(other(74, 72, 6), mixed(earth, Colors.black, .10))
    ..fill(-2, 57.4, x - 62, 60, p.land(const Color(0xFF6E9A72)))
    ..fill(x + 58, 57.4, p.wide + 2, 60, p.land(const Color(0xFF6E9A72)));
  final some = p.random(21);
  for (var i = 0; i < p.wide / 9; i++) {
    final at = some.nextDouble() * p.wide, y = 63 + some.nextDouble() * 34;
    p.lay(oval(at, y, 1.8 + some.nextDouble(), 1.2), _straw);
  }
  // Pegs and a string around the pit.
  final string = Path();
  double? before;
  for (var at = 8.0; at < p.wide + 6; at += 32) {
    if (before != null) {
      string
        ..moveTo(before, 50)
        ..quadraticBezierTo((before + at) / 2, 52, at, 50);
    }
    before = at;
  }
  p.line(string, _cream, .9);
  for (var at = 8.0; at < p.wide; at += 32) {
    p.cut(box(at - 1.2, 47, at + 1.2, 61, .4), _woodLight, lift: .4);
  }
  p
    ..at(x - 6 * p.sense, 96, 1, () => _pot(p))
    ..at(x + 37 * p.sense, 96, 1, () => _trowel(p));
  if (!p.narrow) p.at(p.from(58, 0), 96, 1, () => _sieve(p));
  p.frontOf(earth);
}

const _woodLight = ScenePaper.woodLight, _wood = ScenePaper.wood;

/// Half in the ground still.
void _pot(ScenePaper p) {
  p.shadow(-20, 24, 0, 16);
  p.turned(0, -26, -9 * p.sense, () {
    final pot = Path()
      ..moveTo(-13, -30)
      ..lineTo(13, -30)
      ..cubicTo(11, -23, 14, -21, 18, -17)
      ..cubicTo(33, -3, 26, 28, 0, 29)
      ..cubicTo(-26, 28, -33, -3, -18, -17)
      ..cubicTo(-14, -21, -11, -23, -13, -30)
      ..close();
    p
      ..cut(pot, _gold, lift: 1.6)
      ..within(pot, () {
        p
          ..lay(box(-34, -10, 34, 5), _cream)
          ..line(
            way([
              for (var i = 0; i < 11; i++) ...[
                -34.0 + i * 6.8,
                i.isEven ? 2.0 : -7.0,
              ],
            ]),
            _navy,
            2.4,
          )
          ..lay(box(-34, 10, 34, 13), _coral)
          ..area(box(12, -32, 36, 32), ScenePaper.shadeOf(.12));
      })
      ..line(way([-14, -27, -10, -18, -13, -13, -8, -6]), _amber, 1.2)
      ..cut(box(-16, -35, 16, -29, 2.4), _gold, lift: .6);
  });
  p.lay(
    Path()
      ..moveTo(-36, 4)
      ..quadraticBezierTo(-26, -9, -8, -7)
      ..quadraticBezierTo(12, -4, 26, -9)
      ..quadraticBezierTo(34, -6, 38, 4)
      ..close(),
    const Color(0xFF9A6240),
  );
}

/// Its point is in the ground.
void _trowel(ScenePaper p) => p
  ..foot(0, 1, 12, 3)
  ..turned(0, 0, 16 * p.sense, () {
    final blade = corners([-10, -30, 10, -30, 0, 3]);
    p
      ..cut(box(-3.4, -60, 3.4, -40, 3), _coral, lift: .8)
      ..line(way([0, -40, 0, -30]), _linen, 2.8)
      ..cut(blade, _cream, lift: .8)
      ..shade(blade, corners([0, -30, 10, -30, 0, 3]), .12);
  });

void _sieve(ScenePaper p) {
  p.shadow(-24, 24, 0, 14);
  for (final x in const [-21.0, 18.0]) {
    p.cut(box(x, -22, x + 3, 1, .4), _wood, lift: .5);
  }
  p
    ..cut(box(-26, -30, 26, -20, 1), _woodLight, lift: .8)
    ..lay(
      Path()
        ..moveTo(-18, -30)
        ..quadraticBezierTo(-4, -40, 12, -30)
        ..close(),
      const Color(0xFF9A6240),
    );
}

/// A hill at night, whatever the time is: stars, a dome, a telescope.
void paintNightHill(ScenePaper p) {
  final deep = mixed(p.ground, const Color(0xFF0E1130), .74);
  p
    ..fill(-2, -p.above - 2, p.wide + 2, 2, p.lit)
    ..slope(
      Rect.fromLTRB(-2, 0, p.wide + 2, 76),
      [
        p.lit,
        mixed(p.ground, const Color(0xFF14163A), .52),
        deep,
        mixed(p.ground, const Color(0xFFFFB98A), .44),
      ],
      const [0, .2, .62, 1],
    );
  final some = p.random(23), faint = Path(), bright = Path();
  for (var i = 0; i < p.wide / 2.6; i++) {
    final at = Offset(
      some.nextDouble() * p.wide,
      9 + math.pow(some.nextDouble(), 1.3) * 50,
    );
    (i % 5 == 0 ? bright : faint).addOval(
      Rect.fromCircle(center: at, radius: i % 5 == 0 ? .9 : .5),
    );
  }
  p
    ..area(faint, Colors.white.withValues(alpha: .6))
    ..area(bright, const Color(0xFFFFF1CC));
  _mountain(p, 72);
  final ground = mixed(p.ground, const Color(0xFF101A2C), .66);
  p.area(_hill(p, 71, 4, p.crop), mixed(ground, p.ground, .2));
  final dome = p.from(p.narrow ? 26 : 56, 0), size = p.narrow ? .8 : 1.1;
  p.at(dome, 74, size, () {
    final roof = Path()
      ..moveTo(-15, -12)
      ..arcToPoint(const Offset(15, -12), radius: const Radius.circular(15))
      ..close();
    p
      ..cut(box(-14, -13, 14, 2), _linen)
      ..shade(box(-14, -13, 14, 2), box(4, -13, 16, 3), .2)
      ..cut(roof, _cream)
      ..shade(roof, box(4, -30, 16, -10), .16)
      ..within(roof, () => p.fill(-2.6, -30, 2.6, -13, const Color(0xFF1B2440)))
      ..area(box(-2.4, -8, 2.4, 2), const Color(0xFFFFD48A));
  });
  p.area(_hill(p, 88, 5, p.crop + .5), ground);
  p.at(p.lead, 96, 1, () {
    p.foot(0, -2, 60, 7);
    // It looks up, away from the light of the town.
    p.at(0, 0, 1, () {
      if (p.flip) p.canvas.scale(-1, 1);
      _telescope(p);
    });
  });
  p.frontOf(ground);
}

void _telescope(ScenePaper p) {
  for (final (foot, color) in const [
    (-22.0, _cream),
    (24.0, _cream),
    (1.0, _linen),
  ]) {
    p.strip(way([0, -36, foot, 0]), color, 4.4, lift: .8);
  }
  p.cut(box(-6, -44, 6, -31, 2.6), _navy, lift: .8);
  p.turned(0, -47, -33, () {
    final tube = box(-30, -7.6, 28, 7.6, 1.4),
        hood = box(24, -10.4, 47, 10.4, 1.8);
    p
      ..cut(box(-42, -3.6, -26, 3.6, 1), _navy, lift: .8)
      ..cut(box(-46, -5.4, -40, 5.4, 1.4), _navy, lift: .8)
      ..cut(tube, _cream, lift: 1.4)
      ..shade(tube, box(-30, 2.6, 28, 9), .12)
      ..lay(box(-30, -7.6, -24, 7.6), _gold)
      ..lay(box(-4, -7.6, 2, 7.6), _gold)
      ..cut(hood, _gold, lift: 1.1)
      ..shade(hood, box(24, 4, 47, 11), .14)
      // The small one, to find the way.
      ..cut(box(-18, -15.4, 6, -10.4, 1.4), _navy, lift: .8);
  });
}

// --- Engineering ------------------------------------------------------------

/// The line comes from far and goes on past us.
void paintPowerLine(ScenePaper p) {
  _openSky(p, 62);
  _mountain(p, 64);
  p
    ..area(_hill(p, 62, 5, p.crop), p.land(_far))
    ..area(_hill(p, 72, -4, p.crop + .3), p.land(_green));
  final x = p.lead;
  // Where the wires hang on a tower of that size: two arms on each side.
  List<Offset> ends(double x, double foot, double size) => [
    for (final (y, half) in _arms)
      for (final side in const [-1.0, 1.0])
        Offset(x + side * half * size, foot + (y + 6) * size),
  ];
  final towers = <(double, double, double)>[
    (x, 95, 1),
    (x - 74 * p.sense, 79, .52),
    (x - 124 * p.sense, 71, .3),
    (x - 160 * p.sense, 67, .18),
  ];
  final wires = Path();
  void hang(Offset a, Offset b, double sag) => wires
    ..moveTo(a.dx, a.dy)
    ..quadraticBezierTo((a.dx + b.dx) / 2, (a.dy + b.dy) / 2 + sag, b.dx, b.dy);
  for (var i = 0; i < 4; i++) {
    for (var t = 0; t < 3; t++) {
      final (ax, af, size) = towers[t];
      final (bx, bf, small) = towers[t + 1];
      hang(ends(ax, af, size)[i], ends(bx, bf, small)[i], 9 * size);
    }
    final from = ends(x, 95, 1)[i];
    hang(from, Offset(p.flip ? -30 : p.wide + 30, from.dy - 14), 10);
  }
  for (final (x, foot, size) in towers.reversed.take(3)) {
    p.at(x, foot, size, () => _pylon(p, far: true));
  }
  p.rule(wires, p.dark ? const Color(0xFFE9C48A) : const Color(0xFF26364C), .9);
  p.area(_hill(p, 88, 4, p.crop + .5), p.land(_deep));
  p
    ..at(x, 95, 1, () => _pylon(p))
    ..at(p.narrow ? p.from(20, 0) : p.from(46, 0), 98, .9, () => _aloe(p))
    ..frontOf(p.land(_deep));
}

const _arms = [(-76.0, 24.0), (-60.0, 31.0)];

void _pylon(ScenePaper p, {bool far = false}) {
  final color = far ? mixed(_linen, p.ground, .3) : _cream;
  if (!far) p.shadow(-18, 20, 0, 18);
  final bars = Path();
  for (final (top, a, bottom, b) in const [
    (-76.0, 3.0, -60.0, 5.4),
    (-60.0, 5.4, -42.0, 9.4),
    (-42.0, 9.4, -22.0, 13.6),
    (-22.0, 13.6, 0.0, 18.0),
  ]) {
    bars
      ..moveTo(-a, top)
      ..lineTo(b, bottom)
      ..moveTo(a, top)
      ..lineTo(-b, bottom);
    if (bottom < 0) {
      bars
        ..moveTo(-b, bottom)
        ..lineTo(b, bottom);
    }
  }
  p
    ..line(bars, far ? color : _linen, 1.8)
    ..strip(
      Path()
        ..moveTo(-18, 0)
        ..lineTo(-5.4, -60)
        ..lineTo(0, -92)
        ..lineTo(5.4, -60)
        ..lineTo(18, 0),
      color,
      3.4,
      lift: far ? 0 : .9,
    );
  for (final (y, half) in _arms) {
    p.cut(
      corners([-half, y, 0, y - 6, half, y, 0, y + 1.6]),
      color,
      lift: far ? 0 : .9,
    );
    for (final side in const [-1.0, 1.0]) {
      p
        ..line(
          way([side * (half - .6), y, side * (half - .6), y + 5]),
          far ? color : _navy,
          3,
          round: false,
        )
        ..dot(side * (half - .6), y + 6, 1.6, far ? color : _gold);
    }
  }
}

/// Towers, pipes and a round tank, with the pipes going on.
void paintPlantSite(ScenePaper p) {
  _openSky(p, 62);
  _mountain(p, 64);
  p
    ..area(_hill(p, 63, 4, p.crop), p.land(_far))
    ..area(_hill(p, 74, -3, p.crop + .3), p.land(_green));
  final floor = p.own(mixed(const Color(0xFFCDBFA9), p.ground, .12));
  p
    ..fill(-2, 82, p.wide + 2, 104, floor)
    ..fill(-2, 82, p.wide + 2, 83.4, ScenePaper.shadeOf(.18));
  // What stands behind is paler, as if through air.
  final pale = mixed(_linen, p.ground, .22);
  void tank(double x, double half, double high) {
    final body = box(x - half, 84 - high, x + half, 84, 2);
    p
      ..cut(body, pale, lift: .6)
      ..shade(body, box(x + half * .3, 0, x + half, 90), .12)
      ..lay(
        Path()
          ..moveTo(x - half, 85 - high)
          ..quadraticBezierTo(x, 76 - high, x + half, 85 - high)
          ..close(),
        _cream,
      )
      ..line(
        way([x - half, 84 - high * .5, x + half, 84 - high * .5]),
        _coral,
        2,
        round: false,
      );
  }

  if (p.narrow) {
    tank(p.from(24, 0), 17, 26);
  } else {
    tank(p.from(34, 0), 20, 30);
    tank(p.from(84, 0), 20, 24);
    for (var at = 300.0; at < p.wide - 20; at += 56) {
      tank(p.from(at, 0), 22, 28);
    }
  }
  // A bridge of pipes from one side to the other.
  for (var x = p.from(8, 0); x > -4 && x < p.wide + 4; x += 44 * p.sense) {
    p.cut(box(x - 1.4, 64, x + 1.4, 88, .4), _slate, lift: .5);
  }
  p
    ..cut(box(-6, 66.4, p.wide + 6, 70, 1.6), _gold, lift: .8)
    ..cut(box(-6, 61, p.wide + 6, 64.6, 1.6), _mint, lift: .8);
  p.at(p.lead, 95, 1, () {
    p
      ..shadow(-34, 40, 0, 18)
      ..at(-30 * 1.68, -52 * 1.68, 1.68, () => paintPlant(p));
  });
  if (!p.narrow) p.at(p.from(58, 0), 97, 1, () => _barrels(p));
  p.frontOf(floor);
}

void _barrels(ScenePaper p) {
  p.shadow(-20, 24, 0, 14);
  for (final (x, color) in const [(-12.0, _coral), (10.0, _sky)]) {
    final body = box(x - 9.6, -26, x + 9.6, 0, 2);
    p
      ..cut(body, color)
      ..shade(body, box(x + 3, -27, x + 10, 1), .14)
      ..line(way([x - 9, -17.6, x + 9, -17.6]), _navy, 1.2, round: false)
      ..line(way([x - 9, -8.6, x + 9, -8.6]), _navy, 1.2, round: false)
      ..lay(oval(x, -26, 9.6, 2.4), mixed(color, Colors.white, .3));
  }
}

/// A house goes up.
void paintBuildingSite(ScenePaper p) {
  _openSky(p, 62);
  _mountain(p, 64);
  p
    ..area(_hill(p, 63, 5, p.crop), p.land(_far))
    ..area(_hill(p, 73, -3, p.crop + .3), p.land(_green));
  // Houses that are finished.
  final some = p.random(25);
  const paints = [_linen, Color(0xFFE9A98B), Color(0xFFB9D0C3), _straw];
  for (
    var x = p.narrow ? -10.0 : -6.0;
    x < p.wide;
    x += 40 + some.nextInt(16)
  ) {
    final high = 14.0 + some.nextInt(3) * 5, wide = 24.0 + some.nextInt(3) * 4;
    final front = box(x, 84 - high, x + wide, 86);
    p
      ..lay(front, mixed(paints[some.nextInt(4)], p.ground, .2))
      ..shade(front, box(x + wide - 5, 0, x + wide, 90), .12)
      ..cut(
        corners([
          x - 2, 85 - high, x + wide / 2, 76 - high, x + wide + 2, 85 - high, //
        ]),
        const Color(0xFFB5583F),
        lift: .4,
      );
    for (var at = x + 4; at < x + wide - 6; at += 8) {
      p.area(
        box(at, 89 - high, at + 4.4, 95 - high),
        p.dark ? const Color(0xFFFFD48A) : const Color(0xFF6F93AE),
      );
    }
  }
  final earth = p.own(mixed(const Color(0xFFC49468), p.ground, .12));
  p
    ..area(_hill(p, 83, 1.4, p.crop + .2), earth)
    ..area(_hill(p, 96, 1.2, p.crop + .7), mixed(earth, Colors.black, .12));
  p.at(p.lead, 95, 1, () {
    p
      ..shadow(8, 44, 0, 14)
      ..at(-30 * 1.72, -53 * 1.72, 1.72, () => paintCrane(p));
  });
  final x = p.from(p.narrow ? 19 : 50, 0);
  p.at(x, 97, 1, () => _bricks(p));
  if (!p.narrow) p.at(p.from(96, 0), 96, 1, () => _cone(p));
  p.frontOf(mixed(earth, Colors.black, .12));
}

void _bricks(ScenePaper p) {
  p.shadow(-14, 16, 0, 12);
  for (var row = 0; row < 4; row++) {
    for (var i = 0; i < 3 - row ~/ 3; i++) {
      final x = -15.0 + i * 10 + (row.isOdd ? 2.4 : 0) + row ~/ 3 * 3;
      p.cut(
        box(x, -5.4 - row * 5.6, x + 9.4, -row * 5.6, .5),
        (row + i).isEven ? const Color(0xFFC4623F) : _coral,
        lift: .4,
      );
    }
  }
}

void _cone(ScenePaper p) {
  final cone = corners([-2, -24, 2, -24, 8.4, -2, -8.4, -2]);
  p
    ..foot(1, 0, 26, 3)
    ..cut(box(-11.4, -3, 11.4, 0, .8), const Color(0xFFE2603F))
    ..cut(cone, const Color(0xFFE2603F))
    ..within(cone, () => p.lay(box(-12, -14, 12, -8), _cream))
    ..shade(cone, corners([.6, -25, 9, -25, 10, 0, 2.4, 0]), .12);
}
