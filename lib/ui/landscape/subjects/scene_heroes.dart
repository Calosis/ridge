import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'building_subjects.dart';
import 'health_subjects.dart';
import 'number_subjects.dart';
import 'people_subjects.dart';
import 'scene_paper.dart';
import 'scene_things.dart' show way;
import 'science_subjects.dart';
import 'work_subjects.dart';
import 'world_subjects.dart';

/// The large thing in front of each scene. It stands at 0, 0, is about 80 high,
/// and brings its own stand if it would not stay up by itself.

const _cream = SubjectPaper.cream, _linen = SubjectPaper.linen;
const _straw = SubjectPaper.straw;
const _navy = SubjectPaper.navy, _slate = SubjectPaper.slate;
const _gold = SubjectPaper.gold, _amber = SubjectPaper.amber;
const _coral = SubjectPaper.coral, _sky = SubjectPaper.sky;
const _mint = SubjectPaper.mint, _leaf = SubjectPaper.leaf;
const _steel = Color(0xFFAEBBC8);

// --- From the small pictures, which stand well by themselves ---------------

final storeAndPhone = SceneThing.of(
  paintStoreAndPhone,
  foot: 51.6,
  half: 23,
  shadow: 34,
);
final flowSheet = SceneThing.onEasel(paintFlowSheet);
final spiralSheet = SceneThing.onEasel(paintSpiral);
final solid = SceneThing.of(paintSolid, foot: 49, size: 1.8, half: 22);
final bellOfBlocks = SceneThing.of(paintBell, foot: 50.4, size: 1.55, half: 29);
final scatterSheet = SceneThing.onEasel(paintScatter);
final pinBoard = SceneThing.of(
  paintPinBoard,
  foot: 55,
  size: 1.55,
  half: 22,
  shadow: 30,
);
final cradle = SceneThing.of(
  paintCradle,
  foot: 52,
  size: 1.6,
  half: 28,
  shadow: 42,
);
final microscope = SceneThing.of(
  paintMicroscope,
  foot: 53,
  size: 1.6,
  half: 21,
  middle: 32,
  shadow: 28,
);
final globe = SceneThing.of(
  paintGlobe,
  foot: 55,
  size: 1.6,
  half: 23,
  shadow: 18,
);
final monitor = SceneThing.of(
  paintHeartbeat,
  foot: 52,
  size: 1.6,
  half: 26,
  shadow: 36,
);
final medicine = SceneThing.of(
  paintMedicine,
  foot: 53,
  size: 1.6,
  half: 24,
  shadow: 30,
);
final inkBlot = SceneThing.onEasel(paintInkBlot);
final ledger = SceneThing.onStand(paintLedger);
final coins = SceneThing.of(
  paintCoins,
  foot: 54,
  size: 1.6,
  half: 26,
  shadow: 34,
);
final bag = SceneThing.of(paintBag, foot: 53, size: 1.6, half: 26, shadow: 38);
final notesBoard = SceneThing.onEasel(paintNotes, board: _cream);
final statutes = SceneThing.of(
  paintLawBooks,
  foot: 52,
  size: 1.6,
  half: 27,
  shadow: 38,
);
final contract = SceneThing.onStand(paintContract, foot: 55);
final hourglass = SceneThing.of(
  paintHourglass,
  foot: 55,
  size: 1.6,
  half: 20,
  shadow: 26,
);
final ballotBox = SceneThing.of(
  paintBallot,
  foot: 54,
  size: 1.6,
  half: 25,
  shadow: 34,
);
final schoolBoard = SceneThing.of(
  paintBoard,
  foot: 55,
  size: 1.6,
  half: 28,
  shadow: 30,
);
final grandPiano = SceneThing.of(paintPiano, foot: 53, size: 1.8, half: 28);
final marketStall = SceneThing.of(
  paintStall,
  foot: 53,
  size: 1.7,
  half: 26,
  shadow: 40,
);

/// A triangle that cannot be, on a plinth all the same.
final impossible = SceneThing(34, 34, (p) {
  p
    ..shadow(-26, 26)
    ..cut(box(-27, -4, 27, .6, 1), _linen)
    ..cut(box(-23, -19, 23, -4), _cream)
    ..shade(box(-23, -19, 23, -4), box(10, -20, 24, -3), .1)
    ..cut(box(-26, -22.4, 26, -18.6, 1), _cream)
    ..at(-30 * 1.42, -22 - 48.4 * 1.42, 1.42, () => paintImpossible(p));
});

/// A head, and what goes on in it.
final bust = SceneThing(32, 34, (p) {
  p
    ..shadow(-20, 20)
    ..at(-27 * 1.34, -9 - 60 * 1.34, 1.34, () => paintMind(p))
    ..cut(box(-20, -10, 20, -4.4, 1.6), _amber)
    ..cut(box(-24, -5, 24, .6, 1.6), _gold);
});

/// What two people say, on boards with a foot.
final talkBoards = SceneThing(40, 40, (p) {
  p
    ..shadow(-34, -12)
    ..shadow(8, 30)
    ..cut(box(-26, -50, -22, -1), ScenePaper.wood)
    ..cut(box(16, -26, 20, -1), ScenePaper.wood)
    ..cut(box(-35, -4, -13, .6, 1.8), ScenePaper.woodLight)
    ..cut(box(7, -4, 29, .6, 1.8), ScenePaper.woodLight)
    ..at(-45, -94, 1.5, () => paintTalk(p));
});

/// Two wheels in a stand, so that one turns the other.
final gears = SceneThing(42, 42, (p) {
  p
    ..shadow(-36, 36, 0, 26)
    ..cut(corners([-14, -32, 3, -32, 8, -4, -19, -4]), _slate)
    ..cut(corners([17, -62, 25, -62, 29, -4, 13, -4]), _slate)
    ..cut(box(-40, -6, 40, .6, 1.8), _steel)
    ..at(-26 * 1.42 - 5, -34 - 38 * 1.42 + 38 * .0, 1.42, () => paintWheels(p));
});

/// A large screen on its foot, and what is on it in [show], 104 by 60.
void _screen(ScenePaper p, void Function() show) {
  p
    ..shadow(-20, 20, 0)
    ..cut(corners([-6, -20, 6, -20, 8, -2, -8, -2]), const Color(0xFF8C9BB0))
    ..cut(box(-21, -3.4, 21, .6, 1.8), const Color(0xFFB8C3D0))
    ..cut(box(-55.5, -83, 55.5, -14.5, 3.6), const Color(0xFF26364C), lift: 1.8)
    ..canvas.save()
    ..canvas.clipRRect(
      RRect.fromLTRBR(-52, -79.6, 52, -18.4, const Radius.circular(1.4)),
    );
  p
    ..fill(-53, -80, 53, -18, const Color(0xFF111D30))
    ..canvas.translate(-52, -79.6);
  show();
  p
    ..canvas.translate(52, 79.6)
    ..area(
      corners([-53, -81, -10, -81, -46, -17, -53, -17]),
      Colors.white.withValues(alpha: .045),
    )
    ..canvas.restore();
  // The keys in front of it, and the mouse.
  p
    ..cut(corners([-29, 0, 23, 0, 27, 6.4, -33, 6.4]), _linen, lift: .7)
    ..cut(oval(36, 4, 4.4, 2.8), _linen, lift: .7);
  final keys = Path();
  for (final (y, l, r) in const [(1.5, -27.0, 21.5), (3.7, -28.6, 23.0)]) {
    for (var x = l; x < r; x += 3.5) {
      keys.addRect(Rect.fromLTWH(x, y, 2.5, 1.2));
    }
  }
  p.lay(keys, const Color(0xFFB59F78));
}

/// Computing: work on a program.
const codeOnScreen = SceneThing(56, 56, _codeScreen);

void _codeScreen(ScenePaper p) => _screen(p, () {
  p
    ..fill(0, 0, 23, 62, const Color(0xFF1B2A42))
    ..fill(0, 0, 104, 6.4, const Color(0xFF24354F));
  for (final (i, color) in const [_coral, _gold, _mint].indexed) {
    p.dot(4 + i * 4.4, 3.2, 1.3, color);
  }
  for (final (i, (l, long)) in const [
    (4.0, 12.0),
    (7.0, 10.0),
    (7.0, 13.0),
    (7.0, 8.0),
    (4.0, 11.0),
    (7.0, 12.0),
    (7.0, 9.0),
  ].indexed) {
    final y = 13.0 + i * 6.2;
    p.line(
      way([l, y, l + long, y]),
      i == 2 ? _cream : const Color(0xFF4F6687),
      1.9,
    );
  }
  const code = [
    [(0.0, 9.0, _coral), (12.0, 15.0, _sky), (30.0, 5.0, _cream)],
    [(5.0, 8.0, _coral), (16.0, 11.0, _cream), (30.0, 12.0, _mint)],
    [(10.0, 14.0, _sky), (27.0, 8.0, _gold), (38.0, 9.0, _cream)],
    [(10.0, 6.0, _coral), (19.0, 21.0, _mint)],
    [(10.0, 18.0, _cream), (31.0, 6.0, _gold)],
    [(5.0, 11.0, _coral)],
    [(5.0, 16.0, _sky), (24.0, 20.0, _cream)],
    [(0.0, 7.0, _coral), (10.0, 13.0, _gold)],
  ];
  for (final (i, parts) in code.indexed) {
    final y = 12.4 + i * 6.1;
    for (final (from, long, color) in parts) {
      p.line(way([31 + from, y, 31 + from + long, y]), color, 2.3);
    }
  }
  // What it draws, in a window of its own.
  p
    ..lay(box(79, 34, 101, 57, 1.6), const Color(0xFF2A3E5C))
    ..line(way([82, 52, 87, 46, 91, 49, 98, 38]), _gold, 1.9);
});

/// And how it is thought out.
const treeOnScreen = SceneThing(56, 56, _treeScreen);

void _treeScreen(ScenePaper p) => _screen(p, () {
  const at = [
    Offset(52, 12),
    Offset(31, 28),
    Offset(73, 28),
    Offset(20, 45),
    Offset(42, 45),
    Offset(62, 45),
    Offset(84, 45),
  ];
  for (var i = 1; i < at.length; i++) {
    final from = at[(i - 1) ~/ 2];
    p.line(
      way([from.dx, from.dy, at[i].dx, at[i].dy]),
      i == 2 || i == 5 ? _gold : const Color(0xFF5C7597),
      i == 2 || i == 5 ? 2.2 : 1.6,
    );
  }
  for (final (i, point) in at.indexed) {
    final color = switch (i) {
      0 || 2 => _gold,
      5 => _coral,
      1 => _sky,
      _ => _mint,
    };
    p
      ..dot(point.dx, point.dy, i == 0 ? 6 : 5.2, color)
      ..dot(point.dx - 1.4, point.dy - 1.6, 1.4, _cream);
  }
  for (final x in const [12.0, 92.0]) {
    p.line(way([x - 6, 57, x + 6, 57]), const Color(0xFF3A5070), 1.6);
  }
});

/// A board with a chip, held upright to be worked on.
const chipBoard = SceneThing(55, 55, _board);

void _board(ScenePaper p) {
  const green = Color(0xFF2F7A62), light = Color(0xFF45967B);
  p
    ..shadow(-46, 48, 0, 26)
    ..cut(box(-54, -5, 54, .6, 1.8), _navy)
    ..cut(box(-50, -34, -44, -3, 1.4), _slate)
    ..cut(box(44, -34, 50, -3, 1.4), _slate);
  final board = box(-46, -82, 46, -8, 3);
  p
    ..cut(board, green, lift: 1.6)
    ..light(board, corners([-46, -82, 8, -82, -30, -8, -46, -8]), .06);
  final tracks = Path(), pads = Path();
  for (var i = 0; i < 6; i++) {
    final y = -61.0 + i * 6.4, x = -16.0 + i * 6.4;
    final out = (i - 2.5) * 3.6;
    tracks
      ..moveTo(-20, y)
      ..lineTo(-27, y)
      ..lineTo(-31, y + out * .6)
      ..lineTo(-39, y + out * .6)
      ..moveTo(20, y)
      ..lineTo(26, y)
      ..lineTo(30, y + out * .6)
      ..lineTo(40, y + out * .6);
    if (i > 0) {
      tracks
        ..moveTo(x, -65)
        ..lineTo(x, -70)
        ..lineTo(x + out * .7, -74)
        ..moveTo(x, -25)
        ..lineTo(x, -20)
        ..lineTo(x + out * .7, -15);
      pads
        ..addOval(
          Rect.fromCircle(center: Offset(x + out * .7, -74), radius: 1.7),
        )
        ..addOval(
          Rect.fromCircle(center: Offset(x + out * .7, -15), radius: 1.7),
        );
    }
    for (final end in [-39.0, 40.0]) {
      pads.addOval(
        Rect.fromCircle(center: Offset(end, y + out * .6), radius: 1.8),
      );
    }
  }
  p
    ..line(tracks, _gold, 1.4)
    ..lay(pads, const Color(0xFFFFD98A));
  for (final (l, t, r, b, color) in const [
    (-42.0, -79.0, -28.0, -73.0, _linen),
    (28.0, -79.0, 42.0, -70.0, _slate),
    (-42.0, -19.0, -30.0, -12.0, _navy),
    (31.0, -20.0, 42.0, -12.0, _coral),
  ]) {
    p
      ..cut(box(l, t, r, b, 1), color, lift: .7)
      ..light(box(l, t, r, b, 1), box(l, t, r, t + 1.4), .3);
  }
  final legs = Path();
  for (var i = 0; i < 6; i++) {
    final along = -16.0 + i * 6.4;
    legs
      ..addRect(Rect.fromLTWH(-23, -45 + along - 1.3, 46, 2.6))
      ..addRect(Rect.fromLTWH(along - 1.3, -68, 2.6, 46));
  }
  p
    ..cut(legs, _cream, lift: .6)
    ..cut(box(-20, -65, 20, -25, 2.4), _navy, lift: 1.2)
    ..lay(box(-17.6, -62.6, 17.6, -27.4, 1.4), const Color(0xFF22344F))
    ..cut(box(-9.4, -54.4, 9.4, -35.6, 1.6), _cream, lift: .8)
    ..lay(box(-6, -51, 6, -39, 1), _gold)
    ..shade(box(-6, -51, 6, -39, 1), corners([6, -51, 6, -39, -6, -39]), .14)
    ..lay(oval(-13.6, -58.8, 1.3), light);
}

/// Finance: what prices did, on the screen of a trading desk.
const pricesOnScreen = SceneThing(56, 56, _pricesOnScreen);

void _pricesOnScreen(ScenePaper p) => _screen(p, () {
  p.fill(0, 0, 104, 7, const Color(0xFF24354F));
  for (final y in const [18.0, 30.0, 42.0]) {
    p.fill(4, y, 100, y + .7, const Color(0xFF22344F));
  }
  for (final (i, (low, high, up)) in const [
    (50.0, 36.0, true),
    (47.0, 33.0, true),
    (49.0, 38.0, false),
    (43.0, 27.0, true),
    (37.0, 23.0, true),
    (39.0, 28.0, false),
    (45.0, 33.0, false),
    (38.0, 22.0, true),
    (31.0, 15.0, true),
  ].indexed) {
    final x = 10.0 + i * 10.5, color = up ? _mint : _coral;
    p
      ..line(way([x, low + 3, x, high - 3]), color, 1.1)
      ..lay(box(x - 2.7, high, x + 2.7, low, .7), color);
  }
  p.line(way([4, 53, 24, 50, 45, 45, 66, 44, 84, 36, 100, 25]), _gold, 1.5);
});

/// A pair of compasses, wide open on the table, as for a blackboard.
const compasses = SceneThing(30, 30, _compasses);

void _compasses(ScenePaper p) {
  p.shadow(-22, 24, 0, 26);
  void leg(double foot, Color color, {required bool chalk}) {
    p.canvas
      ..save()
      ..translate(0, -66)
      ..rotate(-math.atan2(foot, 66));
    final long = math.sqrt(foot * foot + 66 * 66);
    final wood = corners([-4.6, 0, 4.6, 0, 3, long - 13, -3, long - 13]);
    p
      ..cut(wood, color, lift: 1.4)
      ..shade(wood, box(1, -2, 6, long), .12);
    if (chalk) {
      p
        ..cut(box(-4, long - 17, 4, long - 9, 1), _navy)
        ..lay(box(-2.4, long - 9, 2.4, long, 1), _coral);
    } else {
      p
        ..cut(box(-4, long - 17, 4, long - 11, 1), _navy)
        ..lay(corners([-1.5, long - 11, 1.5, long - 11, 0, long]), _steel);
    }
    p.canvas.restore();
  }

  leg(25, _cream, chalk: true);
  leg(-25, _cream, chalk: false);
  p
    ..cut(box(-3, -84, 3, -70, 2.4), _navy)
    ..cut(oval(0, -67, 9.6), _gold, lift: 1.4)
    ..shade(oval(0, -67, 9.6), oval(3, -64, 9), .1)
    ..dot(0, -67, 3.6, _navy);
}

/// The spiral of a living cell, on the stand of a model.
const helix = SceneThing(26, 26, _helix);

void _helix(ScenePaper p) {
  p
    ..shadow(-20, 20, 0, 26)
    ..cut(box(-22, -5, 22, .6, 2), _navy)
    ..cut(box(-14, -9, 14, -4.4, 1.6), _slate)
    ..lay(box(-1.4, -88, 1.4, -8), _steel);
  const top = -86.0, foot = -13.0, half = 17.0, turns = 1.55;
  double turn(double y) => (y - top) / (foot - top) * turns * 2 * math.pi + .5;
  void strand(double shift, Color color, {required bool near}) {
    Path? piece;
    void end() {
      if (piece != null) p.strip(piece!, color, 6, lift: near ? .9 : .3);
      piece = null;
    }

    for (var y = top; y <= foot; y += .5) {
      final a = turn(y) + shift, x = math.sin(a) * half;
      if (math.cos(a) > 0 == near) {
        if (piece == null) {
          piece = Path()..moveTo(x, y);
        } else {
          piece!.lineTo(x, y);
        }
      } else {
        end();
      }
    }
    end();
  }

  strand(0, _amber, near: false);
  strand(math.pi, _linen, near: false);
  const pairs = [
    (_coral, _sky),
    (_mint, _navy),
    (_sky, _coral),
    (_navy, _mint),
  ];
  for (final (i, y) in [for (var y = top + 3; y < foot; y += 5.2) y].indexed) {
    final x = math.sin(turn(y)) * (half - 1);
    if (x.abs() < 4.4) continue;
    final (one, other) = pairs[i % 4];
    p
      ..line(way([x, y, 0, y]), one, 2.7, round: false)
      ..line(way([0, y, -x, y]), other, 2.7, round: false);
  }
  strand(0, _gold, near: true);
  strand(math.pi, _cream, near: true);
}

/// A fern that grows under glass.
const fernUnderGlass = SceneThing(30, 30, _fern);

void _fern(ScenePaper p) {
  p
    ..shadow(-28, 28, 0, 26)
    ..cut(box(-30, -7, 30, .6, 2.4), ScenePaper.wood)
    ..lay(box(-26, -10.6, 26, -6.6, 2), ScenePaper.woodLight);
  final dome = Path()
    ..moveTo(-24, -10.6)
    ..lineTo(-24, -56)
    ..cubicTo(-24, -90, 24, -90, 24, -56)
    ..lineTo(24, -10.6)
    ..close();
  glass(p, dome, .2);
  p.within(dome, () {
    p
      ..lay(oval(0, -10, 18, 7), const Color(0xFF6B4636))
      ..lay(oval(-6, -12, 7, 3), const Color(0xFF7FA25E));
    for (final (turn, long, color) in const [
      (-46.0, 40.0, _leaf),
      (45.0, 42.0, _leaf),
      (-22.0, 54.0, Color(0xFF5BA777)),
      (21.0, 52.0, Color(0xFF4B9670)),
      (0.0, 62.0, _mint),
    ]) {
      p.turned(0, -13, turn, () {
        final leaves = Path();
        for (var y = 8.0; y < long; y += 4.4) {
          final size = 9.6 * math.sin(math.pi * (.16 + .84 * y / long)) + 1.4;
          for (final side in const [-1.0, 1.0]) {
            leaves
              ..moveTo(0, -y)
              ..quadraticBezierTo(side * size * .5, -y - 5, side * size, -y - 4)
              ..quadraticBezierTo(side * size * .5, -y + .6, 0, -y + 1.4)
              ..close();
          }
        }
        p
          ..lay(leaves, color)
          ..line(way([0, 0, 0, -long]), color, 1.3);
      });
    }
  });
  p
    ..rule(dome, p.own(_cream), 1.8)
    ..rule(
      Path()
        ..moveTo(-18, -24)
        ..lineTo(-18, -55)
        ..quadraticBezierTo(-17, -66, -11, -72),
      Colors.white.withValues(alpha: .6),
      2.2,
    )
    ..cut(oval(0, -84.4, 3.4), _cream);
}

/// White light goes in and all colours come out. The beam comes from the sun
/// in the window, wherever that is.
const prism = SceneThing(42, 42, _prism);

void _prism(ScenePaper p) {
  const colors = [
    Color(0xFFE4604E),
    Color(0xFFF2994A),
    Color(0xFFF7D154),
    Color(0xFF7CC48D),
    Color(0xFF6FB0E6),
    Color(0xFF9A86DB),
  ];
  const top = -86.0, foot = -11.0, half = 43.0;
  Offset side(double y, double way) =>
      Offset(way * (y - top) / (foot - top) * half * p.sense, y);
  final body = corners([0, top, half, foot, -half, foot]);
  p
    ..shadow(-30, 30)
    ..cut(box(-30, -5, 30, .6, 1.8), _navy)
    ..cut(box(-22, -11, 22, -4.6, 1.2), _slate);
  final into = side(-46, -1);
  // To the edge of the picture, on the wall and over the table.
  final far = (p.flip ? -p.lead : p.wide - p.lead) + 4 * p.sense;
  final sun = p.sunFrom - Offset(p.lead, ScenePaper.stand);
  p
    ..line(way([sun.dx, sun.dy, into.dx, into.dy]), _cream, 3)
    ..area(body, Colors.white.withValues(alpha: p.dark ? .14 : .26));
  final spread = far.abs() < 70 ? 5.4 : 5.4 + (far.abs() - 70) * .035;
  final fall = -50 + (far.abs() - 40) * .14;
  for (final (i, color) in colors.indexed) {
    final a = side(-55 + i * 2.2, 1), b = side(-52.8 + i * 2.2, 1);
    p
      ..canvas.drawPath(
        Path()..addPolygon([into, a, b], true),
        Paint()..color = p.own(color).withValues(alpha: .6),
      )
      ..lay(
        Path()..addPolygon([
          a,
          Offset(far, fall + i * spread),
          Offset(far, fall + (i + 1) * spread + .2),
          b,
        ], true),
        color,
      );
  }
  p
    ..light(body, corners([0, top, 5, top, -half + 18, foot, -half, foot]), .16)
    ..rule(body, p.own(_cream), 2.4);
}

/// A white coat on its stand, with the stethoscope around the neck.
const coatAndStethoscope = SceneThing(32, 32, _coat);

void _coat(ScenePaper p) {
  p
    ..shadow(-16, 18, 0, 26)
    ..cut(box(-17, -3.6, 17, .6, 1.8), _amber)
    ..lay(box(-1.8, -90, 1.8, -3), _amber)
    ..dot(0, -90, 3, _gold);
  final coat = Path()
    ..moveTo(-7, -84)
    ..cubicTo(-14, -82, -21, -80, -24, -74)
    ..lineTo(-31, -40)
    ..lineTo(-22.4, -37.4)
    ..lineTo(-18.6, -56)
    ..lineTo(-21, -11)
    ..lineTo(21, -11)
    ..lineTo(18.6, -56)
    ..lineTo(22.4, -37.4)
    ..lineTo(31, -40)
    ..lineTo(24, -74)
    ..cubicTo(21, -80, 14, -82, 7, -84)
    ..close();
  p
    ..cut(coat, _cream, lift: 1.4)
    ..shade(coat, box(8, -90, 34, -8), .07)
    ..lay(corners([-7, -84, 7, -84, 0, -58]), _sky)
    ..cut(corners([-7, -84, -13, -77, -9, -72, 0, -56]), _linen, lift: .5)
    ..cut(corners([7, -84, 13, -77, 9, -72, 0, -56]), _linen, lift: .5)
    ..line(way([0, -56, 0, -12]), _straw, 1)
    ..line(way([-18.6, -56, -18.2, -44]), _straw, 1)
    ..line(way([18.6, -56, 18.2, -44]), _straw, 1);
  for (final y in const [-47.0, -36.0, -25.0]) {
    p.dot(2.8, y, 1.1, _slate);
  }
  p
    ..line(way([-16, -30, -6, -30, -6, -19, -15.6, -19]), _straw, 1)
    ..line(way([16, -30, 6.6, -30, 6.6, -19, 15.6, -19]), _straw, 1);
  final tube = Path()
    ..moveTo(-9, -79)
    ..cubicTo(-14, -66, -9, -56, -3, -51)
    ..moveTo(9, -79)
    ..cubicTo(14, -66, 6, -56, -3, -51)
    ..quadraticBezierTo(-6, -42, -11, -39);
  p
    ..strip(tube, _navy, 2.7, lift: .6)
    ..cut(oval(-12, -37, 6), _gold, lift: .8)
    ..dot(-12, -37, 3.6, _cream);
}

/// Accounting: a desk calculator with a roll of paper.
const calculator = SceneThing(32, 32, _calculator);

void _calculator(ScenePaper p) {
  p
    ..shadow(-30, 30, 0, 26)
    ..cut(oval(0, -57, 13, 8), _linen)
    ..cut(
      Path()
        ..moveTo(-14, -52)
        ..lineTo(-14, -84)
        ..quadraticBezierTo(-10, -88, -6, -85)
        ..quadraticBezierTo(-1, -82, 4, -86)
        ..quadraticBezierTo(9, -89, 14, -85)
        ..lineTo(14, -52)
        ..close(),
      _cream,
    );
  for (final (i, long) in const [12.0, 7.0, 10.0, 8.0].indexed) {
    final y = -79.0 + i * 5.4;
    p
      ..line(way([-9, y, -4, y]), _straw, 1.6)
      ..line(way([10 - long, y, 10, y]), i == 3 ? _coral : _slate, 1.6);
  }
  final body = box(-31, -55, 31, .6, 5);
  p
    ..cut(body, _navy, lift: 1.4)
    ..light(body, box(-31, -55, 31, -53.4), .16)
    ..lay(box(-24, -48, 24, -36, 2), _mint)
    ..shade(box(-24, -48, 24, -36, 2), box(-24, -48, 24, -46), .16);
  for (final (i, x) in const [5.0, 11.0, 17.0].indexed) {
    p.lay(box(x - 2, -45, x + 1.6, -39, .8), i == 1 ? _slate : _navy);
  }
  for (var row = 0; row < 3; row++) {
    for (var i = 0; i < 4; i++) {
      final x = -24.0 + i * 12.4, y = -32.0 + row * 10;
      final key = box(x, y, x + 10.4, y + 7.6, 2);
      p
        ..lay(
          key,
          i == 3
              ? row == 2
                    ? _coral
                    : _gold
              : _cream,
        )
        ..shade(key, box(x, y + 6, x + 10.4, y + 8), .16);
    }
  }
}

/// Economics: what is offered and what is wanted, in chalk on a board outside.
const curvesInChalk = SceneThing(36, 36, _curvesInChalk);

void _curvesInChalk(ScenePaper p) {
  p
    ..shadow(-32, 32, 0, 26)
    ..cut(corners([-30, -30, -23, -30, -28, .6, -35, .6]), ScenePaper.wood)
    ..cut(corners([30, -30, 23, -30, 28, .6, 35, .6]), ScenePaper.wood)
    ..cut(box(-35, -87, 35, -14, 2), ScenePaper.woodLight, lift: 1.4)
    ..lay(box(-31, -83, 31, -18, 1), const Color(0xFF1C2E3D))
    ..line(way([-23, -76, -23, -26, 24, -26]), _cream, 2.2)
    ..line(
      Path()
        ..moveTo(-17, -72)
        ..quadraticBezierTo(-10, -38, 21, -34),
      _sky,
      2.8,
    )
    ..line(
      Path()
        ..moveTo(-16, -33)
        ..quadraticBezierTo(8, -40, 19, -72),
      _gold,
      2.8,
    );
  for (var i = 0; i < 4; i++) {
    p
      ..line(way([-20.0 + i * 5, -44, -18.0 + i * 5, -44]), _linen, 1.3)
      ..line(way([1, -41.0 + i * 4, 1, -39.4 + i * 4]), _linen, 1.3);
  }
  p.dot(1, -44, 3.6, _coral);
}

/// A drawing table with the plan of a house.
const drawingTable = SceneThing(50, 50, _drawingTable);

void _drawingTable(ScenePaper p) {
  p
    ..shadow(-40, 40, 0, 26)
    ..cut(corners([-30, -30, -24, -30, -33, .6, -40, .6]), _slate)
    ..cut(corners([30, -30, 24, -30, 33, .6, 40, .6]), _slate)
    ..lay(box(-32, -13, 32, -10), _slate);
  final board = corners([-42, -85, 42, -85, 49, -22, -49, -22]);
  p
    ..cut(board, ScenePaper.woodLight, lift: 1.6)
    ..light(board, corners([-42, -85, 2, -85, -20, -22, -49, -22]), .16)
    ..cut(corners([-34, -80, 34, -80, 39, -28, -39, -28]), _cream, lift: .5);
  const ink = Color(0xFF2B4C74);
  p
    ..line(way([-28, -73, 26, -73, 29.6, -36, -31.6, -36])..close(), ink, 2.6)
    ..line(way([-3, -73, -3.4, -58]), ink, 2.2)
    ..line(way([-3.5, -48, -4, -36]), ink, 2.2)
    ..line(way([-29.6, -53, -14, -53]), ink, 2.2)
    ..line(way([11, -56, 28, -56]), ink, 2.2)
    ..line(way([8, -73, 18, -73]), _sky, 2.8)
    ..line(
      Path()
        ..moveTo(-3.4, -58)
        ..quadraticBezierTo(5, -57, 6, -48),
      _coral,
      1.3,
    )
    ..cut(
      Path()
        ..addPolygon(const [
          Offset(12, -30),
          Offset(45, -30),
          Offset(42, -66),
        ], true)
        ..addPolygon(const [
          Offset(26, -36),
          Offset(38.6, -36),
          Offset(37.4, -49),
        ], true)
        ..fillType = PathFillType.evenOdd,
      _gold,
      lift: .9,
    )
    ..cut(box(-51, -25, 51, -20, 1.4), ScenePaper.wood);
}

/// A machine for writing, with a page in it.
const typewriter = SceneThing(40, 40, _typewriter);

void _typewriter(ScenePaper p) {
  p.shadow(-36, 36, 0, 26);
  p.cut(box(-21, -84, 21, -36, 1), _cream);
  for (final (i, long) in const [30.0, 25.0, 31.0, 18.0].indexed) {
    p.line(way([-15, -76.0 + i * 7, -15 + long, -76.0 + i * 7]), _slate, 1.9);
  }
  p
    ..cut(box(-39, -46, 39, -35, 4), _navy)
    ..cut(box(-43, -44, -38, -37, 1.4), _steel)
    ..cut(box(38, -44, 43, -37, 1.4), _steel);
  final body = Path()
    ..moveTo(-31, -39)
    ..lineTo(31, -39)
    ..quadraticBezierTo(33, -24, 40, -6)
    ..quadraticBezierTo(41, .6, 37, .6)
    ..lineTo(-37, .6)
    ..quadraticBezierTo(-41, .6, -40, -6)
    ..quadraticBezierTo(-33, -24, -31, -39)
    ..close();
  p
    ..cut(body, _coral, lift: 1.4)
    ..light(body, box(-34, -39, 34, -37), .3)
    ..lay(
      Path()
        ..moveTo(-17, -35)
        ..lineTo(17, -35)
        ..quadraticBezierTo(13, -26, 0, -26)
        ..quadraticBezierTo(-13, -26, -17, -35)
        ..close(),
      _navy,
    )
    ..lay(corners([-29, -23.6, 29, -23.6, 34, -4, -34, -4]), _navy);
  for (var row = 0; row < 3; row++) {
    final half = 22.0 + row * 3, y = -19.4 + row * 5.4;
    for (var i = 0; i < 9; i++) {
      p.dot(-half + i * half / 4, y, 2, _cream);
    }
  }
}

/// Four who hold hands, cut from one folded sheet.
const paperPeople = SceneThing(58, 58, _paperPeople);

void _paperPeople(ScenePaper p) {
  final person = Path()
    ..addOval(Rect.fromCircle(center: const Offset(0, -70), radius: 9))
    ..addPath(
      Path()
        ..moveTo(-4, -61.4)
        ..lineTo(4, -61.4)
        ..cubicTo(11, -60, 11, -49, 14.2, -47.4)
        ..lineTo(14.2, -40)
        ..cubicTo(10, -40, 8.6, -44, 7.4, -48)
        ..lineTo(10.4, -29)
        ..lineTo(9.4, .6)
        ..lineTo(2, .6)
        ..lineTo(0, -25)
        ..lineTo(-2, .6)
        ..lineTo(-9.4, .6)
        ..lineTo(-10.4, -29)
        ..lineTo(-7.4, -48)
        ..cubicTo(-8.6, -44, -10, -40, -14.2, -40)
        ..lineTo(-14.2, -47.4)
        ..cubicTo(-11, -49, -11, -60, -4, -61.4)
        ..close(),
      Offset.zero,
    );
  const colors = [_gold, _cream, _coral, _mint];
  for (var i = 0; i < 4; i++) {
    final x = -42.0 + i * 28;
    p.shadow(x - 9, x + 9, 0, 14);
  }
  for (var i = 0; i < 4; i++) {
    final x = -42.0 + i * 28, one = person.shift(Offset(x, 0));
    p
      ..cut(one, colors[i], lift: 1.3)
      ..shade(one, box(x, -82, x + 15, 2), .1);
  }
}

/// Books on their way back to the shelf.
const bookTrolley = SceneThing(48, 48, _trolley);

void _trolley(ScenePaper p) {
  p.shadow(-40, 40, 0, 26);
  for (final x in const [-34.0, 34.0]) {
    p
      ..cut(oval(x, -3.4, 4), _navy, lift: .6)
      ..dot(x, -3.4, 1.4, _linen);
  }
  p
    ..cut(box(-44, -80, -40, -6, 1.4), _slate)
    ..cut(box(40, -80, 44, -6, 1.4), _slate);
  const books = [
    [
      (8.0, 28.0, _cream, _coral),
      (6.6, 24.0, _gold, _navy),
      (9.0, 30.0, _navy, _gold),
      (7.0, 26.0, _coral, _cream),
      (6.4, 29.0, _sky, _cream),
      (8.4, 25.0, _linen, _navy),
      (7.0, 30.0, Color(0xFF3F8A62), _gold),
      (6.0, 27.0, _gold, _coral),
    ],
    [
      (7.0, 24.0, Color(0xFF3F8A62), _gold),
      (8.0, 27.0, _coral, _cream),
      (6.0, 22.0, _cream, _navy),
      (9.0, 26.0, _gold, _navy),
      (7.6, 24.0, _navy, _gold),
      (6.6, 27.0, _linen, _coral),
      (8.0, 23.0, _sky, _navy),
      (7.0, 26.0, _coral, _gold),
    ],
  ];
  for (final (i, foot) in const [-46.0, -11.0].indexed) {
    var x = -37.6;
    for (final (wide, high, color, band) in books[i]) {
      final back = box(x, foot - high, x + wide, foot, .8);
      p
        ..cut(back, color, lift: .6)
        ..lay(box(x, foot - high + 4, x + wide, foot - high + 6), band)
        ..lay(box(x, foot - 7, x + wide, foot - 5), band)
        ..shade(back, box(x + wide - 1.8, foot - 40, x + wide, foot), .13);
      x += wide + .5;
    }
    // The last one leans on the others.
    p.turned(x + 7, foot, -14, () {
      p.cut(box(0, -25, 7, 0, .8), i == 0 ? _coral : _cream, lift: .6);
    });
    p
      ..cut(box(-45, foot, 45, foot + 4.4, 1), ScenePaper.woodLight)
      ..shade(
        box(-45, foot, 45, foot + 4.4, 1),
        box(-45, foot + 3, 45, foot + 5),
        .16,
      );
  }
}

/// The mountain on canvas, not quite finished.
const canvasOnEasel = SceneThing(44, 44, _canvasOnEasel);

void _canvasOnEasel(ScenePaper p) {
  p
    ..shadow(-34, 34, 0, 26)
    ..cut(corners([-3.4, -90, 3.4, -90, 4, -72, -4, -72]), ScenePaper.wood)
    ..cut(corners([-26, -22, -20, -22, -31, .6, -37, .6]), ScenePaper.wood)
    ..cut(corners([26, -22, 20, -22, 31, .6, 37, .6]), ScenePaper.wood)
    ..cut(box(-43, -82, 43, -20, 1), _cream, lift: 1.6);
  final sheet = box(-40, -79, 40, -23);
  p.within(sheet, () {
    p
      ..lay(box(-41, -80, 41, -22), const Color(0xFFF3CFA0))
      ..lay(box(-41, -80, 41, -62), const Color(0xFFE9B08B))
      ..lay(oval(-22, -60, 7), _cream)
      ..ridge(-58, -37, 116, 25, p.own(const Color(0xFF7D86A8)))
      ..lay(
        Path()
          ..moveTo(-41, -38)
          ..quadraticBezierTo(-10, -44, 41, -35)
          ..lineTo(41, -22)
          ..lineTo(-41, -22)
          ..close(),
        const Color(0xFF6E9C78),
      )
      ..lay(
        Path()
          ..moveTo(-41, -30)
          ..quadraticBezierTo(4, -36, 22, -22)
          ..lineTo(-41, -22)
          ..close(),
        const Color(0xFF3F7A5E),
      );
  });
  p
    ..cut(box(-45, -22.4, 45, -17.6, 1.2), ScenePaper.woodLight)
    ..cut(box(-6, -84.6, 6, -80, 1), ScenePaper.wood)
    // The palette rests against it.
    ..at(12, -36, .62, () => paintPalette(p));
}

/// A marimba, its long wooden bars at the left and the short ones at the right.
const marimba = SceneThing(56, 56, _marimba);

void _marimba(ScenePaper p) {
  p
    ..shadow(-46, 46, 0, 24)
    ..cut(corners([-46, -50, -41, -50, -44, .6, -50, .6]), _navy)
    ..cut(corners([46, -50, 41, -50, 44, .6, 50, .6]), _navy)
    ..lay(box(-45, -13, 45, -10), _navy);
  const bars = 11;
  for (var i = 0; i < bars; i++) {
    final x = -47.0 + i * 8.7, long = 40.0 - i * 2.4;
    final pipe = box(x + 1, -52, x + 6.4, -52 + long, 2);
    p
      ..lay(pipe, i.isEven ? _gold : _amber)
      ..light(pipe, box(x + 1.6, -60, x + 2.6, 0), .3);
  }
  p.lay(box(-51, -55, 51, -51), _navy);
  for (var i = 0; i < bars; i++) {
    final x = -47.0 + i * 8.7, deep = 16.0 - i * .55;
    final bar = box(x - .4, -56 - deep, x + 7.4, -52 + deep * .2, 1.2);
    p
      ..cut(bar, i.isEven ? const Color(0xFFB4643C) : const Color(0xFFC97B4C))
      ..light(bar, box(x - .4, -56 - deep, x + 7.4, -54.6 - deep), .3)
      ..dot(x + 3.5, -53.6 - deep, .8, _cream)
      ..dot(x + 3.5, -52.4 + deep * .02, .8, _cream);
  }
  // The mallets lie across the bars.
  for (final (x, turn, color) in const [
    (-20.0, 58.0, _coral),
    (14.0, 66.0, _sky),
  ]) {
    p.turned(x, -62, turn, () {
      p
        ..strip(way([0, 0, 0, 32]), _cream, 1.8, lift: .5)
        ..cut(oval(0, 0, 4.4), color, lift: .7);
    });
  }
}

/// One chair, for whoever comes next.
const chair = SceneThing(24, 24, _chair);

void _chair(ScenePaper p) {
  const wood = Color(0xFFB4643C), low = Color(0xFF8A4628);
  p.canvas.drawOval(
    const Rect.fromLTRB(-46, -9, 46, 7),
    Paint()..color = lampNear.withValues(alpha: p.dark ? .3 : .4),
  );
  p
    ..foot(2, -1, 40, 6)
    ..cut(box(11, -38, 15, -4, .8), low)
    ..cut(box(-15, -38, -11, -4, .8), low)
    ..cut(box(-17, -80, -12.6, -34, 1.4), wood)
    ..cut(box(12.6, -80, 17, -34, 1.4), wood);
  for (final y in const [-79.0, -66.0, -53.0]) {
    p.cut(box(-15, y, 15, y + 7, 1.4), wood, lift: .7);
  }
  p
    ..cut(corners([-17, -40, 17, -40, 21, -32, -21, -32]), _gold)
    ..cut(box(-21, -32.4, 21, -28.6, 1), _amber)
    ..cut(box(-20, -29, -16, .6, .8), wood)
    ..cut(box(16, -29, 20, .6, .8), wood)
    ..lay(box(-16, -14, 16, -11.6), wood);
}

/// A camera for film, on three legs.
const filmCamera = SceneThing(38, 44, _filmCamera);

void _filmCamera(ScenePaper p) {
  p.shadow(-24, 26, 0, 24);
  for (final foot in const [-25.0, 25.0, 1.0]) {
    p.strip(way([0, -36, foot, 0]), foot == 1 ? _straw : _linen, 3.4, lift: .7);
  }
  p
    ..cut(box(-8, -41, 8, -34, 1.4), _slate)
    ..cut(oval(-13, -74, 13.6), _navy, lift: 1.2)
    ..cut(oval(12, -72, 11.4), _navy, lift: 1.2);
  for (final (x, y, r) in const [(-13.0, -74.0, 13.6), (12.0, -72.0, 11.4)]) {
    p.lay(oval(x, y, r - 2.4), _slate);
    for (var i = 0; i < 5; i++) {
      final a = i * 2 * math.pi / 5 - math.pi / 2;
      p.dot(x + math.cos(a) * r * .5, y + math.sin(a) * r * .5, r * .2, _navy);
    }
    p.dot(x, y, r * .14, _gold);
  }
  final body = box(-25, -62, 22, -40, 2.4);
  p
    ..cut(body, _gold, lift: 1.4)
    ..light(body, box(-25, -62, 22, -60), .3)
    ..lay(box(-19, -56, 4, -46, 1.4), _navy)
    ..dot(13, -51, 4.4, _navy)
    ..dot(13, -51, 2, _coral)
    ..cut(corners([22, -57, 34, -61, 34, -41, 22, -45]), _navy)
    ..lay(box(33, -62, 38, -40, 1), _slate)
    ..lay(box(-31, -56, -25, -48, 1.4), _navy);
}

/// Chemistry: a flask over the flame.
const flaskOnFlame = SceneThing(38, 40, _flask);

void _flask(ScenePaper p) {
  p.shadow(-30, 32, 0, 24);
  // The flame, and the burner under the net.
  p
    ..cut(box(-13, -3.4, 13, .6, 1.4), _slate)
    ..lay(box(-3.4, -15, 3.4, -2, .8), const Color(0xFFAEBBC8))
    ..lay(box(-4.6, -8, 4.6, -5.4, .8), _gold);
  Path flame(double wide, double high) => Path()
    ..moveTo(0, -15 - high)
    ..cubicTo(wide * .5, -15 - high * .6, wide, -18, 0, -14.6)
    ..cubicTo(-wide, -18, -wide * .5, -15 - high * .6, 0, -15 - high)
    ..close();
  p.canvas
    ..drawPath(flame(9, 12), Paint()..color = const Color(0xFF7FB6E8))
    ..drawPath(flame(4.6, 7), Paint()..color = const Color(0xFFE9F4FF));
  p
    ..line(way([-20, -27, -27, 0]), _navy, 2.4)
    ..line(way([20, -27, 27, 0]), _navy, 2.4)
    ..cut(box(-25, -29.6, 25, -26.6, 1), _navy);
  final body = Path()
    ..moveTo(-7.4, -84)
    ..lineTo(-7.4, -66)
    ..lineTo(-32, -35)
    ..quadraticBezierTo(-36, -29.8, -29, -29.6)
    ..lineTo(29, -29.6)
    ..quadraticBezierTo(36, -29.8, 32, -35)
    ..lineTo(7.4, -66)
    ..lineTo(7.4, -84)
    ..close();
  glass(p, body);
  p.within(body, () {
    const wave = -51.0;
    p
      ..lay(box(-40, wave, 40, -28), _gold)
      ..lay(oval(0, wave, 19.4, 2.4), const Color(0xFFFFE2A0))
      ..lay(
        corners([8, wave, 40, wave, 40, -28, 18, -28]),
        const Color(0xFFE9A93A),
      );
    for (final (x, y, r) in const [
      (-14.0, -38.0, 2.6),
      (-3.0, -44.0, 1.8),
      (9.0, -36.6, 2.9),
      (17.0, -41.0, 1.5),
      (-21.0, -33.4, 1.6),
      (2.0, -34.0, 1.6),
      (-1.6, -57.0, 1.8),
      (3.0, -64.0, 1.3),
    ]) {
      p.dot(x, y, r, const Color(0xFFFFF3CF));
    }
  });
  p
    ..rule(body, p.own(_cream), 2)
    ..rule(
      Path()
        ..moveTo(-24, -39)
        ..lineTo(-9, -58),
      Colors.white.withValues(alpha: .7),
      2.2,
    )
    ..cut(box(-10.4, -86.4, 10.4, -82.4, 1.8), _cream);
}

/// Glass: what is behind it, a little lighter.
void glass(ScenePaper p, Path path, [double strength = .3]) =>
    p.area(path, Colors.white.withValues(alpha: strength * (p.dark ? .6 : 1)));

/// Chemistry: three tall tubes in their rack.
const tubesInRack = SceneThing(44, 44, _rackOfTubes);

void _rackOfTubes(ScenePaper p) {
  p
    ..shadow(-40, 42, 0, 26)
    ..cut(box(-43, -58, -37.6, -3, 1), ScenePaper.wood)
    ..cut(box(37.6, -58, 43, -3, 1), ScenePaper.wood);
  for (final (x, level, color, low) in const [
    (-24.0, -50.0, _coral, Color(0xFFC95F45)),
    (0.0, -63.0, _gold, Color(0xFFDB9A33)),
    (24.0, -42.0, _mint, Color(0xFF63AF8A)),
  ]) {
    Path tube(double top) => Path()
      ..moveTo(x - 7, top)
      ..lineTo(x - 7, -15)
      ..arcToPoint(
        Offset(x + 7, -15),
        radius: const Radius.circular(7),
        clockwise: false,
      )
      ..lineTo(x + 7, top)
      ..close();
    glass(p, tube(-80));
    p
      ..lay(tube(level), color)
      ..within(
        tube(level),
        () => p
          ..lay(box(x + 2.4, -90, x + 8, 0), low)
          ..lay(oval(x, level, 7, 1.6), mixed(color, Colors.white, .4)),
      );
    p
      ..rule(tube(-80), p.own(_cream), 1.7)
      ..rule(
        way([x - 3.6, -72, x - 3.6, -22]),
        Colors.white.withValues(alpha: .6),
        1.5,
      )
      ..cut(box(x - 9, -83, x + 9, -79.4, 1.6), _cream);
  }
  p
    ..cut(box(-46, -57, 46, -50, 1.2), ScenePaper.woodLight)
    ..cut(box(-46, -9, 46, .6, 1.4), ScenePaper.woodLight)
    ..shade(box(-46, -9, 46, .6, 1.4), box(-46, -2, 46, 1), .12);
}

/// Law: a pair of scales, level.
const scalesOfLaw = SceneThing(46, 46, _scales);

void _scales(ScenePaper p) {
  const brass = Color(0xFFE9B04A), bright = Color(0xFFFFD98A);
  const low = Color(0xFFB97F2B);
  p
    ..shadow(-20, 22, 0, 26)
    ..cut(box(-23, -5, 23, .6, 2), low)
    ..cut(box(-17, -10, 17, -4.6, 1.8), brass);
  final post = Path()
    ..moveTo(-2.6, -74)
    ..lineTo(2.6, -74)
    ..lineTo(3.4, -30)
    ..quadraticBezierTo(8, -24, 4, -18)
    ..lineTo(7, -9.6)
    ..lineTo(-7, -9.6)
    ..lineTo(-4, -18)
    ..quadraticBezierTo(-8, -24, -3.4, -30)
    ..close();
  p
    ..cut(post, brass, lift: 1.4)
    ..light(post, box(-2, -80, -.4, 0), .45)
    ..shade(post, box(1.4, -80, 9, 0), .14);
  for (final side in const [-1.0, 1.0]) {
    final x = side * 33;
    p.line(way([x - 11.4, -32, x, -69, x + 11.4, -32]), bright, 1.1);
    final pan = Path()
      ..moveTo(x - 13.6, -32.6)
      ..lineTo(x + 13.6, -32.6)
      ..quadraticBezierTo(x + 10.6, -21, x, -21)
      ..quadraticBezierTo(x - 10.6, -21, x - 13.6, -32.6)
      ..close();
    p
      ..cut(pan, brass, lift: 1.4)
      ..shade(pan, box(x + 3, -40, x + 15, -10), .16)
      ..lay(box(x - 14.4, -34, x + 14.4, -31.6, 1), bright);
  }
  final beam = Path()
    ..moveTo(-35, -70.4)
    ..quadraticBezierTo(-17, -67, 0, -76)
    ..quadraticBezierTo(17, -67, 35, -70.4);
  p
    ..strip(beam, brass, 3.6, lift: 1.4)
    ..cut(oval(0, -78, 5.6), bright, lift: 1)
    ..shade(oval(0, -78, 5.6), oval(2, -76, 5), .12)
    ..dot(-33, -70, 2.4, bright)
    ..dot(33, -70, 2.4, bright);
}
