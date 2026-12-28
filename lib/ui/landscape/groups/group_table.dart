import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../art_cache.dart';
import '../icons/icon_paper.dart' show bow, way;
import '../mountain_relief.dart';
import '../paper_trees.dart';
import '../places/place_scene.dart';
import '../places/place_things.dart' show box, corners, oval;
import '../scene_light.dart';
import '../start/start_things.dart';

/// Where on campus a group sits.
enum GroupRoom {
  /// By the windows, under the board.
  tutorial,

  /// A round table under a lamp, with notes on the wall.
  project,

  /// A bench with glass on it.
  lab,

  /// Outside under a tree.
  garden;

  /// The room that goes with what the lecturer called the groups.
  static GroupRoom? _suiting(String name) {
    final words = name.toLowerCase();
    bool says(String pattern) => RegExp(pattern).hasMatch(words);
    return says(r'\btut')
        ? tutorial
        : says(r'\b(prac|lab)')
        ? lab
        : says('project|team|assignment|report')
        ? project
        : null;
  }

  /// One for each of these groups. None comes back before all have been used,
  /// so that no two pictures under each other are the same.
  static List<GroupRoom> assign(List<String> names) {
    final rooms = <GroupRoom>[];
    for (final name in names) {
      final used = rooms.skip(rooms.length ~/ values.length * values.length);
      final suiting = _suiting(name);
      rooms.add(
        suiting != null &&
                !used.contains(suiting) &&
                suiting != rooms.lastOrNull
            ? suiting
            : [garden, project, tutorial, lab].firstWhere(
                (room) => !used.contains(room) && room != rooms.lastOrNull,
                orElse: () => values.firstWhere((room) => !used.contains(room)),
              ),
      );
    }
    return rooms;
  }
}

/// Where a group sits. Everybody in it has hung a jacket over their chair, and
/// the red bag on the first one is the student's. A chair without anything on
/// it is a free place.
///
/// More than [most] people are simply a full table, and when Amathuba doesn't
/// say how many there are, the chairs are left out. The number always stands
/// beside the picture in words.
class GroupTable extends StatelessWidget {
  const GroupTable({
    super.key,
    required this.room,
    required this.members,
    required this.places,
    required this.pigment,
    this.height = 140,
    this.arriving = false,
  });

  final GroupRoom room;

  /// With the student. Null when Amathuba doesn't say.
  final int? members;

  /// How many fit in the group, if Amathuba says so.
  final int? places;

  /// The colour of the course, for the wall.
  final Color pigment;
  final double height;

  /// The student has just joined, and puts the bag down.
  final bool arriving;

  static const most = 8;

  /// Who sits at the table, and how many chairs are free. Null when nobody
  /// knows how many there are.
  static ({int taken, int free})? seats(int? members, int? places) {
    if (members == null || members < 1) return null;
    if (members >= most) return (taken: most, free: 0);
    final free = places == null || places > most || places < members
        ? 0
        : places - members;
    return (taken: members, free: free);
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: TweenAnimationBuilder<double>(
          tween: Tween(
            begin: arriving && !context.reduceMotion ? 0 : 1,
            end: 1,
          ),
          duration: const Duration(milliseconds: 1000),
          builder: (context, t, _) => CustomPaint(
            painter: GroupTablePainter(
              room: room,
              seats: seats(members, places),
              pigment: pigment,
              light: placeLight(context),
              dark: context.isNight,
              bag: t,
            ),
          ),
        ),
      ),
    ),
  );
}

class GroupTablePainter extends CustomPainter {
  const GroupTablePainter({
    required this.room,
    required this.seats,
    required this.pigment,
    required this.light,
    required this.dark,
    this.bag = 1,
  });

  final GroupRoom room;
  final ({int taken, int free})? seats;
  final Color pigment;

  /// Outside the window.
  final SceneLight light;
  final bool dark;

  /// From not there yet to put down.
  final double bag;

  static final _pictures =
      PictureCache<
        (
          GroupRoom,
          ({int taken, int free})?,
          Color,
          SceneLight,
          bool,
          double,
          double,
        )
      >(8);

  static const _jackets = [
    PlacePaper.teal,
    PlacePaper.gold,
    Color(0xFF5F79AE),
    Color(0xFFB4648A),
    PlacePaper.slate,
    Color(0xFF7FA277),
    Color(0xFF8F6FA8),
  ];

  int get _chairs => seats == null ? 0 : seats!.taken + seats!.free;

  /// Behind the table sit up to four, between the two at its ends.
  int get _behind => (_chairs - 2).clamp(0, 4);
  double get _half => _behind < 2 ? 27 : 14 + 11.0 * _behind;

  /// From close by: the table and its chairs fill the picture, and the room is
  /// only at its edges. Everybody stands on 0, and the wall ends at [_wall].
  static const _near = 72.0, _below = 9.0, _wall = -9.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = math.min(
      size.height / _near,
      size.width / (2 * (_half + 26)),
    );
    final wide = (size.width / scale).ceilToDouble();
    final high = (size.height / scale).ceilToDouble();
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(size.width / 2, size.height - _below * scale)
      ..scale(scale)
      ..drawPicture(
        _pictures.of((room, seats, pigment, light, dark, wide, high), (canvas) {
          final ground = switch (room) {
            GroupRoom.tutorial => mixed(pigment, const Color(0xFFFFF6E6), .78),
            GroupRoom.project => mixed(pigment, const Color(0xFFF3DDBF), .52),
            GroupRoom.lab => mixed(pigment, const Color(0xFFF1F6F4), .86),
            GroupRoom.garden => const Color(0xFF8FAE78),
          };
          final p = PlacePaper(canvas, ground, dark: dark);
          _surroundings(
            p,
            Rect.fromLTRB(-wide / 2 - 1, _below - high - 1, wide / 2 + 1, 10),
          );
          _table(p);
        }),
      );
    _putDown(canvas);
    canvas.restore();
  }

  void _surroundings(PlacePaper p, Rect all) {
    if (room == GroupRoom.garden) return _garden(p, all);
    final c = p.canvas, wall = p.wallColor;
    c.drawRect(
      Rect.fromLTRB(all.left, all.top, all.right, _wall),
      Paint()
        ..shader = ui.Gradient.linear(all.topCenter, const Offset(0, _wall), [
          mixed(wall, dark ? const Color(0xFF14142A) : Colors.white, .22),
          wall,
        ]),
    );
    switch (room) {
      case GroupRoom.tutorial:
        _tutorial(p, all);
      case GroupRoom.project:
        _project(p, all);
      case GroupRoom.lab:
        _lab(p, all);
      case GroupRoom.garden:
        break;
    }
    final wood = room != GroupRoom.lab;
    p
      ..lay(
        box(all.left, _wall - 4, all.right, _wall),
        wood ? const Color(0xFFFBF1DE) : const Color(0xFFC9D5D8),
      )
      ..lay(
        box(all.left, _wall, all.right, all.bottom),
        wood ? const Color(0xFFCB9D6C) : const Color(0xFFB9C7CA),
      )
      ..lay(
        box(all.left, _wall, all.right, _wall + 1.2),
        wood ? const Color(0xFFA87B4E) : const Color(0xFF93A6AC),
      );
    final joints = Path();
    for (var x = -210.0; x < 220; x += wood ? 54 : 30) {
      joints
        ..moveTo(x, _wall + 1.2)
        ..lineTo(x * 1.14, all.bottom);
    }
    p.line(
      joints,
      wood ? const Color(0xFFB58756) : const Color(0xFFA5B5BA),
      .7,
    );
  }

  /// Tall windows on one side and the board behind them.
  void _tutorial(PlacePaper p, Rect all) {
    // The next one only where the board leaves room for all of it.
    for (
      var x = all.left + 9;
      x == all.left + 9 || x + 41 < -_half + 18;
      x += 50
    ) {
      _window(p, Rect.fromLTRB(x, all.top + 6, x + 38, -22), bars: true);
    }
    final right = math.max(_half + 8, 44.0);
    p
      ..cut(
        box(-_half + 20, all.top + 5, right, -26, 1.4),
        PlacePaper.wood,
        lift: .5,
      )
      ..lay(
        box(-_half + 22, all.top + 7, right - 2, -28, .8),
        const Color(0xFF3C6B5C),
      );
    // Two boxes, an arrow and a curve in chalk, and no words.
    final x = right - 40, y = all.top + 9;
    const chalk = Color(0xFFF1F3E8);
    p
      ..line(box(x - 14, y + 1, x - 3, y + 7, 1), chalk, 1)
      ..line(box(x + 5, y + 1, x + 14, y + 7, 1), PlacePaper.gold, 1)
      ..line(way([x - 2, y + 4, x + 4, y + 4]), chalk, .9)
      ..line(
        way([x + 19, y + 9, x + 24, y + 3, x + 28, y + 6, x + 35, y]),
        chalk,
        1.1,
      );
    for (var at = right + 22; at < all.right + 8; at += 54) {
      p
        ..cut(oval(at, all.top + 17, 8), PlacePaper.cream, lift: .5)
        ..line(oval(at, all.top + 17, 7.4), PlacePaper.slate, 1.3)
        ..line(
          way([at, all.top + 12.6, at, all.top + 17, at + 3.4, all.top + 19]),
          PlacePaper.slate,
          1.1,
        );
    }
    if (dark) {
      paintGlow(p.canvas, Offset(24, all.top), 120, 54, lampWarm, .34);
    } else {
      p.canvas.drawPath(
        corners([
          -_half + 26, all.top, -_half + 44, all.top, //
          -_half + 14, _wall, -_half - 4, _wall,
        ]),
        Paint()..color = Colors.white.withValues(alpha: .16),
      );
    }
  }

  /// Notes on the wall, a shelf, and the lamp that hangs over the table.
  void _project(PlacePaper p, Rect all) {
    final left = math.min(-_half + 2, -34.0);
    p
      ..cut(
        box(left - 48, all.top + 6, left, -26, 1.6),
        PlacePaper.bark,
        lift: .5,
      )
      ..lay(
        box(left - 46, all.top + 8, left - 2, -28, .8),
        const Color(0xFFD7AE7C),
      );
    for (final (dx, dy, turn, color) in const [
      (7.0, 4.0, -4.0, PlacePaper.gold),
      (20.0, 3.0, 3.0, PlacePaper.cream),
      (33.0, 5.0, -3.0, Color(0xFF9CC7BE)),
      (8.0, 17.0, 3.0, PlacePaper.cream),
      (21.0, 16.0, -3.0, PlacePaper.coral),
      (33.0, 18.0, 4.0, PlacePaper.gold),
    ]) {
      p.turned(left - 46 + dx + 2, all.top + 9 + dy + 4, turn, () {
        p
          ..cut(box(-5, -5, 5, 5, .5), color, lift: .3)
          ..line(
            way([-3, -1.4, 3, -1.4]),
            mixed(color, PlacePaper.navy, .4),
            .8,
          )
          ..line(way([-3, 1.2, 1, 1.2]), mixed(color, PlacePaper.navy, .4), .8);
      });
    }
    // Books and a plant at the other side.
    final shelf = math.max(_half - 2, 32.0), y = all.top + 31;
    p.cut(box(shelf, y, shelf + 62, y + 2.6, .6), PlacePaper.oak, lift: .5);
    for (final (x, wide, high, color) in const [
      (4.0, 5.0, 17.0, PlacePaper.teal),
      (9.4, 4.0, 15.0, PlacePaper.coral),
      (13.8, 6.0, 18.0, PlacePaper.navy),
      (20.2, 4.0, 14.0, PlacePaper.cream),
      (24.6, 5.0, 16.0, PlacePaper.gold),
    ]) {
      p.lay(box(shelf + x, y - high, shelf + x + wide, y, .6), color);
    }
    p
      ..lay(oval(shelf + 41, y - 13, 5, 7), const Color(0xFF5F9A72))
      ..lay(oval(shelf + 47, y - 15, 5, 8), const Color(0xFF7CB185))
      ..lay(oval(shelf + 52, y - 12, 4.4, 6), const Color(0xFF4F8864))
      ..lay(
        corners([
          shelf + 40, y - 8, shelf + 54, y - 8, //
          shelf + 52, y, shelf + 42, y,
        ]),
        PlacePaper.cream,
      );
    const lamp = 4.0;
    final low = all.top + 13;
    p
      ..line(way([lamp, all.top, lamp, low - 7]), PlacePaper.navy, 1)
      ..canvas.drawPath(
        corners([
          lamp - 11, low, lamp + 11, low, //
          lamp + _half + 12, _wall, lamp - _half - 12, _wall,
        ]),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(lamp, low),
            const Offset(lamp, _wall),
            [
              lampNear.withValues(alpha: dark ? .30 : .26),
              lampNear.withValues(alpha: 0),
            ],
          ),
      )
      ..lay(oval(lamp, low, 5, 2.4), lampNear)
      ..cut(
        Path()
          ..moveTo(lamp - 12, low)
          ..quadraticBezierTo(lamp - 10, low - 9, lamp, low - 9)
          ..quadraticBezierTo(lamp + 10, low - 9, lamp + 12, low)
          ..close(),
        PlacePaper.navy,
        lift: .4,
      );
  }

  /// Tiles, a shelf with bottles and a low broad window.
  void _lab(PlacePaper p, Rect all) {
    final tiles = Path();
    for (var y = _wall - 13.0; y > all.top; y -= 9) {
      tiles
        ..moveTo(all.left, y)
        ..lineTo(all.right, y);
    }
    for (var x = -198.0; x < 200; x += 18) {
      tiles
        ..moveTo(x, all.top)
        ..lineTo(x, _wall);
    }
    p.canvas.drawPath(
      tiles,
      Paint()
        ..color = Colors.white.withValues(alpha: dark ? .06 : .5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );
    _window(
      p,
      Rect.fromLTRB(6, all.top + 5, math.max(_half + 38, 80), -30),
      sill: false,
    );
    final right = math.min(-_half + 26, -8.0);
    for (final y in [all.top + 22, all.top + 43]) {
      p.cut(box(right - 78, y, right, y + 2.2, .4), PlacePaper.steel, lift: .5);
      for (var i = 0; i < 6; i++) {
        final x = right - 8 - i * 12.6;
        final color = const [
          PlacePaper.gold,
          PlacePaper.teal,
          Color(0xFFB4648A),
          Color(0xFF7FA3D6),
        ][(i + y.round()) % 4];
        i.isEven
            ? (p
                ..lay(box(x - 3.6, y - 11, x + 3.6, y, 1.2), color)
                ..lay(box(x - 2, y - 14, x + 2, y - 11, .4), PlacePaper.slate))
            : (p
                ..lay(
                  corners([
                    x - 1.6, y - 13, x + 1.6, y - 13, x + 1.6, y - 8, //
                    x + 5, y, x - 5, y, x - 1.6, y - 8,
                  ]),
                  const Color(0xFFE4F1F2),
                )
                ..lay(
                  corners([x + 3, y - 4, x + 5, y, x - 5, y, x - 3, y - 4]),
                  color,
                ));
      }
    }
    if (dark) paintGlow(p.canvas, Offset(0, all.top), 150, 50, lampNear, .30);
  }

  /// The mountain over the lawn, and a tree that keeps the sun off.
  void _garden(PlacePaper p, Rect all) {
    final c = p.canvas;
    _view(c, all, -23, math.max(all.width * .86, 170));
    final lawn = light.on(const Color(0xFF9DBB80));
    c
      ..drawRect(
        Rect.fromLTRB(all.left, -17, all.right, all.bottom),
        Paint()..color = lawn,
      )
      // The shade of the tree.
      ..drawOval(
        Rect.fromCenter(
          center: Offset(all.right - 60, -1),
          width: 190,
          height: 20,
        ),
        Paint()..color = Colors.black.withValues(alpha: dark ? .16 : .10),
      );
    final trunk = all.right - 15;
    p
      ..cut(
        Path()
          ..moveTo(trunk - 5, all.top)
          ..quadraticBezierTo(trunk - 3, -30, trunk - 9, -7)
          ..lineTo(trunk + 9, -7)
          ..quadraticBezierTo(trunk + 5, -30, trunk + 6, all.top)
          ..close(),
        light.on(const Color(0xFF7B5638)),
        lift: .5,
      )
      ..line(
        way([trunk, -34, trunk - 16, all.top + 8]),
        light.on(const Color(0xFF7B5638)),
        3.4,
      );
    for (final (dx, dy, rx, ry, color) in const [
      (-62.0, 0.0, 22.0, 9.0, Color(0xFF4E8A5E)),
      (-36.0, 3.0, 26.0, 12.0, Color(0xFF3F7A55)),
      (-8.0, 5.0, 28.0, 15.0, Color(0xFF4E8A5E)),
      (14.0, 2.0, 22.0, 17.0, Color(0xFF3F7A55)),
      (-48.0, -1.0, 20.0, 8.0, Color(0xFF69A472)),
      (-20.0, -1.0, 24.0, 9.0, Color(0xFF69A472)),
    ]) {
      p.lay(oval(trunk + dx, all.top + dy, rx, ry), light.on(color));
    }
    if (!dark) return;
    // A string of lamps for those who stay.
    final from = Offset(all.left, all.top + 6),
        to = Offset(trunk, all.top + 14);
    Offset at(double t) =>
        Offset.lerp(from, to, t)! + Offset(0, 26 * t * (1 - t) * 1.6);
    p.line(
      Path()
        ..moveTo(from.dx, from.dy)
        ..addPolygon([for (var i = 0; i <= 20; i++) at(i / 20)], false),
      PlacePaper.navy,
      .8,
    );
    for (var i = 1; i < 9; i++) {
      final lamp = at(i / 9) + const Offset(0, 1.6);
      paintGlow(c, lamp, 17, 17, lampWarm, .4);
      c.drawCircle(lamp, 1.8, Paint()..color = lampNear);
    }
  }

  /// The sky of this minute in [at], and the mountain with its foot on
  /// [horizon].
  void _view(Canvas c, Rect at, double horizon, double wide) {
    final sky = light.sky;
    final high = wide * 21 / 104;
    c
      ..drawRect(
        at,
        Paint()
          ..shader = ui.Gradient.linear(
            at.topCenter,
            Offset(at.center.dx, horizon),
            [sky.top, sky.mid, sky.bottom],
            const [0, .5, 1],
          ),
      )
      ..save()
      ..translate(at.center.dx - wide * .5, horizon - high)
      ..scale(wide / MountainRelief.width, high / MountainRelief.height)
      ..drawPicture(MountainRelief.on(mixed(sky.ridge, sky.bottom, .3)).bright)
      ..restore()
      ..drawRect(
        Rect.fromLTRB(at.left, horizon - .5, at.right, at.bottom),
        Paint()
          ..color = mixed(
            light.on(const Color(0xFF7F9F6D)),
            sky.ridge,
            dark ? .5 : 0,
          ),
      );
    final trees = PaperTrees();
    for (var x = at.left + 6; x < at.right; x += 31) {
      trees.bush(x, horizon + 3, 24, 8, x.round().abs() % 9);
    }
    trees.paint(c, light, far: .15);
  }

  void _window(PlacePaper p, Rect at, {bool bars = false, bool sill = true}) {
    const frame = Color(0xFFFFF8E9);
    p.cut(
      box(at.left - 3, at.top - 3, at.right + 3, at.bottom + 3, 1.4),
      frame,
      lift: .5,
    );
    p.canvas
      ..save()
      ..clipRect(at);
    _view(p.canvas, at, at.bottom - 6, math.max(at.width * 1.4, 82));
    p.canvas.restore();
    final x = at.center.dx;
    p.lay(box(x - 1, at.top, x + 1, at.bottom), frame);
    if (bars) {
      p.lay(box(at.left, at.top + 14, at.right, at.top + 15.6), frame);
    }
    if (sill) {
      p.cut(
        box(at.left - 6, at.bottom + 2, at.right + 6, at.bottom + 5, .8),
        const Color(0xFFFFFCF3),
        lift: .4,
      );
    }
  }

  void _table(PlacePaper p) {
    final half = _half;
    Color? jacket(int seat) =>
        seat < seats!.taken ? _jackets[(seat - 1) % _jackets.length] : null;
    double across(int i, int of) =>
        of == 1 ? 0 : (i / (of - 1) - .5) * 2 * (half - 13);

    p.shadow(-half - (_chairs > 0 ? 18 : 0), half + (_chairs > 1 ? 18 : 2));
    for (var i = 0; i < _behind; i++) {
      _facing(p, across(i, _behind), jacket(i + 2));
    }
    _top(p, half);
    _onTable(p, half);
    if (_chairs > 0) _side(p, -half - 6, 1, null);
    if (_chairs > 1) _side(p, half + 6, -1, jacket(1));
    for (var i = 6; i < _chairs; i++) {
      _fromBehind(p, _chairs == 7 ? 0 : (i - 6.5) * 34, jacket(i));
    }
  }

  /// The table itself: long, round, a bench of the lab, or planks.
  void _top(PlacePaper p, double half) {
    final (color, edge) = switch (room) {
      GroupRoom.lab => (const Color(0xFFF4F6F3), const Color(0xFFA9B8BE)),
      GroupRoom.garden => (const Color(0xFFC79C6E), const Color(0xFF8D6340)),
      _ => (PlacePaper.oak, PlacePaper.bark),
    };
    final leg = room == GroupRoom.lab ? PlacePaper.steel : edge;
    final top = room == GroupRoom.project
        ? (Path()..addOval(Rect.fromLTRB(-half, -29, half, -15)))
        : corners([-half + 9, -28, half - 9, -28, half, -17, -half, -17]);
    if (room == GroupRoom.project) {
      p
        ..line(way([0, -18, 0, -2]), leg, 4)
        ..line(way([-13, 0, 0, -4, 13, 0]), leg, 3);
    } else {
      final out = room == GroupRoom.garden ? 7.0 : 0.0;
      p
        ..line(way([-half + 8, -16, -half + 8 - out, 0]), leg, 3)
        ..line(way([half - 8, -16, half - 8 + out, 0]), leg, 3);
      if (room == GroupRoom.garden) {
        p.line(way([-half + 5, -7, half - 5, -7]), leg, 2.4);
      }
    }
    p
      ..lay(top.shift(const Offset(0, 2.8)), edge)
      ..lay(top, color);
    if (room == GroupRoom.garden) {
      p
        ..line(way([-half + 6, -24.6, half - 6, -24.6]), edge, .8)
        ..line(way([-half + 3, -21, half - 3, -21]), edge, .8);
    }
    p.light(
      top,
      corners([-half, -32, -half * .2, -32, -half * .55, -10, -half, -10]),
      .16,
    );
  }

  /// A laptop, and with more room a page and a mug. Glass in the lab.
  void _onTable(PlacePaper p, double half) {
    if (room == GroupRoom.lab) {
      final x = half * .46;
      p
        ..lay(
          corners([
            x - 2, -40, x + 2, -40, x + 2, -34, //
            x + 7.4, -23, x - 7.4, -23, x - 2, -34,
          ]),
          const Color(0xFFDDEFF1),
        )
        ..lay(
          corners([x + 4.4, -29, x + 7.4, -23, x - 7.4, -23, x - 4.4, -29]),
          PlacePaper.coral,
        )
        ..lay(box(x - 3, -41.4, x + 3, -39.6, .8), PlacePaper.steel);
    }
    final x = -half * .26;
    p
      ..lay(
        corners([x - 8, -34.6, x + 8, -34.6, x + 9, -24, x - 9, -24]),
        PlacePaper.navy,
      )
      ..lay(
        corners([
          x - 6.6,
          -33.2,
          x + 6.6,
          -33.2,
          x + 7.4,
          -25.4,
          x - 7.4,
          -25.4,
        ]),
        const Color(0xFFCFE2F2),
      )
      ..lay(
        corners([x - 9, -24, x + 9, -24, x + 11, -21.4, x - 11, -21.4]),
        PlacePaper.steel,
      );
    final mug = half * .5;
    if (room != GroupRoom.lab) {
      p
        ..line(bow(mug + 3.4, -25.6, 1.7, -80, 160), PlacePaper.coral, 1.1)
        ..lay(box(mug - 3, -29, mug + 3, -22.4, 1.1), PlacePaper.coral);
    }
    if (half < 40) return;
    final page = half * .16;
    p
      ..lay(
        corners([
          page - 6,
          -24.8,
          page + 6,
          -25.2,
          page + 8,
          -20,
          page - 6,
          -19.6,
        ]),
        PlacePaper.cream,
      )
      ..line(way([page - 4, -23.2, page + 3, -23.4]), PlacePaper.straw, .8)
      ..line(way([page - 4, -21.4, page + 4, -21.6]), PlacePaper.straw, .8);
  }

  /// Behind the table: only the back of the chair is to be seen.
  void _facing(PlacePaper p, double x, Color? jacket) {
    final back = box(x - 7.6, -42, x + 7.6, -22, 3.6);
    p
      ..cut(back, PlacePaper.wood, lift: .3)
      ..line(way([x - 3.6, -37, x - 3.6, -24]), PlacePaper.bark, 1.1)
      ..line(way([x + 3.6, -37, x + 3.6, -24]), PlacePaper.bark, 1.1);
    if (jacket == null) return;
    final cloth = Path()
      ..moveTo(x - 6, -44)
      ..quadraticBezierTo(x, -45.6, x + 6, -44)
      ..quadraticBezierTo(x + 10, -43, x + 10.4, -37)
      ..lineTo(x + 11, -20)
      ..lineTo(x - 11, -20)
      ..lineTo(x - 10.4, -37)
      ..quadraticBezierTo(x - 10, -43, x - 6, -44)
      ..close();
    p
      ..cut(cloth, jacket, lift: .3)
      ..side(cloth, x + 5.4)
      // It hangs open, with its lining to the front.
      ..lay(
        corners([x - 3.4, -44.6, x + 3.4, -44.6, x, -31]),
        mixed(jacket, Colors.black, .3),
      )
      ..line(way([x, -31, x, -20]), mixed(jacket, Colors.black, .3), 1);
  }

  /// From the side, at an end of the table.
  void _side(PlacePaper p, double x, double turn, Color? jacket) {
    p.canvas
      ..save()
      ..translate(x, 0)
      ..scale(turn, 1);
    final back = Path()
      ..moveTo(-16, -50)
      ..quadraticBezierTo(-13, -53, -10.4, -50)
      ..lineTo(-6.6, -24)
      ..lineTo(-11.6, -24)
      ..close();
    final seat = box(-12, -25, 15, -20.6, 2);
    p
      ..line(way([-9, -21, -13, 0]), PlacePaper.bark, 2.4)
      ..line(way([12, -21, 15, 0]), PlacePaper.bark, 2.4)
      ..line(way([-3, -21, -5, -1]), const Color(0xFF75502F), 2)
      ..line(way([7, -21, 9, -1]), const Color(0xFF75502F), 2)
      ..cut(back, PlacePaper.wood, lift: .3)
      ..cut(seat, PlacePaper.wood, lift: .3)
      ..shade(seat, box(-20, -22.4, 20, -18), .14);
    if (jacket != null) {
      final cloth = Path()
        ..moveTo(-17.6, -50)
        ..quadraticBezierTo(-13.4, -55.4, -8.4, -50)
        ..lineTo(-4, -27)
        ..lineTo(-9, -26)
        ..lineTo(-10, -13)
        ..lineTo(-19.6, -14.6)
        ..close();
      p
        ..cut(cloth, jacket, lift: .3)
        ..shade(cloth, corners([-30, -60, -15, -60, -13, -10, -30, -10]), .13)
        // A sleeve.
        ..line(
          way([-12.8, -45, -11.4, -22]),
          mixed(jacket, Colors.black, .22),
          1.2,
        );
    }
    p.canvas.restore();
  }

  /// In front of the table, with its back to whoever looks.
  void _fromBehind(PlacePaper p, double x, Color? jacket) {
    final back = box(x - 8.4, -31, x + 8.4, -10, 3.6);
    p
      ..line(way([x - 6.6, -10, x - 7.6, 6]), PlacePaper.bark, 2.3)
      ..line(way([x + 6.6, -10, x + 7.6, 6]), PlacePaper.bark, 2.3)
      ..cut(back, PlacePaper.wood, lift: .4)
      ..line(way([x - 4, -26, x - 4, -12]), PlacePaper.bark, 1.1)
      ..line(way([x + 4, -26, x + 4, -12]), PlacePaper.bark, 1.1);
    if (jacket == null) return;
    final cloth = Path()
      ..moveTo(x - 6, -33)
      ..quadraticBezierTo(x, -34.8, x + 6, -33)
      ..quadraticBezierTo(x + 11, -32, x + 11.6, -26)
      ..lineTo(x + 12.4, -5)
      ..lineTo(x - 12.4, -5)
      ..lineTo(x - 11.6, -26)
      ..quadraticBezierTo(x - 11, -32, x - 6, -33)
      ..close();
    final fold = mixed(jacket, Colors.black, .22);
    p
      ..cut(cloth, jacket, lift: .4)
      ..side(cloth, x + 6)
      ..line(way([x - 8, -27, x - 8.6, -5]), fold, 1.1)
      ..line(way([x + 8, -27, x + 8.6, -5]), fold, 1.1);
  }

  /// The bag comes down from the shoulder and settles once. Without chairs in
  /// the picture it stands beside the table.
  void _putDown(Canvas c) {
    if (bag < .4) return;
    final fall = Curves.bounceOut.transform(math.min(1, (bag - .4) / .6));
    final chair = _chairs > 0;
    c
      ..save()
      ..translate(
        chair ? -_half - 2.4 : -_half - 12,
        (chair ? -24.6 : 3) - 22 * (1 - fall),
      )
      ..scale(chair ? .74 : .9);
    paintBackpack(StartPaper(c, light));
    c.restore();
  }

  @override
  bool shouldRepaint(GroupTablePainter old) =>
      old.room != room ||
      old.seats != seats ||
      old.pigment != pigment ||
      old.light != light ||
      old.dark != dark ||
      old.bag != bag;
}
