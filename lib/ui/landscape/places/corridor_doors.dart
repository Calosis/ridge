import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../art_cache.dart';
import '../icons/icon_paper.dart' show bubble, way;
import '../scene_light.dart';
import 'place_things.dart';

/// Where a door of the corridor leads.
enum DoorRoom {
  /// The results hang on the wall, over a pile of marked work.
  marks(Color(0xFF9670A8)),

  /// Two chairs, and what is being said.
  talk(Color(0xFF4E7FB6)),

  /// A table for several people, under a lamp.
  groups(Color(0xFF5B9476));

  const DoorRoom(this.wall);

  final Color wall;
}

const _high = 128.0, _floor = 103.0;
const _wall = Color(0xFFEBE0CA);

/// A room that somebody has left the light on in: at night it stays as warm as
/// it is, while the corridor gets dark.
class _LitPaper extends PlacePaper {
  _LitPaper(super.canvas, super.ground, {required super.dark});

  @override
  Color own(Color color) =>
      dark ? mixed(color, const Color(0xFF5A3528), .10) : color;
}

/// The wall and the floor of the corridor, behind its doors.
class CorridorWall extends StatelessWidget {
  const CorridorWall({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _WallPainter(dark: context.isNight),
      ),
    ),
  );
}

class _WallPainter extends CustomPainter {
  const _WallPainter({required this.dark});

  final bool dark;

  static final _walls = PictureCache<(double, bool)>(6);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = size.height / _high;
    final wide = (size.width / scale).ceilToDouble();
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(scale)
      ..drawPicture(_walls.of((wide, dark), (canvas) => _draw(canvas, wide)))
      ..restore();
  }

  void _draw(Canvas canvas, double w) {
    final p = PlacePaper(canvas, _wall, dark: dark);
    final wall = dark ? const Color(0xFF3B3557) : _wall;
    canvas.drawRect(
      Rect.fromLTRB(0, 0, w, _floor),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, _floor), [
          mixed(wall, dark ? const Color(0xFF14142A) : Colors.white, .3),
          wall,
        ]),
    );
    p
      ..lay(box(0, _floor - 7, w, _floor), const Color(0xFFFBF1DE))
      ..lay(box(0, _floor - 7, w, _floor - 6.2), const Color(0xFFFFFBF1))
      ..lay(box(0, _floor, w, _high), const Color(0xFFCB9D6C))
      ..lay(box(0, _floor, w, _floor + 1.6), const Color(0xFFA87B4E))
      ..line(
        way([0, _floor + 11, w, _floor + 11]),
        const Color(0xFFB98A59),
        .8,
      );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WallPainter old) => old.dark != dark;
}

/// One double door of the corridor, with a look into its room. It stands open,
/// and while a finger is on it, it opens further.
class CorridorDoor extends StatelessWidget {
  const CorridorDoor(this.room, {super.key, this.touched = false});

  final DoorRoom room;
  final bool touched;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: touched && !context.reduceMotion ? 1 : 0),
        duration: touched ? RidgeMotion.quick : RidgeMotion.emphasized,
        curve: touched ? Curves.easeOut : RidgeMotion.curve,
        builder: (context, open, _) => CustomPaint(
          size: Size.infinite,
          painter: _DoorPainter(room, dark: context.isNight, open: open),
        ),
      ),
    ),
  );
}

class _DoorPainter extends CustomPainter {
  const _DoorPainter(this.room, {required this.dark, required this.open});

  final DoorRoom room;
  final bool dark;
  final double open;

  /// Half the width of the opening, and its upper edge.
  static const _half = 31.0, _top = 15.0;

  /// Where the back wall of the room meets its floor.
  static const _back = 88.0;

  static final _rooms = PictureCache<(DoorRoom, bool)>(6);
  static final _doors = PictureCache<(DoorRoom, bool)>(6);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..save()
      ..translate(size.width / 2, 0)
      ..scale(size.height / _high);
    open == 0
        ? canvas.drawPicture(_doors.of((room, dark), _draw))
        : _draw(canvas);
    canvas.restore();
  }

  void _draw(Canvas canvas) {
    final p = PlacePaper(canvas, _wall, dark: dark);

    // The frame, and the light that falls out of the room.
    canvas.drawPath(
      corners([
        -_half,
        _floor,
        _half,
        _floor,
        _half + 13,
        _high,
        -_half - 5,
        _high,
      ]),
      Paint()..color = lampNear.withValues(alpha: dark ? .42 : .4),
    );
    p.cut(
      box(-_half - 4.6, _top - 4.6, _half + 4.6, _floor, 1.6),
      PlacePaper.cream,
      lift: .5,
    );
    const opening = Rect.fromLTRB(-_half, _top, _half, _floor);
    canvas
      ..save()
      ..clipRect(opening);
    canvas
      ..save()
      ..translate(0, _back)
      ..scale(1 + .05 * open)
      ..translate(0, -_back)
      ..drawPicture(_rooms.of((room, dark), _paintRoom))
      ..restore();
    for (final side in const [-1.0, 1.0]) {
      _leaf(p, side);
    }
    canvas.restore();
  }

  /// Seen from the front, so it is the narrower the further it is open.
  void _leaf(PlacePaper p, double side) {
    final wide = 9.5 - 4.5 * open;
    final hinge = side * _half, edge = side * (_half - wide);
    final far = wide * .5;
    final leaf = corners([
      hinge, _top, //
      edge, _top + far,
      edge, _floor - far * .8,
      hinge, _floor,
    ]);
    final color = mixed(room.wall, const Color(0xFF1E2A40), .34);
    p
      ..lay(leaf, color)
      ..shade(leaf, box(-_half, 0, _half, _high), side < 0 ? .06 : 0)
      ..line(
        way([edge, _top + far, edge, _floor - far * .8]),
        mixed(color, Colors.white, .28),
        .9,
      )
      ..dot(edge + side * 2.2, 62, 1.3, PlacePaper.gold);
  }

  void _paintRoom(Canvas canvas) {
    final p = _LitPaper(canvas, room.wall, dark: dark);
    final wall = p.own(room.wall);
    canvas
      ..drawRect(
        const Rect.fromLTRB(-40, 0, 40, _back),
        Paint()
          ..shader = ui.Gradient.radial(const Offset(-4, 40), 62, [
            mixed(wall, lampNear, .36),
            wall,
          ]),
      )
      ..drawRect(
        const Rect.fromLTRB(-40, _back, 40, _high),
        Paint()..color = p.own(const Color(0xFFDDB27F)),
      )
      ..drawRect(
        const Rect.fromLTRB(-40, _back - 2.6, 40, _back),
        Paint()..color = p.own(const Color(0xFFF7E9D0)),
      );
    switch (room) {
      case DoorRoom.marks:
        _results(p);
      case DoorRoom.talk:
        _voices(p);
      case DoorRoom.groups:
        _table(p);
    }
  }

  static void _results(PlacePaper p) {
    p.cut(box(-20, 25, 20, 58, 1.6), PlacePaper.cream, lift: .8);
    for (final (x, top, color) in const [
      (-13.0, 45.0, PlacePaper.gold),
      (-3.6, 37.0, Color(0xFF7B5590)),
      (5.8, 41.0, PlacePaper.coral),
    ]) {
      p.lay(box(x, top, x + 7.2, 53, 1), color);
    }
    p
      ..line(way([-15.6, 53.4, 15.6, 53.4]), PlacePaper.slate, 1.1)
      ..dot(0, 26.6, 1.5, PlacePaper.navy);
    // The pile on the table below.
    p
      ..line(way([-17, 81, -17, 97]), PlacePaper.bark, 2.4)
      ..line(way([17, 81, 17, 97]), PlacePaper.bark, 2.4)
      ..cut(box(-22, 77, 22, 81, 1), PlacePaper.oak, lift: .4);
    for (final (i, x) in const [0.0, 1.6, -.8].indexed) {
      p
        ..lay(
          box(-12 + x, 74 - i * 2.8, 8 + x, 76.8 - i * 2.8, .6),
          i.isEven ? PlacePaper.cream : PlacePaper.linen,
        )
        ..line(
          way([-12 + x, 76.8 - i * 2.8, 8 + x, 76.8 - i * 2.8]),
          PlacePaper.straw,
          .5,
        );
    }
  }

  static void _chair(PlacePaper p, double x, double turn, Color color) {
    p.canvas
      ..save()
      ..translate(x, 97)
      ..scale(turn * .72, .72);
    p
      ..line(way([-8, -17, -11, 0]), PlacePaper.bark, 2.6)
      ..line(way([9, -17, 12, 0]), PlacePaper.bark, 2.6)
      ..cut(
        Path()
          ..moveTo(-14, -42)
          ..quadraticBezierTo(-11, -45, -8, -42)
          ..lineTo(-4, -20)
          ..lineTo(-10.6, -20)
          ..close(),
        color,
        lift: .3,
      )
      ..cut(box(-11, -22, 13, -16, 2.6), color, lift: .3);
    p.canvas.restore();
  }

  static void _voices(PlacePaper p) {
    _chair(p, -13, 1, PlacePaper.coral);
    _chair(p, 13, -1, PlacePaper.gold);
    p.canvas
      ..save()
      ..translate(-21, 20)
      ..scale(.8);
    p
      ..cut(bubble(0, 0, 34, 20, left: true), PlacePaper.cream, lift: .8)
      ..line(way([7, 7, 25, 7]), PlacePaper.straw, 2.2)
      ..line(way([7, 13, 18, 13]), PlacePaper.straw, 2.2)
      ..cut(bubble(18, 24, 52, 43, left: false), PlacePaper.gold, lift: .8);
    for (final x in const [27.0, 35.0, 43.0]) {
      p.dot(x, 33.5, 2.2, PlacePaper.navy);
    }
    p.canvas.restore();
  }

  static void _table(PlacePaper p) {
    p
      ..line(way([0, 0, 0, 27]), PlacePaper.navy, 1.1)
      ..cut(
        corners([-5, 27, 5, 27, 12, 37, -12, 37]),
        PlacePaper.gold,
        lift: .4,
      );
    paintGlow(p.canvas, const Offset(0, 44), 28, 18, lampNear, .34);
    for (final (x, color) in const [
      (-14.0, PlacePaper.coral),
      (0.0, PlacePaper.cream),
      (14.0, Color(0xFF5F79AE)),
    ]) {
      final back = box(x - 5.6, 59, x + 5.6, 80, 3);
      p
        ..cut(back, color, lift: .3)
        ..shade(back, box(x + 2.4, 50, x + 8, 90), .1);
    }
    final top = Path()..addOval(const Rect.fromLTRB(-26, 73, 26, 84));
    p
      ..line(way([-9, 82, -12, 98]), PlacePaper.bark, 2.4)
      ..line(way([9, 82, 12, 98]), PlacePaper.bark, 2.4)
      ..lay(top.shift(const Offset(0, 2)), PlacePaper.bark)
      ..lay(top, PlacePaper.oak)
      ..cut(
        corners([-13, 77, -3, 76, -1, 80, -12, 81]),
        PlacePaper.cream,
        lift: .2,
      )
      ..cut(box(6, 72.6, 11, 78.6, 1), PlacePaper.teal, lift: .2);
  }

  @override
  bool shouldRepaint(_DoorPainter old) =>
      old.room != room || old.dark != dark || old.open != open;
}
