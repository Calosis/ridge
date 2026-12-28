import 'package:material_ui/material_ui.dart';

import '../icons/icon_paper.dart';
import '../scene_light.dart';

export '../icons/icon_paper.dart' show box, corners, oval;

/// What a page of Amathuba without anything to show is like.
enum LearningPlace {
  /// No news: pigeonholes without a letter.
  news(Color(0xFFDCE3D2)),

  /// No posts or threads yet: two free chairs.
  talk(Color(0xFFEBD9CB)),

  /// No groups yet: a table that nobody sits at.
  groups(Color(0xFFD5E0E6)),

  /// Nothing to hand in: the box for assignments.
  work(Color(0xFFE9DFC6)),

  /// No courses yet: shelves without books.
  courses(Color(0xFFD9E2DC)),

  /// Nothing matches a search: an empty drawer of the card index.
  search(Color(0xFFE7DCC9)),

  /// Still being checked.
  waiting(Color(0xFFD8E1E8)),

  /// Locked, or not open yet: a lecture hall before the lecture.
  closed(Color(0xFFE4DACB)),

  /// Something without words in it.
  letter(Color(0xFFE6DAD5)),

  /// It didn't load: the plug is out.
  failed(Color(0xFFDDE1E6));

  const LearningPlace(this.wall);

  final Color wall;
}

/// The paper of the subjects, in a room with calmer colours.
class PlacePaper extends SubjectPaper {
  PlacePaper(super.canvas, super.ground, {required super.dark});

  static const cream = SubjectPaper.cream, linen = SubjectPaper.linen;
  static const straw = SubjectPaper.straw, navy = SubjectPaper.navy;
  static const slate = SubjectPaper.slate, gold = SubjectPaper.gold;
  static const wood = Color(0xFFC08D5B), oak = Color(0xFFD9AC78);
  static const bark = Color(0xFF8C5F3B), hollow = Color(0xFF6B462B);
  static const teal = Color(0xFF3E8480), coral = Color(0xFFD9694E);
  static const steel = Color(0xFF9FB0BF);

  static const _night = Color(0xFF231F3E);

  @override
  Color own(Color color) =>
      dark ? mixed(color, const Color(0xFF3B2430), .27) : color;

  Color get wallColor => dark ? mixed(ground, _night, .7) : ground;

  /// What a thing throws on the floor, to its right.
  void shadow(double from, double to, [double y = 0]) => canvas.drawPath(
    corners([from + 2, y, to, y, to + 10, y + 4, from + 10, y + 4]),
    Paint()..color = Colors.black.withValues(alpha: dark ? .28 : .15),
  );

  /// The side of [path] away from the light.
  void side(Path path, double x, [double strength = .1]) =>
      shade(path, box(x, -120, 160, 40), strength);

  /// [paint] with 0, 0 moved [up].
  void raised(double up, void Function() paint) {
    canvas
      ..save()
      ..translate(0, -up);
    paint();
    canvas.restore();
  }
}

/// The thing in [place], standing on 0, 0.
void paintPlaceThing(PlacePaper p, LearningPlace place) => switch (place) {
  LearningPlace.news => _pigeonholes(p),
  LearningPlace.talk => _chairs(p),
  LearningPlace.groups => _table(p),
  LearningPlace.work => _handInBox(p),
  LearningPlace.courses => _shelves(p),
  LearningPlace.search => _cardIndex(p),
  LearningPlace.waiting => _hourglass(p),
  LearningPlace.closed => _doors(p),
  LearningPlace.letter => _envelope(p),
  LearningPlace.failed => _plug(p),
};

/// A low cupboard for what does not stand on the floor by itself.
void _cupboard(PlacePaper p, double half, double high) {
  final body = box(-half, -high, half, -3, 1.4);
  p
    ..shadow(-half, half)
    ..lay(box(-half + 3, -4, -half + 7, 0), PlacePaper.bark)
    ..lay(box(half - 7, -4, half - 3, 0), PlacePaper.bark)
    ..cut(body, PlacePaper.wood, lift: .5)
    ..side(body, half - 9)
    ..line(way([0, -high + 5, 0, -5]), PlacePaper.bark, .9)
    ..dot(-3.4, -high / 2 - 2, 1.1, PlacePaper.gold)
    ..dot(3.4, -high / 2 - 2, 1.1, PlacePaper.gold)
    ..cut(
      box(-half - 3, -high - 3, half + 3, -high + 1, 1),
      PlacePaper.oak,
      lift: .4,
    );
}

void _plant(PlacePaper p, double x, double y, double s) {
  for (final (turn, long) in const [
    (-54.0, 22.0),
    (-27.0, 30.0),
    (3.0, 33.0),
    (31.0, 29.0),
    (57.0, 21.0),
  ]) {
    p.turned(x, y - 9 * s, turn, () {
      final h = long * s;
      p.lay(
        Path()
          ..moveTo(0, 0)
          ..cubicTo(-6 * s, -h * .4, -5 * s, -h * .8, 0, -h)
          ..cubicTo(5 * s, -h * .8, 6 * s, -h * .4, 0, 0),
        turn.abs() < 20 ? const Color(0xFF7FB48F) : const Color(0xFF579A79),
      );
    });
  }
  final pot = corners([
    x - 8 * s,
    y - 11 * s,
    x + 8 * s,
    y - 11 * s,
    x + 6 * s,
    y,
    x - 6 * s,
    y,
  ]);
  p
    ..cut(pot, PlacePaper.coral, lift: .3)
    ..shade(pot, box(x + 2 * s, y - 20 * s, x + 20, y), .12);
}

void _pigeonholes(PlacePaper p) {
  const half = 57.0, top = -60.0, low = -18.0;
  _cupboard(p, 50, 16);
  final body = box(-half, top, half, low + 1, 1.6);
  p
    ..cut(body, PlacePaper.oak, lift: .8)
    ..side(body, half - 3);
  const across = 6, down = 3;
  const wide = (half * 2 - 5) / across, high = (low - top - 4) / down;
  for (var y = 0; y < down; y++) {
    for (var x = 0; x < across; x++) {
      final l = -half + 3.6 + x * wide, t = top + 3 + y * high;
      final hole = box(l, t, l + wide - 2.2, t + high - 3.4, .8);
      p
        ..lay(hole, PlacePaper.hollow)
        ..shade(hole, box(l, t, l + wide, t + 3), .22)
        // The floor of it, and the name of its owner.
        ..lay(
          box(l, t + high - 5.6, l + wide - 2.2, t + high - 3.4),
          const Color(0xFF94693F),
        )
        ..lay(
          box(l + 4.4, t + high - 3, l + wide - 6.6, t + high - 1, .6),
          PlacePaper.cream,
        );
    }
  }
  _plant(p, 40, top + .6, .46);
}

void _chair(PlacePaper p, double x, double turn, Color color) {
  p.canvas
    ..save()
    ..translate(x, 0)
    ..scale(turn, 1);
  final back = Path()
    ..moveTo(-16, -50)
    ..quadraticBezierTo(-13, -53, -9.4, -50)
    ..lineTo(-4.6, -24)
    ..lineTo(-11.6, -24)
    ..close();
  final seat = box(-12, -26, 16, -20, 2.6);
  p
    ..line(way([-9, -21, -13, 0]), PlacePaper.bark, 2.4)
    ..line(way([13, -21, 16, 0]), PlacePaper.bark, 2.4)
    ..line(way([-3, -21, -5, -1]), const Color(0xFF75502F), 2)
    ..line(way([8, -21, 10, -1]), const Color(0xFF75502F), 2)
    ..cut(back, color, lift: .3)
    ..cut(seat, color, lift: .3)
    ..shade(seat, box(-20, -22.6, 20, -18), .14);
  p.canvas.restore();
}

void _chairs(PlacePaper p) {
  p
    ..shadow(-53, -17)
    ..shadow(17, 53)
    ..shadow(-7, 7);
  _chair(p, -36, 1, PlacePaper.teal);
  _chair(p, 36, -1, PlacePaper.coral);
  p
    ..line(way([0, -19, 0, -1]), PlacePaper.bark, 2.6)
    ..line(way([-7, 0, 0, -3, 7, 0]), PlacePaper.bark, 2.2)
    ..cut(box(-15, -23, 15, -19, 1.6), PlacePaper.oak, lift: .4);
  for (final (x, color) in const [
    (-6.4, PlacePaper.cream),
    (6.4, PlacePaper.gold),
  ]) {
    p
      ..line(bow(x + 3.8, -26.4, 2, -80, 160), color, 1.2)
      ..lay(box(x - 3.6, -30, x + 3.6, -23, 1.2), color);
  }
  // What is said here hangs on the wall, and says nothing yet.
  p
    ..cut(bubble(-23, -72, 5, -53, left: true), PlacePaper.cream, lift: .5)
    ..cut(bubble(3, -63, 27, -46, left: false), PlacePaper.gold, lift: .5);
}

void _table(PlacePaper p) {
  // The board behind them.
  p
    ..cut(box(-37, -73, 37, -38, 2), PlacePaper.steel, lift: .6)
    ..lay(box(-35, -71, 35, -40, 1), const Color(0xFFFDFDFA))
    ..lay(box(-12, -39.4, 12, -37, .8), const Color(0xFF7F91A1))
    ..lay(box(-9, -40.6, -2, -39, .6), PlacePaper.coral)
    ..lay(box(1, -40.6, 8, -39, .6), PlacePaper.teal)
    ..shadow(-52, 54);
  void behind(double x, Color color) {
    final back = box(x - 9, -39, x + 9, -20, 4);
    p
      ..cut(back, color, lift: .3)
      ..shade(back, box(x + 4, -40, x + 10, -10), .12);
  }

  behind(-25, PlacePaper.teal);
  behind(0, PlacePaper.gold);
  behind(25, PlacePaper.coral);
  final top = Path()..addOval(const Rect.fromLTRB(-46, -26, 46, -13));
  p
    ..line(way([-14, -16, -19, 0]), PlacePaper.bark, 3)
    ..line(way([14, -16, 19, 0]), PlacePaper.bark, 3)
    ..lay(top.shift(const Offset(0, 2.6)), PlacePaper.bark)
    ..lay(top, PlacePaper.oak)
    ..light(top, corners([-46, -30, -8, -30, -26, -10, -46, -10]), .16);
  // And one chair at each end.
  _chair(p, -53, 1, PlacePaper.slate);
  _chair(p, 53, -1, PlacePaper.slate);
}

void _handInBox(PlacePaper p) {
  _cupboard(p, 38, 24);
  p.raised(27, () {
    final body = box(-27, -39, 27, 0, 3);
    p
      ..cut(body, PlacePaper.teal)
      ..side(body, 17)
      ..lay(box(-27, -39, 27, -34, 2.4), const Color(0xFF55A09A))
      ..lay(box(-18, -30, 18, -25.6, 2), PlacePaper.navy)
      ..cut(box(-12, -20, 12, -5, 1.4), PlacePaper.cream, lift: .3)
      // A sheet goes in up there.
      ..line(way([0, -16.4, 0, -9]), PlacePaper.teal, 1.7)
      ..line(way([-3.2, -13, 0, -16.6, 3.2, -13]), PlacePaper.teal, 1.7);
  });
}

void _shelves(PlacePaper p) {
  p
    ..shadow(-41, 41)
    ..cut(box(-41, -73, 41, 0, 1.6), PlacePaper.wood, lift: .8);
  for (var row = 0; row < 3; row++) {
    final t = -69.0 + row * 22.6;
    for (final l in const [-37.0, 1.6]) {
      final bay = box(l, t, l + 35.4, t + 19.4, .8);
      p
        ..lay(bay, PlacePaper.hollow)
        ..shade(bay, box(l, t, l + 36, t + 3.4), .24)
        ..lay(box(l, t + 17.6, l + 35.4, t + 19.4), const Color(0xFF9A6E44));
    }
  }
  // Something for the first book to lean on.
  p
    ..lay(box(-33, -63, -31, -51.4, .4), PlacePaper.steel)
    ..lay(box(-33, -52.6, -24, -51.4, .4), PlacePaper.steel);
  _plant(p, 24, -51.4, .46);
}

void _cardIndex(PlacePaper p) {
  const half = 43.0, top = -55.0;
  final body = box(-half, top, half, 0, 1.8);
  p
    ..shadow(-half, half)
    ..cut(body, PlacePaper.wood, lift: .8)
    ..side(body, half - 4)
    ..cut(
      box(-half - 3, top - 3, half + 3, top + 1, 1),
      PlacePaper.oak,
      lift: .4,
    );
  const wide = (half * 2 - 6) / 4, high = 15.8;
  for (var y = 0; y < 3; y++) {
    for (var x = 0; x < 4; x++) {
      if (x == 1 && y == 1) continue;
      final l = -half + 4 + x * wide, t = top + 4 + y * high;
      p
        ..cut(
          box(l, t, l + wide - 2, t + high - 2.4, 1),
          PlacePaper.oak,
          lift: .25,
        )
        ..lay(
          box(l + 4.4, t + 2.4, l + wide - 6.4, t + 6.4, .6),
          PlacePaper.cream,
        )
        ..lay(box(l + 7, t + 8.4, l + wide - 9, t + 10.4, .8), PlacePaper.gold);
    }
  }
  // The drawer that was asked for has nothing in it.
  const l = -half + 4 + wide, t = top + 4 + high;
  p
    ..lay(box(l, t, l + wide - 2, t + high - 2.4, 1), PlacePaper.hollow)
    ..lay(
      corners([
        l + .6,
        t + 3,
        l + wide - 2.6,
        t + 3,
        l + wide,
        t + 9,
        l - 2,
        t + 9,
      ]),
      const Color(0xFF4E321D),
    )
    ..cut(
      box(l - 2.6, t + 8, l + wide + .6, t + 23, 1.2),
      const Color(0xFFE6BD8C),
      lift: .9,
    )
    ..lay(box(l + 3, t + 11, l + wide - 5, t + 15.6, .6), PlacePaper.cream)
    ..lay(box(l + 6, t + 17.4, l + wide - 8, t + 19.6, .8), PlacePaper.gold)
    // The glass on top.
    ..turned(16, top - 9.6, 62, () {
      p
        ..strip(way([0, 9, 0, 21]), PlacePaper.navy, 3.6, lift: .3)
        ..lay(oval(0, 0, 9), const Color(0xFFDDEBF2))
        ..line(oval(0, 0, 9), PlacePaper.gold, 2.6)
        ..line(bow(0, 0, 5.4, 180, 80), Colors.white, 1.6);
    });
}

void _hourglass(PlacePaper p) {
  _cupboard(p, 34, 22);
  p.raised(25, () {
    Path bulb(double from, double to) => Path()
      ..moveTo(-11, from)
      ..cubicTo(-11, (from * 2 + to) / 3, -2, to * .8 + from * .2, -1.4, to)
      ..lineTo(1.4, to)
      ..cubicTo(2, to * .8 + from * .2, 11, (from * 2 + to) / 3, 11, from)
      ..close();
    final upper = bulb(-43, -23), lower = bulb(-3, -23);
    const glass = Color(0xFFE6F0F3);
    p
      ..lay(upper, glass)
      ..lay(lower, glass)
      ..lay(both(upper, box(-12, -36, 12, -20)), PlacePaper.gold)
      ..lay(both(lower, corners([-12, -3, 0, -14, 12, -3])), PlacePaper.gold)
      ..line(way([0, -23, 0, -8]), PlacePaper.gold, 1.2)
      ..strip(way([-14.6, -44, -14.6, -2]), PlacePaper.bark, 2.2, lift: .2)
      ..strip(way([14.6, -44, 14.6, -2]), PlacePaper.bark, 2.2, lift: .2)
      ..cut(box(-18, -48, 18, -43, 2), PlacePaper.wood, lift: .4)
      ..cut(box(-18, -4, 18, 1, 2), PlacePaper.wood, lift: .4);
  });
}

void _doors(PlacePaper p) {
  const half = 33.0, top = -68.0;
  p.cut(box(-half - 5, top - 5, half + 5, 0, 1.6), PlacePaper.cream, lift: .5);
  for (final side in const [-1.0, 1.0]) {
    final l = side < 0 ? -half : .5, r = side < 0 ? -.5 : half;
    final leaf = box(l, top, r, -.6);
    final x = (l + r) / 2;
    p
      ..lay(leaf, PlacePaper.teal)
      ..shade(leaf, box(r - 5, top, r, 0), .1)
      ..line(box(l + 4.4, -28, r - 4.4, -6, 1), const Color(0xFF2F6B67), 1.1)
      ..lay(oval(x, -48, 8.4), PlacePaper.gold)
      ..lay(oval(x, -48, 6.4), const Color(0xFF26364E))
      ..light(
        oval(x, -48, 6.4),
        corners([x - 7, -44, x + 1, -56, x + 4, -56, x - 4, -40]),
        .18,
      )
      ..cut(
        box(side * 4.4 - 1.2, -36, side * 4.4 + 1.2, -25, 1.1),
        PlacePaper.gold,
        lift: .3,
      );
  }
  // The sign on the handles: later.
  p
    ..line(way([-3.6, -33, 0, -24, 3.6, -33]), PlacePaper.navy, .9)
    ..cut(box(-10, -26, 10, -9, 2), PlacePaper.cream, lift: .6)
    ..line(oval(0, -17.5, 5.4), PlacePaper.coral, 1.7)
    ..line(way([0, -20.6, 0, -17.4, 2.4, -16]), PlacePaper.navy, 1.4);
}

void _envelope(PlacePaper p) {
  _cupboard(p, 38, 22);
  p.raised(25, () {
    p
      ..cut(
        corners([-25, -21, 0, -38, 25, -21, 25, 0, -25, 0]),
        PlacePaper.linen,
      )
      ..lay(corners([-21, -20, 0, -34, 21, -20, 0, -4]), PlacePaper.straw)
      // The sheet in it, and nothing on it.
      ..cut(box(-18, -46, 18, -6, 1.2), const Color(0xFFFFFDF6), lift: .5)
      ..cut(
        corners([-25, -21, 0, -6, 25, -21, 25, 0, -25, 0]),
        PlacePaper.cream,
        lift: .5,
      )
      ..line(way([-24, -.8, -5, -9]), PlacePaper.straw, 1)
      ..line(way([24, -.8, 5, -9]), PlacePaper.straw, 1);
  });
}

void _plug(PlacePaper p) {
  // A South African socket: a switch, and three round holes, of which the
  // upper one is the largest.
  p
    ..cut(box(-46, -64, 14, -28, 4), const Color(0xFFFFFDF8))
    ..line(box(-43, -61, 11, -31, 2.6), const Color(0xFFDAD6CB), .9)
    ..dot(-9, -53.6, 4, PlacePaper.navy)
    ..dot(-17, -39.6, 3, PlacePaper.navy)
    ..dot(-1, -39.6, 3, PlacePaper.navy)
    ..cut(box(-39, -53, -29, -38, 1.6), const Color(0xFFEFECE2), lift: .3)
    ..lay(box(-39, -46, -29, -38, 1.6), const Color(0xFFDFDACD))
    ..dot(-34, -50.4, 1.1, PlacePaper.coral)
    // The cable comes in from the right, and its plug lies on the floor. Seen
    // from the side, the pin for the earth is the long one.
    ..strip(
      Path()
        ..moveTo(620, 2)
        ..lineTo(180, 2)
        ..cubicTo(130, 2, 122, 13, 92, 11)
        ..cubicTo(70, 9.4, 74, 1, 57, 1.6),
      PlacePaper.slate,
      3,
      lift: .3,
    )
    ..turned(38, 1, -5, () {
      final body = Path()
        ..moveTo(-10, -11)
        ..quadraticBezierTo(8, -11, 12, -4)
        ..lineTo(19, -2.6)
        ..lineTo(19, 2.6)
        ..lineTo(12, 4)
        ..quadraticBezierTo(8, 11, -10, 11)
        ..close();
      const brass = Color(0xFFD9B25C);
      p
        ..lay(box(-25, -7.4, -9, -2.8, 1.8), brass)
        ..lay(box(-20, 3, -9, 6.4, 1.4), brass)
        ..cut(body, PlacePaper.navy, lift: .5)
        ..light(body, box(-10, -11, 9, -8.4), .22)
        ..line(way([2, -5, 2, 5]), PlacePaper.slate, 1.6)
        ..line(way([6, -4.4, 6, 4.4]), PlacePaper.slate, 1.6);
    });
}
