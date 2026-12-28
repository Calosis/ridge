import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'scene_paper.dart';
import 'scene_rooms.dart' show hung, repeated, windowSpan;
import 'scene_things.dart' show way;

/// The rooms in which something is made or shown: a drawing office, a
/// workshop, a studio, a stage and a film set.

const _cream = SubjectPaper.cream, _linen = SubjectPaper.linen;
const _straw = SubjectPaper.straw;
const _navy = SubjectPaper.navy, _slate = SubjectPaper.slate;
const _gold = SubjectPaper.gold, _amber = SubjectPaper.amber;
const _coral = SubjectPaper.coral, _sky = SubjectPaper.sky;
const _mint = SubjectPaper.mint;
const _steel = Color(0xFFAEBBC8);
const _wood = ScenePaper.wood, _woodLight = ScenePaper.woodLight;
const _woodDark = ScenePaper.woodDark;

/// A wall of tall panes, and rolls of paper in their pigeonholes.
void paintDrawingOffice(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  p.room();
  final broad = p.narrow ? 62.0 : math.min(p.wide * .52, 210.0);
  final at = windowSpan(p, broad, at: p.narrow ? 10 : 22);
  final panes = p.narrow ? 3 : (broad / 24).round();
  p.window(at.l, 6, at.r, 70, across: panes, down: 3, foot: 16);
  final l = p.flip ? 6.0 : at.r + 16, r = p.flip ? at.l - 16 : p.wide - 6;
  final cells = ((r - l) / 17).floor();
  if (cells > 1) {
    final some = p.random(12);
    hung(p, box(l - 2, 8, l + cells * 17 + 2, 62, 1), _woodLight);
    for (var i = 0; i < cells; i++) {
      for (var j = 0; j < 3; j++) {
        final x = l + i * 17.0, y = 10.0 + j * 17;
        p.lay(box(x + 1, y, x + 16, y + 15.4), mixed(_woodDark, _navy, .24));
        final rolls = some.nextInt(4);
        for (var roll = 0; roll < rolls; roll++) {
          // Two beside each other, and the third on top of them.
          final across = x + 5 + (roll == 2 ? 3.4 : roll * 6.8);
          final up = y + 11.8 - (roll == 2 ? 5.6 : 0);
          p
            ..lay(oval(across, up, 3.3), roll == 1 ? _sky : _cream)
            ..line(oval(across, up, 1.4), _straw, .9);
        }
      }
    }
  }
  p
    ..desk(top: const Color(0xFFD2AC7F), light: const Color(0xFFF2D5AB))
    ..lightOnTable(at.l, at.r, panes: p.narrow ? 3 : 4)
    ..setOut(lead, small);
}

/// Every tool has its nail.
void paintWorkshop(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  p.room();
  final at = windowSpan(p, 42);
  p.window(at.l, 8, at.r, 62, across: 3, down: 3, foot: 14);
  final first = p.narrow ? 66.0 : 88.0;
  final l = p.flip ? -3.0 : first, r = p.flip ? p.wide - first : p.wide + 3;
  final board = mixed(const Color(0xFFCFA777), p.ground, .12);
  hung(p, box(l, 5, r, 68, 1.4), board);
  final holes = Path();
  for (var y = 10.0; y < 66; y += 6) {
    for (var x = l + 5; x < r; x += 6) {
      holes.addOval(Rect.fromCircle(center: Offset(x, y), radius: .6));
    }
  }
  p.lay(holes, mixed(board, Colors.black, .3));
  var i = p.random(4).nextInt(5);
  for (var x = l + 15; x < r - 8; x += 23, i++) {
    p.at(x, 12, 1, () => _tool(p, i % 5, board));
  }
  p
    ..desk(top: const Color(0xFF8D7563), light: const Color(0xFFBFA58E))
    ..lightOnTable(at.l, at.r)
    ..setOut(lead, small);
}

/// It hangs from 0, 0 on a [board].
void _tool(ScenePaper p, int which, Color board) {
  p.dot(0, -1, 1.2, _slate);
  switch (which) {
    case 0:
      // A spanner.
      final spanner = Path()
        ..addOval(Rect.fromCircle(center: const Offset(0, 6), radius: 6))
        ..addRect(const Rect.fromLTRB(-2.4, 9, 2.4, 40))
        ..addOval(Rect.fromCircle(center: const Offset(0, 43), radius: 5.4));
      p
        ..cut(spanner, _steel, lift: .8)
        ..lay(oval(0, 6, 2.6), board)
        ..lay(box(-2, 43, 2, 49), board);
    case 1:
      // A screwdriver.
      p
        ..cut(box(-3.6, 0, 3.6, 20, 2.4), _coral, lift: .8)
        ..lay(box(-1.2, 20, 1.2, 42), _steel)
        ..lay(box(-2.2, 39, 2.2, 45, .4), _steel);
    case 2:
      // A hammer.
      p
        ..cut(box(-2, 6, 2, 46, 1), _wood, lift: .8)
        ..cut(
          Path()
            ..moveTo(-9, 1)
            ..lineTo(5, 1)
            ..quadraticBezierTo(10, 2, 11, 9)
            ..quadraticBezierTo(7, 7, 4, 9)
            ..lineTo(-9, 9)
            ..close(),
          _slate,
          lift: .8,
        );
    case 3:
      // A square.
      p
        ..cut(
          corners([-2.4, 0, 2.4, 0, 2.4, 35, 15, 35, 15, 40, -2.4, 40]),
          _gold,
          lift: .8,
        )
        ..line(way([0, 6, 0, 34]), _amber, .9);
    case _:
      // A saw.
      p
        ..cut(corners([-6, 16, 6, 16, 3, 46, -3, 46]), _steel, lift: .8)
        ..cut(box(-7, 0, 7, 17, 4), _woodDark, lift: .8)
        ..lay(box(-3.4, 4, 3.4, 12, 2.4), board);
  }
}

/// A studio under a high window, with finished work against the wall.
void paintStudio(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  p.room();
  final broad = p.narrow ? 54.0 : 96.0, panes = p.narrow ? 2 : 4;
  final at = windowSpan(p, broad, at: p.narrow ? 9 : 24);
  p.window(at.l, 6, at.r, 74, across: panes, down: 4, arch: p.narrow, foot: 16);
  final some = p.random(13).nextInt(3);
  repeated(p, broad + (p.narrow ? 100 : 42), 44, (more) {
    final i = more ~/ 44 + some, high = 40.0 + i % 3 * 8;
    final l = p.from(more, 36);
    p
      ..cut(box(l, 82 - high, l + 36, 84, .6), _cream, lift: 1.2)
      ..within(box(l + 2, 84 - high, l + 34, 84), () {
        final (back, one, two) = const [
          (_gold, _coral, _navy),
          (_sky, _mint, _cream),
          (_coral, _gold, _linen),
        ][i % 3];
        p
          ..lay(box(l, 0, l + 36, 90), back)
          ..lay(oval(l + 12, 90 - high * .5, 12), one)
          ..lay(corners([l, 86, l + 24, 88 - high * .5, l + 40, 86]), two);
      });
  });
  p
    ..desk(top: const Color(0xFFB98C66), light: const Color(0xFFE0B78E))
    ..lightOnTable(at.l, at.r, panes: panes)
    ..setOut(lead, small);
}

// --- Shows -------------------------------------------------------------------

/// A stage: the ridge as scenery, a curtain at each side, and one light on what
/// stands on the boards.
void paintStageHall(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  const floor = 74.0;
  final warm = mixed(p.ground, const Color(0xFFFFB98A), p.dark ? .34 : .50);
  p
    ..fill(-2, -p.above - 2, p.wide + 2, 2, p.dim)
    ..slope(
      Rect.fromLTRB(-2, 0, p.wide + 2, floor),
      [p.dim, mixed(p.dim, const Color(0xFF100E26), .3), warm],
      const [0, .4, 1],
    );
  final long = (p.wide * .98).clamp(170.0, 330.0);
  p
    ..ridge(
      (p.wide - long) / 2,
      floor,
      long,
      long / 5.6,
      mixed(p.ground, const Color(0xFF100E26), .42),
    )
    ..fill(-2, floor, p.wide + 2, 102, p.own(const Color(0xFFA9683F)));
  final boards = Path();
  for (var i = -30; i <= 30; i++) {
    boards
      ..moveTo(p.wide / 2 + i * 13, floor)
      ..lineTo(p.wide / 2 + i * 21, 102);
  }
  p
    ..within(
      box(-2, floor, p.wide + 2, 102),
      () => p.rule(boards, ScenePaper.shadeOf(.18), .8),
    )
    ..fill(-2, floor, p.wide + 2, floor + 1.6, ScenePaper.shadeOf(.2));
  // The light comes from above the picture and falls on the boards.
  final x = p.lead, beam = lampNear.withValues(alpha: p.dark ? .15 : .13);
  p.area(corners([x - 5, 11, x + 5, 11, x + 58, 94, x - 58, 94]), beam);
  p.canvas.drawOval(
    Rect.fromLTRB(x - 60, 85, x + 60, 103),
    Paint()..color = lampNear.withValues(alpha: p.dark ? .24 : .3),
  );
  p.setOut(lead, small);
  // Lamps on their bar, which carries the curtain too.
  p.cut(box(-4, 0, p.wide + 4, 3, .6), _slate, lift: .8);
  for (final off in const [-34.0, 0.0, 34.0]) {
    final at = x + off;
    if (at < 26 || at > p.wide - 26) continue;
    p
      ..cut(corners([at - 4, 3, at + 4, 3, at + 6, 11, at - 6, 11]), _navy)
      ..area(
        oval(at, 11, 5.4, 1.5),
        off == 0 ? const Color(0xFFFFF4D8) : ScenePaper.shadeOf(.4),
      );
  }
  final drape = p.narrow ? 16.0 : 34.0;
  _drape(p, -2, drape);
  _drape(p, p.wide + 2, -drape);
  p.frontOf(mixed(_woodDark, p.ground, .3));
}

/// A curtain from the edge at [x], [wide] towards the middle, tied back.
void _drape(ScenePaper p, double x, double wide) {
  final cloth = Path()
    ..moveTo(x, 0)
    ..lineTo(x + wide, 0)
    ..cubicTo(x + wide * .96, 26, x + wide * .8, 46, x + wide * .42, 56)
    ..cubicTo(x + wide * .66, 70, x + wide * .74, 84, x + wide * .76, 98)
    ..lineTo(x, 98)
    ..close();
  p.cut(cloth, const Color(0xFFC4523F), lift: 1.8);
  for (final at in const [.16, .42, .68]) {
    p.shade(
      cloth,
      Path()
        ..moveTo(x + wide * at, -1)
        ..lineTo(x + wide * (at + .13), -1)
        ..cubicTo(
          x + wide * (at + .1),
          26,
          x + wide * (at * .7 + .1),
          46,
          x + wide * (at * .5 + .04),
          56,
        )
        ..lineTo(x + wide * (at + .1), 98)
        ..lineTo(x + wide * (at - .04), 98)
        ..lineTo(x + wide * at * .5, 56)
        ..close(),
      .18,
    );
  }
  p.cut(
    Path()
      ..moveTo(x, 52)
      ..quadraticBezierTo(x + wide * .3, 59, x + wide * .5, 53)
      ..lineTo(x + wide * .47, 58.6)
      ..quadraticBezierTo(x + wide * .25, 64, x, 58)
      ..close(),
    _gold,
    lift: .6,
  );
}

/// A film set: a painted backdrop on its roll, and a lamp beside it.
void paintFilmStudio(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  p.room(lamp: .3);
  const floor = ScenePaper.table, ground = Color(0xFF6D5A5A);
  final broad = p.narrow ? 112.0 : math.min(p.wide * .62, 230.0);
  final l = p.from(p.narrow ? 21 : 24, broad), r = l + broad;
  final sheet = box(l, 6, r, floor + 1);
  hung(p, sheet, const Color(0xFFF0C98E));
  p.within(sheet, () {
    p
      ..lay(box(l, 5, r, 34), const Color(0xFFF6DDB0))
      ..lay(oval(l + broad * (p.flip ? .7 : .3), 30, 10), _cream)
      ..ridge(
        l - broad * .1,
        67,
        broad * 1.2,
        broad * .21,
        p.own(const Color(0xFFB07A62)),
      )
      ..lay(box(l, 66, r, 84), const Color(0xFF9A6A55));
  });
  p
    ..cut(box(l - 5, 3, r + 5, 8, 2), _slate)
    ..fill(-2, floor, p.wide + 2, 102, p.own(ground))
    ..fill(-2, floor, p.wide + 2, floor + 1.4, ScenePaper.shadeOf(.24))
    // The paper goes on over the floor.
    ..area(
      corners([l, floor, r, floor, r + 12, 91, l - 12, 91]),
      p.own(const Color(0xFF9A6A55)),
    );
  if (!p.narrow) {
    // A soft light on its stand.
    final x = p.from(p.wide - 27, 0);
    if (p.dark) p.warm(x, 30, 70, strength: .4);
    p
      ..line(way([x, 34, x, 92]), _navy, 2)
      ..line(way([x - 11, 95, x, 82, x + 11, 95]), _navy, 2)
      ..cut(box(x - 18, 10, x + 18, 42, 2), _navy)
      ..lay(box(x - 15, 13, x + 15, 39, 1), const Color(0xFFFFF4D8));
  }
  p
    ..setOut(lead, small)
    ..frontOf(ground);
}
