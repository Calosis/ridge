import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../scene_light.dart';
import 'subject_paper.dart';

const _cream = SubjectPaper.cream, _linen = SubjectPaper.linen;
const _navy = SubjectPaper.navy, _slate = SubjectPaper.slate;
const _gold = SubjectPaper.gold;
const _coral = SubjectPaper.coral, _sky = SubjectPaper.sky;
const _straw = SubjectPaper.straw;

/// Astronomy: a telescope under a clear sky.
void paintTelescope(SubjectPaper p) {
  p.wall();
  p.lay(
    Path()
      ..moveTo(-1, 50)
      ..quadraticBezierTo(24, 43, 61, 49)
      ..lineTo(61, 61)
      ..lineTo(-1, 61)
      ..close(),
    mixed(p.ground, Colors.black, .34),
  );
  for (final (x, y, r) in const [
    (8.0, 9.0, 1.2),
    (19.0, 15.4, .8),
    (28.6, 6.4, 1.0),
    (12.0, 22.0, .8),
    (50.0, 33.0, 1.0),
    (55.0, 44.0, .7),
    (37.4, 9.0, .7),
  ]) {
    p.dot(x, y, r, _cream);
  }
  p
    ..foot(29, 54, 34, 3)
    ..strip(corners([28, 34, 16.4, 54], close: false), _cream, 2.6, lift: .6)
    ..strip(corners([28, 34, 41, 54], close: false), _cream, 2.6, lift: .6)
    ..strip(corners([28, 34, 28.6, 55], close: false), _linen, 2.6, lift: .6)
    ..cut(box(24.6, 29.6, 31.4, 37, 1.6), _navy, lift: .6);
  p.turned(28, 29, -33, () {
    final tube = box(-16, -4.2, 16, 4.2, .8), hood = box(14, -5.8, 27, 5.8, 1);
    p
      ..cut(box(-24, -2, -14, 2, .6), _navy, lift: .6)
      ..cut(box(-26, -3, -22.6, 3, .8), _navy, lift: .6)
      ..cut(tube, _cream)
      ..shade(tube, box(-16, 1.4, 16, 5), .12)
      ..lay(box(-16, -4.2, -12.6, 4.2), _gold)
      ..lay(box(-2.4, -4.2, 1, 4.2), _gold)
      ..cut(hood, _gold, lift: .7)
      ..shade(hood, box(14, 2, 27, 6), .14)
      // The small one, to find the way.
      ..cut(box(-10, -8.6, 3, -5.8, .8), _navy, lift: .5);
  });
}

/// The coasts, as longitude and latitude, for a globe that shows Africa.
const _africa = [
  -6.0, 35.8, 3.0, 36.8, 10.0, 37.2, 11.0, 33.6, 19.0, 30.3, 20.0, 32.6, //
  25.0, 31.6, 32.5, 31.2, 35.5, 24.0, 37.3, 21.0, 39.5, 15.6, 43.0, 11.7,
  51.3, 11.8, 47.5, 4.5, 42.0, -1.0, 39.3, -5.0, 40.6, -10.7, 40.7, -15.0,
  34.9, -19.8, 35.5, -24.0, 32.6, -26.0, 31.0, -29.9, 25.6, -34.0,
  20.0, -34.8, 18.4, -34.0, 17.0, -29.5, 15.1, -26.6, 14.5, -23.0,
  12.1, -17.0, 13.6, -12.0, 13.2, -8.8, 11.8, -4.8, 9.0, -1.0, 9.7, 4.0,
  6.0, 4.3, 3.4, 6.4, -4.0, 5.2, -7.7, 4.4, -13.2, 8.8, -17.3, 14.7,
  -16.2, 19.4, -17.0, 21.0, -13.0, 27.7, -9.7, 30.4, -7.6, 33.6,
];
const _madagascar = [
  49.3, -12.0, 50.4, -15.6, 47.0, -25.0, 44.2, -25.0, 43.5, -21.6, //
  44.6, -16.2,
];
const _europeAndAsia = [
  -9.0, 37.0, -9.4, 43.0, -1.6, 43.5, -1.2, 46.0, -4.6, 48.4, 2.0, 51.0, //
  8.0, 54.0, 8.6, 57.0, 6.0, 60.0, 14.0, 67.0, 30.0, 70.0, 60.0, 68.0,
  90.0, 60.0, 90.0, 22.0, 80.4, 15.6, 77.5, 8.2, 72.8, 19.0, 67.0, 25.0,
  57.0, 26.8, 51.0, 28.0, 48.4, 30.0, 51.6, 25.0, 56.2, 26.0, 59.8, 22.4,
  52.0, 16.4, 45.0, 12.8, 42.8, 14.6, 39.0, 21.0, 35.0, 28.0, 34.8, 32.0,
  36.0, 36.6, 30.6, 36.6, 27.0, 37.6, 26.4, 40.4, 23.0, 37.0, 19.4, 41.0,
  13.6, 45.4, 18.0, 40.4, 15.8, 38.2, 10.2, 43.8, 3.4, 43.3, -.2, 39.0,
  -2.4, 36.8,
];

/// Geography: a globe on its stand.
void paintGlobe(SubjectPaper p) {
  p
    ..wall(table: 46)
    ..foot(31, 54, 30, 4);
  const at = Offset(30, 26), r = 18.4;
  // The axis leans as the earth's does.
  const lean = 23.4;
  p
    ..cut(corners([28, 44, 32, 44, 33, 52, 27, 52]), _gold, lift: .6)
    ..cut(box(18, 51, 42, 54.4, 1.7), _gold, lift: .8);
  p.canvas.drawArc(
    Rect.fromCircle(center: at, radius: r + 3.2),
    (lean - 90 - 7) * math.pi / 180,
    194 * math.pi / 180,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = p.own(_gold),
  );
  p.turned(at.dx, at.dy, lean, () {
    p.line(corners([0, -r - 3, 0, r + 3], close: false), _gold, 2.4);
  });
  final ball = oval(at.dx, at.dy, r);
  p
    ..cut(ball, _sky, lift: .8)
    ..canvas.save()
    ..canvas.clipPath(ball)
    ..canvas.translate(at.dx, at.dy)
    ..canvas.rotate(lean * math.pi / 180);
  const eastwards = 22 * math.pi / 180, upwards = 2 * math.pi / 180;
  Path land(List<double> coast) {
    final points = <Offset>[];
    for (var i = 0; i < coast.length; i += 2) {
      final long = coast[i] * math.pi / 180 - eastwards;
      final lat = coast[i + 1] * math.pi / 180;
      points.add(
        Offset(
              math.cos(lat) * math.sin(long),
              -(math.cos(upwards) * math.sin(lat) -
                  math.sin(upwards) * math.cos(lat) * math.cos(long)),
            ) *
            r,
      );
    }
    return Path()..addPolygon(points, true);
  }

  for (final coast in const [_europeAndAsia, _africa, _madagascar]) {
    p
      ..lay(land(coast), _cream)
      ..line(land(coast), _cream, .5);
  }
  p.canvas.restore();
  p.shade(
    ball,
    Path.combine(
      PathOperation.difference,
      ball,
      oval(at.dx - 4.6, at.dy - 5, r + 1),
    ),
    .16,
  );
}

/// Geology: layers that were folded, and a hammer to look inside.
void paintLayers(SubjectPaper p) {
  p.wall();
  double fold(double x, double depth) =>
      33 +
      depth -
      6.4 * math.sin((x - 4) / 60 * 2 * math.pi) * (1 - depth / 60) +
      x * .06;
  // None is cream: at the edge it would run into a white card.
  for (final (i, color) in const [
    _gold,
    _coral,
    _linen,
    _slate,
    SubjectPaper.amber,
    _linen,
  ].indexed) {
    final layer = Path()..moveTo(-3, 64);
    for (var x = -3.0; x <= 63; x += 1.5) {
      layer.lineTo(x, fold(x, i * 5.4));
    }
    layer
      ..lineTo(63, 64)
      ..close();
    p.lay(layer, color);
  }
  p.turned(31, 20, -28, () {
    final handle = box(-2.3, -8, 2.3, 21, 1.6);
    p
      ..cut(handle, _gold, lift: 1)
      ..lay(box(-2.3, 7, 2.3, 21, 1.6), _navy)
      ..cut(
        // Square at one end, a pick at the other.
        Path()
          ..moveTo(-12, -12.6)
          ..lineTo(-6.4, -12.6)
          ..lineTo(-4, -11.4)
          ..lineTo(4, -11.4)
          ..quadraticBezierTo(12, -11.4, 17.4, -5.6)
          ..quadraticBezierTo(10, -7.4, 4, -5.6)
          ..lineTo(-4, -5.6)
          ..lineTo(-6.4, -4.6)
          ..lineTo(-12, -4.6)
          ..close(),
        _cream,
        lift: 1,
      )
      ..shade(box(-12, -12.6, -6.4, -4.6), box(-12, -7, -6, -4), .12);
  });
}

/// The sea: a whale goes down in front of the evening sun.
void paintWhale(SubjectPaper p) {
  p
    ..wall()
    ..lay(oval(30, 25, 17.4), _gold);
  // Smooth edges and a notch in the middle, like a southern right whale.
  final half = Path()
    ..moveTo(0, -13.4)
    ..cubicTo(3, -16.4, 9, -15.6, 14, -17.6)
    ..cubicTo(18.4, -19.4, 21, -22, 23.6, -22.6)
    ..cubicTo(24, -15.4, 17.4, -6.4, 9, -3.6)
    ..cubicTo(5.6, -2.4, 4.4, 2, 5.4, 16)
    ..lineTo(0, 16)
    ..close();
  final tail = Path()
    ..addPath(half, const Offset(30, 32))
    ..addPath(
      half.transform(Matrix4.diagonal3Values(-1, 1, 1).storage),
      const Offset(30, 32),
    );
  p
    ..cut(tail, _navy, lift: .8)
    ..light(
      tail,
      Path()
        ..moveTo(6, 8)
        ..lineTo(30, 18)
        ..lineTo(30, 21.6)
        ..quadraticBezierTo(18, 21, 6, 13)
        ..close(),
      .16,
    );
  Path wave(double y, double shift, double high) {
    final path = Path()..moveTo(-16 + shift, y);
    for (var x = -16 + shift; x < 64; x += 12) {
      path
        ..quadraticBezierTo(x + 3, y - high, x + 6, y)
        ..quadraticBezierTo(x + 9, y + high, x + 12, y);
    }
    return path
      ..lineTo(76, 64)
      ..lineTo(-16, 64)
      ..close();
  }

  p
    ..lay(wave(43, 0, 3.4), const Color(0xFF5B97C6))
    ..lay(wave(48.4, 5, 3.4), _sky)
    ..lay(wave(54, 0, 3), mixed(p.ground, Colors.black, .26));
}

/// Archaeology: a pot between the layers of the ground, and a trowel.
void paintDig(SubjectPaper p) {
  p.wall();
  for (final (y, shade) in const [(21.0, .16), (33.0, .28), (46.0, .42)]) {
    p.canvas.drawPath(
      Path()
        ..moveTo(-1, y)
        ..cubicTo(14, y - 2.4, 26, y + 2.6, 40, y)
        ..quadraticBezierTo(52, y - 2, 61, y + .6)
        ..lineTo(61, 61)
        ..lineTo(-1, 61)
        ..close(),
      Paint()..color = mixed(p.ground, Colors.black, shade),
    );
  }
  for (final (x, y, r) in const [
    (51.0, 28.0, 1.7),
    (6.4, 40.0, 1.8),
    (50.0, 54.0, 2.0),
    (38.6, 40.4, 1.1),
    (13.0, 55.6, 1.3),
  ]) {
    p.lay(oval(x, y, r * 1.5, r), _straw);
  }
  p.turned(22, 38, -12, () {
    final pot = Path()
      ..moveTo(-6.4, -13)
      ..lineTo(6.4, -13)
      ..cubicTo(5.6, -9.6, 7, -8.6, 9, -6.6)
      ..cubicTo(15.6, 0, 12.6, 13, 0, 13.4)
      ..cubicTo(-12.6, 13, -15.6, 0, -9, -6.6)
      ..cubicTo(-7, -8.6, -5.6, -9.6, -6.4, -13)
      ..close();
    p
      ..cut(pot, _gold)
      ..canvas.save()
      ..canvas.clipPath(pot);
    p
      ..lay(box(-16, -3.4, 16, 3.4), _cream)
      ..line(
        corners([
          for (var i = 0; i < 9; i++) ...[-16.0 + i * 4, i.isEven ? 2.0 : -2.0],
        ], close: false),
        _navy,
        1.5,
      )
      ..shade(pot, box(5.4, -14, 17, 15), .12)
      ..canvas.restore();
    p.cut(box(-7.8, -15.4, 7.8, -12.6, 1.4), _gold, lift: .4);
  });
  p.turned(43, 22, 32, () {
    p
      ..cut(box(-2.2, -20, 2.2, -8, 2), _coral, lift: .8)
      ..line(corners([0, -8, 0, -3], close: false), _linen, 1.9)
      ..cut(corners([-6.4, -2.6, 6.4, -2.6, 0, 16]), _cream, lift: .8)
      ..shade(
        corners([-6.4, -2.6, 6.4, -2.6, 0, 16]),
        corners([0, -2.6, 6.4, -2.6, 0, 16]),
        .12,
      );
  });
}
