import 'package:material_ui/material_ui.dart';

import '../mountain_relief.dart';
import 'icon_paper.dart';

// Where something is, what shows the way, and how to get there.

const _cream = IconPaper.cream, _linen = IconPaper.linen;
const _navy = IconPaper.navy, _slate = IconPaper.slate;
const _gold = IconPaper.gold, _coral = IconPaper.coral;
const _leaf = IconPaper.leaf;

/// A pin whose point is at [x], [y].
Path _pin(double x, double y, double s) => Path()
  ..moveTo(x, y)
  ..cubicTo(
    x - 11 * s,
    y - 13 * s,
    x - 14 * s,
    y - 18 * s,
    x - 14 * s,
    y - 25 * s,
  )
  ..arcToPoint(Offset(x + 14 * s, y - 25 * s), radius: Radius.circular(14 * s))
  ..cubicTo(x + 14 * s, y - 18 * s, x + 11 * s, y - 13 * s, x, y)
  ..close();

void paintPin(IconPaper p) {
  final map = corners([
    6, 41, 20, 36, 40, 41, 54, 36, 54, 49, 40, 54, 20, 49, 6, 54, //
  ]);
  final pin = _pin(30, 47, 1.02);
  p
    ..cut(map, _cream)
    ..shade(map, corners([20, 36, 40, 41, 40, 54, 20, 49]), .1)
    ..cut(pin, p.main)
    ..shade(pin, without(pin, oval(26.4, 19, 15, 26)))
    ..lay(oval(30, 21.6, 5.8), _cream);
}

void paintMap(IconPaper p) {
  final sheet = corners([
    6, 15, 22, 10, 38, 15, 54, 10, 54, 46, 38, 51, 22, 46, 6, 51, //
  ]);
  p
    ..cut(sheet, _cream)
    ..lay(both(sheet, corners([6, 10, 27, 10, 18, 24, 6, 29])), p.rule)
    ..lay(both(sheet, corners([38, 52, 42, 38, 54, 33, 54, 52])), p.rule)
    ..shade(sheet, corners([22, 10, 38, 15, 38, 51, 22, 46]), .1)
    ..line(
      Path()
        ..moveTo(12, 42)
        ..cubicTo(18, 30, 26, 44, 33, 34)
        ..quadraticBezierTo(36, 29, 41, 30),
      p.ink,
      4.6,
    )
    ..cut(_pin(42, 31, .62), _coral, lift: .5)
    ..lay(oval(42, 15.6, 3.2), _cream);
}

void paintRoute(IconPaper p) {
  final road = Path()
    ..moveTo(14, 48)
    ..cubicTo(44, 52, 48, 38, 30, 33)
    ..cubicTo(12, 28, 14, 14, 30, 14);
  p.strip(road, p.main, 10);
  for (final metric in road.computeMetrics()) {
    for (var at = 9.0; at < metric.length - 6; at += 9.4) {
      p.line(metric.extractPath(at, at + 3.6), p.onMain, 2);
    }
  }
  p
    ..cut(oval(13, 47, 6.6), _cream, lift: .6)
    ..lay(oval(13, 47, 2.8), p.ink)
    ..cut(_pin(43, 30, .64), _coral, lift: .7)
    ..lay(oval(43, 14, 3.4), _cream);
}

void paintSignpost(IconPaper p) {
  final right = corners([13, 12, 43, 12, 52, 19.6, 43, 27.2, 13, 27.2]);
  final left = corners([47, 30.4, 18, 30.4, 9, 38, 18, 45.6, 47, 45.6]);
  p
    ..cut(box(27.4, 6, 32.6, 55, 2), p.stand)
    ..cut(right, p.main)
    ..lowerSide(right, 19.6, .1)
    ..words(20, 19.6, const [16], color: p.onMain, wide: 3.4)
    ..cut(left, _cream)
    ..words(24, 38, const [15], color: p.ink, wide: 3.4);
}

void paintCompass(IconPaper p) {
  p
    ..ball(30, 30, 23, p.main)
    ..lay(oval(30, 30, 17.4), _cream);
  for (var i = 0; i < 4; i++) {
    p.turned(30, 30, i * 90, () => p.line(way([0, -14, 0, -12]), p.ink, 2.8));
  }
  p.turned(30, 30, 38, () {
    p
      ..cut(corners([0, -14, 5, 0, -5, 0]), _coral, lift: .4)
      ..cut(corners([0, 14, 5, 0, -5, 0]), _navy, lift: .4)
      ..shade(corners([0, -14, 5, 0, 0, 0]), box(0, -20, 10, 20), .16)
      ..dot(0, 0, 2.2, _cream);
  });
}

void paintHouse(IconPaper p) {
  final wall = corners([12, 28, 30, 13, 48, 28, 48, 52, 12, 52]);
  final roof = corners([30, 7, 55, 29, 50.4, 34, 30, 16, 9.6, 34, 5, 29]);
  p
    ..lay(box(40.6, 9, 46.4, 24), p.stand)
    ..cut(wall, _cream)
    ..rightSide(wall, 38, .07)
    ..lay(joined(box(24.4, 39, 35.6, 52), oval(30, 39.4, 5.6)), p.ink)
    ..cut(roof, p.main, lift: .8)
    ..rightSide(roof, 30, .12)
    ..lay(oval(30, 25.8, 3.8), _gold);
}

void paintBank(IconPaper p) {
  p
    ..cut(box(12, 24, 48, 47), p.deep)
    ..cut(corners([5, 24, 30, 7, 55, 24]), p.main, lift: .8)
    ..shade(corners([30, 7, 55, 24, 30, 24]), box(30, 0, 60, 30), .1)
    ..dot(30, 18, 3, p.onMain)
    ..lay(box(8, 23.4, 52, 28), _cream);
  for (final x in const [12.0, 22.2, 32.4, 42.6]) {
    final column = box(x, 28.6, x + 5.4, 46);
    p
      ..lay(column, _cream)
      ..rightSide(column, x + 3.4, .14);
  }
  p
    ..cut(box(8, 45.4, 52, 49.4, .6), _cream, lift: .4)
    ..lay(box(5, 49.4, 55, 53.6, .8), _linen);
}

/// Table Mountain, traced like the one in the headers, and a little steeper.
void paintMountain(IconPaper p) {
  final land = box(4, 6, 56, 51, 5);
  const wide = 74 / MountainRelief.width, high = 19 / MountainRelief.height;
  final place = Matrix4.translationValues(-5, 22, 0)
    ..scaleByDouble(wide, high, 1, 1);
  final rock = MountainRelief.skyline.transform(place.storage)
    ..lineTo(80, 52)
    ..lineTo(-10, 52)
    ..close();
  p
    ..dot(44, 18, 7.6, _gold)
    ..cut(both(land, rock), p.main)
    ..canvas.save()
    ..canvas.clipPath(land)
    ..canvas.transform(place.storage)
    ..canvas.drawPicture(MountainRelief.on(p.main).bright)
    ..canvas.restore()
    ..lay(
      both(
        land,
        Path()
          ..moveTo(0, 40)
          ..cubicTo(14, 35, 30, 43, 60, 37)
          ..lineTo(60, 60)
          ..lineTo(0, 60)
          ..close(),
      ),
      _leaf,
    );
}

void paintGlobe(IconPaper p) => p
  ..ball(30, 30, 22.6, p.main)
  ..line(oval(30, 30, 10, 21.4), p.onMain, 2.8)
  ..line(way([8.8, 30, 51.2, 30]), p.onMain, 2.8)
  ..line(
    Path()
      ..moveTo(12.6, 18.6)
      ..quadraticBezierTo(30, 24, 47.4, 18.6)
      ..moveTo(12.6, 41.4)
      ..quadraticBezierTo(30, 36, 47.4, 41.4),
    p.onMain,
    2.8,
  );

void paintFlag(IconPaper p) {
  final flag = Path()
    ..moveTo(18, 11)
    ..cubicTo(30, 11, 42, 17, 54, 23)
    ..cubicTo(42, 28, 30, 34, 18, 35)
    ..close();
  p
    ..cut(flag, p.main)
    ..lay(both(flag, box(18, 8, 25.6, 38)), _cream)
    ..lowerSide(flag, 23, .1)
    ..cut(box(13.6, 9, 18.4, 54, 2), p.stand)
    ..dot(16, 9.4, 4, p.stand);
}

void paintDoor(IconPaper p) => p
  ..cut(box(10, 7, 38, 53, 3), p.main)
  ..lay(box(14.4, 11.4, 33.6, 53), p.deep)
  ..cut(corners([14.4, 11.4, 27, 15.6, 27, 56, 14.4, 53]), _cream, lift: .5)
  ..dot(23.6, 35, 1.8, p.ink)
  ..strip(
    Path()
      ..moveTo(35, 32)
      ..lineTo(52, 32)
      ..moveTo(45.4, 25)
      ..lineTo(52.4, 32)
      ..lineTo(45.4, 39),
    _gold,
    5,
    lift: .6,
  );

/// The board of notices from "Is it down?": one shutter closed, one open.
void paintKiosk(IconPaper p) {
  final roof = corners([11, 9, 49, 9, 55, 22, 5, 22]);
  p
    ..cut(box(14, 44, 18.4, 55, 1), p.stand)
    ..cut(box(41.6, 44, 46, 55, 1), p.stand)
    ..cut(box(10, 18, 50, 48, 2), p.deep)
    ..lay(box(30, 23, 46.6, 44.6, 1), _cream)
    ..line(way([33.6, 29, 43, 29]), p.ink, 2.6)
    ..line(way([33.6, 34.4, 43, 34.4]), p.rule, 2.6)
    ..line(way([33.6, 39.8, 39.6, 39.8]), p.rule, 2.6)
    ..lay(box(13.4, 23, 30, 44.6, 1), _gold)
    ..line(way([18.9, 24.4, 18.9, 43.2]), p.deep, 1.4)
    ..line(way([24.5, 24.4, 24.5, 43.2]), p.deep, 1.4)
    ..cut(roof, p.main)
    ..lowerSide(roof, 17, .12);
}

void paintParking(IconPaper p) {
  final sign = box(10, 6, 50, 45, 9);
  p
    ..cut(box(27, 40, 33, 55, 2), p.stand)
    ..cut(sign, p.main)
    ..shade(sign, corners([50, 6, 50, 45, 14, 45]), .08)
    ..line(
      Path()
        ..moveTo(24, 36.6)
        ..lineTo(24, 15)
        ..lineTo(31, 15)
        ..arcToPoint(const Offset(31, 28), radius: const Radius.circular(6.5))
        ..lineTo(24, 28),
      p.onMain,
      5.6,
    );
}

void paintCone(IconPaper p) {
  final cone = corners([26, 8, 34, 8, 46, 47, 14, 47]);
  p
    ..cut(box(7, 45, 53, 52.4, 3), p.stand)
    ..cut(cone, p.main)
    ..lay(both(cone, box(0, 18.6, 60, 26)), _cream)
    ..lay(both(cone, box(0, 33.4, 60, 40.8)), _cream)
    ..shade(cone, corners([32, 8, 46, 8, 46, 47, 36, 47]));
}

/// A pane with the light across it.
void _glass(IconPaper p, Path pane) => p
  ..lay(pane, _navy)
  ..lay(both(pane, corners([15, 6, 27, 6, 16, 44, 4, 44])), _slate);

/// A Jammie from the front.
void paintBus(IconPaper p) {
  final body = box(11, 8, 49, 47.6, 7);
  p
    ..lay(box(14.6, 44, 22, 53, 2.4), _navy)
    ..lay(box(38, 44, 45.4, 53, 2.4), _navy)
    ..lay(box(6.4, 20, 9.6, 30, 1.6), p.stand)
    ..lay(box(50.4, 20, 53.6, 30, 1.6), p.stand)
    ..cut(body, p.main)
    ..rightSide(body, 41, .1)
    ..lay(box(19, 10.8, 41, 15.6, 2), _cream);
  _glass(p, box(14.6, 18, 45.4, 33.6, 3));
  p
    ..lay(both(body, box(10, 42.4, 50, 48)), p.deep)
    ..dot(18, 38.2, 2.9, _cream)
    ..dot(42, 38.2, 2.9, _cream);
}

void _wheel(IconPaper p, double x, double y, double r) => p
  ..dot(x, y, r, _navy)
  ..dot(x, y, r * .42, _linen);

/// A minibus taxi from the side.
void paintTaxi(IconPaper p) {
  final body = Path()
    ..moveTo(5, 19)
    ..quadraticBezierTo(5, 14, 10, 14)
    ..lineTo(38, 14)
    ..quadraticBezierTo(43, 14, 46, 19)
    ..lineTo(50, 27)
    ..quadraticBezierTo(55, 28.4, 55, 33)
    ..lineTo(55, 44)
    ..lineTo(5, 44)
    ..close();
  p
    ..cut(body, _cream)
    ..lay(both(body, box(0, 31, 60, 37)), p.main)
    ..lay(box(9, 18.4, 19.6, 27.6, 1.6), _navy)
    ..lay(box(22, 18.4, 32.6, 27.6, 1.6), _navy)
    ..lay(corners([35, 18.4, 41, 18.4, 45.6, 27.6, 35, 27.6]), _navy)
    ..lowerSide(body, 40, .1);
  _wheel(p, 16, 44, 6.4);
  _wheel(p, 43.6, 44, 6.4);
}

void paintCar(IconPaper p) {
  final cabin = corners([13, 28, 19.6, 13.4, 40.4, 13.4, 47, 28]);
  final body = box(7, 26, 53, 45, 6.4);
  p
    ..lay(box(10.6, 41, 18.6, 51, 2.6), _navy)
    ..lay(box(41.4, 41, 49.4, 51, 2.6), _navy)
    ..cut(joined(cabin, body), p.main)
    ..lay(corners([18, 27, 22.6, 17, 37.4, 17, 42, 27]), _navy)
    ..lay(corners([20, 27, 24.6, 17, 29, 17, 24.6, 27]), _slate)
    ..lowerSide(body, 39, .12)
    ..dot(14.6, 34, 3.4, _cream)
    ..dot(45.4, 34, 3.4, _cream)
    ..lay(box(23, 36.6, 37, 42, 1.4), _cream);
}

void paintTrain(IconPaper p) {
  final body = box(13, 6, 47, 45, 9);
  p
    ..line(way([21, 45, 13, 55]), p.stand, 3.4)
    ..line(way([39, 45, 47, 55]), p.stand, 3.4)
    ..line(way([18, 50.4, 42, 50.4]), p.stand, 3)
    ..cut(body, p.main)
    ..rightSide(body, 39.6, .1)
    ..lay(box(23, 9.4, 37, 13.4, 1.6), _cream);
  _glass(p, box(17, 17, 43, 30, 3));
  p
    ..dot(20.6, 37, 3, _cream)
    ..dot(39.4, 37, 3, _cream);
}

void paintBicycle(IconPaper p) {
  for (final x in const [16.4, 43.6]) {
    p
      ..line(oval(x, 39, 10.4), p.stand, 3.8)
      ..dot(x, 39, 2.4, p.stand);
  }
  p
    ..strip(
      way([16.4, 39, 24.4, 24, 39.6, 24, 29, 39, 16.4, 39]),
      p.main,
      4,
      lift: .5,
    )
    ..strip(way([29, 39, 23, 18.6]), p.main, 4, lift: .5)
    ..strip(way([43.6, 39, 38, 16, 44.6, 14]), p.main, 4, lift: .5)
    ..line(way([18.6, 17.6, 27, 17.6]), _coral, 5);
}

/// For walking, and for sport of one's own.
void paintShoe(IconPaper p) {
  final upper = Path()
    ..moveTo(9, 19)
    ..quadraticBezierTo(14, 23, 23, 16.6)
    ..cubicTo(27, 26, 32, 28.4, 39, 30)
    ..cubicTo(47, 31.6, 53, 34, 53, 42)
    ..lineTo(8, 42)
    ..cubicTo(6, 33, 10, 27, 9, 19)
    ..close();
  p
    ..cut(upper, p.main)
    ..lay(both(upper, oval(53, 43, 11, 9)), _cream)
    ..lay(both(upper, box(0, 10, 13.6, 44)), p.dim);
  for (final (x, y) in const [(26.0, 24.6), (31.0, 28.0), (37.0, 30.2)]) {
    p.line(way([x, y, x - 4.8, y + 5]), _cream, 3);
  }
  p.cut(box(6, 40.4, 54.4, 48.6, 3.6), _cream, lift: .8);
}

void paintPlane(IconPaper p) => p.turned(30, 30, 45, () {
  final body = Path()
    ..moveTo(0, -25)
    ..cubicTo(5.4, -20, 4.6, -12, 4.6, -4)
    ..lineTo(3, 20)
    ..lineTo(-3, 20)
    ..lineTo(-4.6, -4)
    ..cubicTo(-4.6, -12, -5.4, -20, 0, -25)
    ..close();
  p
    ..cut(corners([-24, 8, -24, 3.6, 0, -9, 24, 3.6, 24, 8, 0, 2.6]), p.main)
    ..cut(
      corners([-10, 21, -10, 17.6, 0, 11.4, 10, 17.6, 10, 21, 0, 18.4]),
      p.main,
    )
    ..cut(body, _cream, lift: .6)
    ..shade(body, box(0, -30, 10, 30), .1);
});
