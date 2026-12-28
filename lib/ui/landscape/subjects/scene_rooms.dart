import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'scene_paper.dart';
import 'scene_things.dart' show way;

/// The rooms in which a subject is studied. Each paints its wall, its window
/// and what stands at the back, then the table with the large thing and the
/// small ones. What everybody shares is here, and the rooms for making things
/// are in `scene_workrooms.dart`.

const _cream = SubjectPaper.cream, _linen = SubjectPaper.linen;
const _straw = SubjectPaper.straw;
const _navy = SubjectPaper.navy, _slate = SubjectPaper.slate;
const _gold = SubjectPaper.gold, _amber = SubjectPaper.amber;
const _coral = SubjectPaper.coral, _sky = SubjectPaper.sky;
const _mint = SubjectPaper.mint, _leaf = SubjectPaper.leaf;
const _steel = Color(0xFFAEBBC8);
const _wood = ScenePaper.wood, _woodLight = ScenePaper.woodLight;
const _woodDark = ScenePaper.woodDark;

/// Where the first window is, at its side of the room.
({double l, double r}) windowSpan(ScenePaper p, double broad, {double? at}) {
  final l = p.from(at ?? (p.narrow ? 13 : 28), broad);
  return (l: l, r: l + broad);
}

/// The same again, further on, where a wide room has space for it. With
/// [broad] it leaves out what the large thing would hide.
void repeated(
  ScenePaper p,
  double first,
  double step,
  void Function(double at) one, {
  double? broad,
}) {
  final lead = p.flip ? p.wide - p.lead : p.lead;
  for (var at = first; at < p.wide - 40; at += step) {
    if (broad != null && at + broad > lead - 48 && at < lead + 48) continue;
    one(at);
  }
}

/// Something flat that hangs on the wall.
void hung(ScenePaper p, Path path, Color color) => p
  ..area(path.shift(const Offset(1.4, 2.4)), ScenePaper.shadeOf(.16))
  ..lay(path, color);

/// A shelf on the wall, from [l] to [r].
void wallShelf(ScenePaper p, double l, double r, double y) => p
  ..fill(l + 1, y + 3, r + 1, y + 6, ScenePaper.shadeOf(.16))
  ..fill(l, y, r, y + 3, p.own(_woodLight));

// --- Computing, information systems, a trading desk -------------------------

/// A desk with work on the screens, which light the wall.
void paintStudy(
  ScenePaper p,
  SceneThing lead,
  List<SceneThing> small, {
  bool rack = false,
  bool city = false,
  double foot = 90,
}) {
  p.room(lamp: .34, lampAt: 46, glow: _sky);
  final at = windowSpan(p, 46);
  p.window(at.l, 8, at.r, 62, foot: 17, city: city);
  repeated(p, 178, 150, (more) {
    final l = p.from(more, 46);
    p.window(l, 8, l + 46, 62, foot: 17, sun: false, city: city);
  }, broad: rack ? 100 : 46);
  if (rack && !p.narrow) {
    final x = p.lead + 66 * p.sense;
    _rack(p, p.flip ? x - 40 : x);
  }
  p
    ..desk()
    ..lightOnTable(at.l, at.r)
    ..setOut(
      lead,
      small,
      foot: foot,
      size: p.narrow && lead.wide > 108 ? .93 : 1,
      beyond: rack ? 44 : 0,
    );
}

/// Machines behind the desk, with lights that say they are awake.
void _rack(ScenePaper p, double x) {
  p
    ..fill(x + 2, 12, x + 44, 84, ScenePaper.shadeOf(.18))
    ..lay(box(x, 9, x + 40, 84, 2), const Color(0xFF1C2A40));
  for (var i = 0; i < 8; i++) {
    final y = 13.0 + i * 8.6;
    p.lay(box(x + 3.4, y, x + 36.6, y + 6.6, .8), const Color(0xFF2C3E5A));
    final slots = Path();
    for (var at = x + 16; at < x + 34; at += 3) {
      slots.addRect(Rect.fromLTWH(at, y + 1.8, 1.5, 3));
    }
    p
      ..lay(slots, const Color(0xFF18253A))
      ..dot(x + 7, y + 3.3, 1.1, i % 3 == 1 ? _gold : _mint)
      ..dot(x + 11, y + 3.3, 1.1, i % 4 == 2 ? _coral : _mint);
  }
}

/// Charts that somebody has pinned up behind the desk.
void paintChartRoom(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  p.room();
  final at = windowSpan(p, 46);
  if (!p.narrow) p.window(at.l, 8, at.r, 62, foot: 15);
  // The cork board hangs behind the large thing.
  final first = p.narrow ? 11.0 : 96.0;
  final broad = math.min(p.wide - first - 10, 190.0);
  final l = p.from(first, broad), r = l + broad;
  hung(p, box(l - 3, 3, r + 3, 68, 1.4), _wood);
  p.lay(box(l, 6, r, 65), const Color(0xFFD9B384));
  final some = p.random(7);
  var x = l + 5;
  for (var i = some.nextInt(4); x < r - 26; i++) {
    final wide = 25.0 + some.nextInt(3) * 3, y = 10.0 + some.nextInt(3) * 2;
    hung(
      p,
      box(x, y, x + wide, y + 33),
      i.isEven ? _cream : const Color(0xFFF3E3C6),
    );
    p.at(x, y, 1, () => _smallChart(p, wide, i % 4));
    p.dot(x + wide / 2, y + 2, 1.5, _coral);
    x += wide + 6;
  }
  p.desk(top: const Color(0xFFB97F52), light: const Color(0xFFE2B27F));
  if (!p.narrow) p.lightOnTable(at.l, at.r);
  p.setOut(lead, small);
}

/// On a sheet that is [wide] and 33 high.
void _smallChart(ScenePaper p, double wide, int which) {
  const blue = Color(0xFF6C93BE);
  switch (which) {
    case 0:
      for (var i = 0; i < 5; i++) {
        final high = 6.0 + (i * 7 + 5) % 17;
        p.lay(box(4 + i * 4, 28 - high, 7 + i * 4, 28), i == 3 ? _coral : blue);
      }
    case 1:
      final pie = Rect.fromCircle(center: Offset(wide / 2, 16), radius: 9.4);
      p
        ..lay(Path()..addOval(pie), blue)
        ..lay(
          Path()
            ..moveTo(wide / 2, 16)
            ..arcTo(pie, -math.pi / 2, 2.2, false)
            ..close(),
          _gold,
        );
    case 2:
      p
        ..line(way([4, 6, 4, 28, wide - 4, 28]), _slate, 1)
        ..line(way([6, 24, 11, 19, 15, 21, wide - 5, 9]), _coral, 1.8);
    case _:
      for (var i = 0; i < 5; i++) {
        final y = 7.0 + i * 5;
        p.line(way([4, y, wide - 5 - i % 2 * 5, y]), _straw, 1.4);
      }
  }
}

// --- Laboratories -----------------------------------------------------------

void _whiteBench(ScenePaper p) => p.desk(
  top: const Color(0xFFE9E4D8),
  light: const Color(0xFFFFFDF6),
  body: mixed(p.ground, const Color(0xFF1B2B3C), .35),
);

/// A bench with a sink under the window, bottles on a shelf, tiles on the wall.
void paintLaboratory(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  final at = windowSpan(p, 48);
  p.room();
  // Tiles, from the bench up to a rail.
  const top = 42.0;
  final tiles = mixed(p.dim, _cream, p.dark ? .26 : .52);
  p.fill(-2, top, p.wide + 2, ScenePaper.table + 2, tiles);
  final joints = Path();
  for (var y = top + 8; y < 82; y += 8) {
    joints
      ..moveTo(-2, y)
      ..lineTo(p.wide + 2, y);
  }
  for (var x = 3.0; x < p.wide; x += 8) {
    joints
      ..moveTo(x, top)
      ..lineTo(x, 82);
  }
  p
    ..rule(joints, mixed(p.dim, tiles, .6), .7)
    ..fill(-2, top - 1, p.wide + 2, top + 2.4, p.own(ScenePaper.trim))
    ..fill(-2, top + 2.4, p.wide + 2, top + 3.8, ScenePaper.shadeOf(.12))
    ..window(at.l, 8, at.r, 62, foot: 13);
  p.flip
      ? _bottles(p, -4, at.l - 13, 26)
      : _bottles(p, at.r + 13, p.wide + 4, 26);
  _whiteBench(p);
  p.lightOnTable(at.l, at.r);
  // On a cover something else stands there.
  if (!p.narrow) p.at((at.l + at.r) / 2 - 3, 88, 1, () => _tap(p));
  p.setOut(lead, small);
}

/// A shelf on the wall with bottles of brown and clear glass.
void _bottles(ScenePaper p, double l, double r, double y) {
  if (r - l < 30) return;
  final some = p.random(3);
  wallShelf(p, l, r, y);
  const glass = [
    Color(0xFF9A5B2E),
    Color(0xFFB9D7DC),
    Color(0xFF4F8B83),
    Color(0xFF9A5B2E),
    Color(0xFFE7DFC9),
  ];
  for (var x = l + 4; x < r - 13;) {
    final wide = 7.0 + some.nextInt(3) * 1.6, high = 13.0 + some.nextInt(4) * 2;
    final color = glass[some.nextInt(glass.length)];
    final m = x + wide / 2;
    final body = Path()
      ..moveTo(x, y)
      ..lineTo(x, y - high * .66)
      ..quadraticBezierTo(x, y - high * .8, m - 1.7, y - high * .84)
      ..lineTo(m - 1.7, y - high)
      ..lineTo(m + 1.7, y - high)
      ..lineTo(m + 1.7, y - high * .84)
      ..quadraticBezierTo(x + wide, y - high * .8, x + wide, y - high * .66)
      ..lineTo(x + wide, y)
      ..close();
    p
      ..cut(body, color, lift: .5)
      ..light(body, box(x + .8, y - high, x + 2.2, y), .28)
      ..lay(box(x + .9, y - high * .52, x + wide - .9, y - high * .2), _cream)
      ..lay(box(m - 2.5, y - high - 2.2, m + 2.5, y - high + .6, .6), _navy);
    x += wide + (some.nextDouble() > .72 ? 9 : 2.2);
  }
}

/// A tap over its basin.
void _tap(ScenePaper p) => p
  ..lay(corners([-19, 1, 21, 1, 25, 6.4, -23, 6.4]), const Color(0xFF7C8B9B))
  ..lay(
    corners([-17, 2, 19, 2, 21.6, 5.4, -19.6, 5.4]),
    const Color(0xFF56677A),
  )
  ..strip(
    Path()
      ..moveTo(-9, 0)
      ..lineTo(-9, -22)
      ..arcToPoint(const Offset(7, -22), radius: const Radius.circular(8))
      ..lineTo(7, -16),
    _steel,
    3,
    lift: .8,
  )
  ..lay(box(-12, -3, -6, 1, .8), const Color(0xFF8595A5))
  ..line(way([-9, -9, -16, -11]), _coral, 2.6);

/// For what lives: a long low window with leaves in it, and a cabinet with
/// glasses in which something is kept.
void paintLifeRoom(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  p.room();
  final broad = p.narrow ? 74.0 : 108.0, panes = p.narrow ? 2 : 3;
  final at = windowSpan(p, broad, at: p.narrow ? 11 : 22);
  p.window(at.l, 14, at.r, 60, across: panes, down: 1, foot: 15);
  // They hang from a pot on the frame.
  final edge = p.flip ? at.r : at.l;
  for (final (i, long) in const [15.0, 27.0, 20.0].indexed) {
    final x = edge + (4 + i * 6) * p.sense;
    p.line(way([x, 9, x + p.sense, 9 + long]), _leaf, 1.1);
    for (var j = 1; 9 + j * 4 < 12 + long; j++) {
      p.lay(
        oval(x + (j.isEven ? 2.4 : -2.4), 8.0 + j * 4, 2.8, 1.7),
        i == 1 ? _mint : _leaf,
      );
    }
  }
  p.cut(
    p.flip
        ? box(edge - 21, 3, edge + 2, 10, 1.6)
        : box(edge - 2, 3, edge + 21, 10, 1.6),
    _amber,
    lift: .8,
  );
  final some = p.random(8);
  // Not right behind the large thing.
  final past = (p.flip ? p.wide - p.lead : p.lead) + 44;
  repeated(p, p.narrow ? p.wide : math.max(broad + 40, past), 82, (more) {
    final l = p.from(more, 66);
    hung(p, box(l, 5, l + 66, 68, 1.4), _woodLight);
    for (final (y, foot) in const [(8.0, 34.4), (38.0, 64.6)]) {
      final inside = box(l + 3, y, l + 63, foot);
      p
        ..lay(inside, mixed(_woodDark, _navy, .3))
        ..light(inside, corners([l, y, l + 24, y, l + 8, foot, l, foot]), .06);
      for (var x = l + 6.6; x < l + 54; x += 14) {
        p.at(
          x,
          foot,
          1,
          () => _jar(p, 14.0 + some.nextInt(3) * 2.4, some.nextInt(3)),
        );
      }
    }
  });
  _whiteBench(p);
  p
    ..lightOnTable(at.l, at.r, panes: panes)
    ..setOut(lead, small);
}

/// Something under a lid, 10 wide. Its left foot is at 0, 0.
void _jar(ScenePaper p, double high, int which) {
  p
    ..lay(box(0, -high, 10, 0, 1.6), const Color(0xFFCFE3DC))
    ..lay(box(0, -high * .76, 10, 0, 1.6), const Color(0xFFA3CBBA))
    ..lay(box(-.6, -high - 2.4, 10.6, -high + .6, .6), _navy);
  switch (which) {
    case 0:
      p
        ..line(way([5, -1.6, 5, -high * .64]), _leaf, 1.2)
        ..lay(oval(3.2, -5, 2, 1.2), _leaf)
        ..lay(oval(6.8, -7, 2, 1.2), _leaf);
    case 1:
      p
        ..lay(oval(5, -4.6, 3, 2.2), _coral)
        ..dot(5, -4.6, .9, _cream);
    case _:
      p.lay(oval(5, -4.4, 2.6, 3.2), _cream);
  }
}

/// For physics: a tall window, and instruments on their shelf.
void paintInstrumentRoom(
  ScenePaper p,
  SceneThing lead,
  List<SceneThing> small,
) {
  p.room();
  final at = windowSpan(p, 44);
  p.window(at.l, 6, at.r, 64, down: 3, foot: 15);
  final l = p.flip ? 7.0 : at.r + 15, r = p.flip ? at.l - 15 : p.wide - 7;
  if (r - l > 40) {
    wallShelf(p, l, r, 29);
    var x = l + 5;
    for (var i = p.random(6).nextInt(5); ; i++) {
      final wide = const [22.0, 15.0, 21.0, 13.0, 17.0][i % 5];
      if (x + wide > r - 3) break;
      p.at(x, 29, 1, () => _instrument(p, i % 5));
      x += wide + 7;
    }
  }
  p
    ..desk(top: const Color(0xFF9B6B4A), light: const Color(0xFFD0A075))
    ..lightOnTable(at.l, at.r)
    ..setOut(lead, small);
}

/// Its left foot stands at 0, 0.
void _instrument(ScenePaper p, int which) {
  switch (which) {
    case 0:
      // A dial.
      p
        ..cut(box(0, -20, 22, 0, 2), _navy, lift: .5)
        ..lay(box(2.4, -17.6, 19.6, -6, 1), _cream)
        ..line(
          Path()..addArc(
            const Rect.fromLTRB(4, -15.6, 18, -1.6),
            math.pi * 1.2,
            math.pi * .6,
          ),
          _slate,
          .9,
        )
        ..line(way([11, -7, 15, -14]), _coral, 1.1)
        ..dot(6, -3, 1.2, _gold)
        ..dot(16, -3, 1.2, _gold);
    case 1:
      // A coil.
      p
        ..cut(box(0, -3, 15, 0, .8), _woodDark, lift: .5)
        ..lay(box(2.4, -19, 12.6, -3), _amber);
      for (var y = -18.0; y < -4; y += 2.2) {
        p.line(way([2.4, y, 12.6, y - .7]), _gold, 1);
      }
      p.cut(oval(7.5, -20, 4.4, 2.2), _steel, lift: .4);
    case 2:
      // Weights.
      for (final (x, wide, high) in const [
        (0.0, 8.4, 12.0),
        (9.4, 6.4, 9.0),
        (16.6, 4.4, 6.4),
      ]) {
        final m = x + wide / 2;
        p
          ..cut(box(x, -high, x + wide, 0, .8), _gold, lift: .5)
          ..lay(box(m - .9, -high - 3, m + .9, -high), _amber)
          ..lay(oval(m, -high - 3, 1.8, 1.2), _gold);
      }
    case 3:
      // A lens.
      final glass = oval(6.5, -14.4, 6.4);
      p
        ..cut(box(1, -2.4, 12, 0, .8), _navy, lift: .5)
        ..lay(box(5.7, -8, 7.3, -2), _slate)
        ..lay(glass, _sky)
        ..light(glass, corners([0, -21, 7, -21, 2, -8, 0, -8]), .5)
        ..line(glass, _gold, 1.3);
    case _:
      // A magnet.
      p
        ..line(
          Path()
            ..moveTo(3, -1)
            ..lineTo(3, -11)
            ..arcToPoint(
              const Offset(14, -11),
              radius: const Radius.circular(5.5),
            )
            ..lineTo(14, -1),
          _coral,
          4.6,
          round: false,
        )
        ..lay(box(.7, -5, 5.3, 0), _cream)
        ..lay(box(11.7, -5, 16.3, 0), _cream);
  }
}

// --- Rooms for teaching -----------------------------------------------------

/// A wall with a blackboard, for what is on it in chalk.
void paintClassroom(
  ScenePaper p,
  SceneThing lead,
  List<SceneThing> small,
  void Function(ScenePaper p, double l, double r) chalk,
) {
  p.room();
  final at = windowSpan(p, 44);
  if (!p.narrow) p.window(at.l, 8, at.r, 62, foot: 14);
  final first = p.narrow ? 9.0 : 92.0;
  final broad = math.min(p.wide - first - 9, 230.0);
  final l = p.from(first, broad), r = l + broad;
  final board = box(l, 4, r, 67);
  hung(p, box(l - 3, 1, r + 3, 70, 1.4), _wood);
  p
    ..area(
      board,
      mixed(
        p.ground,
        p.dark ? const Color(0xFF10182A) : const Color(0xFF10202E),
        p.dark ? .74 : .66,
      ),
    )
    ..within(board, () {
      // Where it has been wiped.
      p.area(
        corners([l + 8, 70, l + 44, 0, l + 78, 0, l + 40, 70]),
        Colors.white.withValues(alpha: .035),
      );
      chalk(p, l, r);
    })
    ..lay(box(l + 8, 66, l + 16, 68.4, .8), _cream)
    ..lay(box(l + 19, 66, l + 24, 68.4, .8), _coral)
    ..lay(box(r - 24, 64.4, r - 10, 68.4, .8), _slate)
    ..cut(box(l - 5, 68, r + 5, 71.6, .8), _woodLight, lift: .8)
    ..desk(top: const Color(0xFFC08A5E), light: const Color(0xFFE8BE90));
  if (!p.narrow) p.lightOnTable(at.l, at.r);
  p.setOut(lead, small);
}

Color _chalk(ScenePaper p) => p.own(_cream).withValues(alpha: .62);

/// A circle with its radius, and further on a triangle.
void chalkGeometry(ScenePaper p, double l, double r) {
  final pen = _chalk(p);
  final x = p.flip ? r - 32 : l + 32;
  p
    ..rule(oval(x, 33, 21), pen, 1.4)
    ..rule(way([x, 33, x + 21 * p.sense, 33]), pen, 1.1)
    ..rule(way([x - 24, 59, x + 24, 59]), pen, 1.1)
    ..area(oval(x, 33, 1.6), pen);
  if (r - l < 150) return;
  final far = p.flip ? l + 14 : r - 60;
  p
    ..rule(corners([far, 56, far + 46, 56, far + 46, 20]), pen, 1.4)
    ..rule(way([far + 40, 56, far + 40, 50, far + 46, 50]), pen, 1);
}

/// Axes and a wave.
void chalkCurve(ScenePaper p, double l, double r) {
  final pen = _chalk(p);
  final wave = Path()..moveTo(l + 12, 35);
  for (var x = l + 12; x < r - 8; x += 2) {
    wave.lineTo(x, 35 - 19 * math.sin((x - l - 12) / 15));
  }
  p
    ..rule(way([l + 12, 10, l + 12, 60]), pen, 1.2)
    ..rule(way([l + 7, 35, r - 8, 35]), pen, 1.2)
    ..rule(wave, p.own(_gold).withValues(alpha: .8), 1.6);
}

/// The nets of two solids.
void chalkNets(ScenePaper p, double l, double r) {
  final pen = _chalk(p), net = Path();
  final x = p.flip ? r - 62 : l + 10;
  for (final (i, j) in const [(0, 1), (1, 1), (2, 1), (3, 1), (1, 0), (1, 2)]) {
    net.addRect(Rect.fromLTWH(x + i * 13, 14 + j * 13, 13, 13));
  }
  p.rule(net, pen, 1.3);
  if (r - l < 150) return;
  final far = p.flip ? l + 12 : r - 66;
  p
    ..rule(corners([far, 56, far + 52, 56, far + 26, 12]), pen, 1.3)
    ..rule(corners([far + 13, 34, far + 39, 34, far + 26, 56]), pen, 1.3);
}

/// Where children learn: their drawings on a string.
void paintSchoolRoom(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  p.room();
  final at = windowSpan(p, 46);
  p.window(at.l, 18, at.r, 62, foot: 14, down: 1);
  // It sags between its nails.
  double string(double x) =>
      5 + 6 * math.sin(math.pi * ((x + 2) / (p.wide + 4) * 2 % 1));
  final line = Path()..moveTo(-2, string(-2));
  for (var x = 0.0; x < p.wide + 4; x += 3) {
    line.lineTo(x, string(x));
  }
  p.rule(line, p.own(_linen), .9);
  var i = p.random(2).nextInt(4);
  for (var x = 9.0; x < p.wide - 14; x += 27, i++) {
    // One before the glass would hide the mountain.
    if (x + 18 > at.l - 5 && x < at.r + 5) continue;
    p.at(x, string(x + 9), 1, () => _drawing(p, i % 4));
  }
  p
    ..desk(top: const Color(0xFFD7A673), light: const Color(0xFFF2CFA0))
    ..lightOnTable(at.l, at.r)
    ..setOut(lead, small);
}

/// By a child, on a sheet of 18 by 22 that hangs from 0.
void _drawing(ScenePaper p, int which) {
  hung(p, box(0, 0, 18, 22), which.isEven ? _cream : const Color(0xFFF3E3C6));
  switch (which) {
    case 0:
      p
        ..dot(5, 8, 2.8, _gold)
        ..lay(corners([3, 19, 10, 9, 16, 19]), _mint);
    case 1:
      p
        ..lay(box(5, 11, 14, 19), _sky)
        ..lay(corners([3, 11.4, 9.5, 5, 16, 11.4]), _coral);
    case 2:
      p
        ..line(way([9, 19, 9, 11]), _leaf, 1.3)
        ..dot(9, 9.4, 3.8, _coral)
        ..dot(9, 9.4, 1.4, _gold);
    case _:
      p
        ..lay(oval(8, 13, 5, 3.4), _slate)
        ..lay(corners([12, 13, 16, 9.6, 16, 16.4]), _slate);
  }
  p.lay(box(7.4, -2, 10.4, 2.6, .6), _coral);
}

/// A large map on the wall: heights, a coast, one road.
void paintMapRoom(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  p.room();
  final at = windowSpan(p, 44);
  if (!p.narrow) p.window(at.l, 8, at.r, 62, foot: 14);
  final first = p.narrow ? 14.0 : 96.0;
  final broad = math.min(p.wide - first - 14, 190.0);
  final l = p.from(first, broad), r = l + broad;
  final sheet = box(l, 6, r, 68);
  hung(p, sheet, const Color(0xFFF1E2C4));
  p.within(sheet, () {
    p.lay(
      Path()
        ..moveTo(l, 53)
        ..cubicTo(l + broad * .3, 45, l + broad * .5, 66, r, 54)
        ..lineTo(r, 70)
        ..lineTo(l, 70)
        ..close(),
      const Color(0xFFA9CFDD),
    );
    for (final (across, y, turn) in const [(.24, 27.0, .3), (.70, 33.0, 1.1)]) {
      for (var i = 4; i > 0; i--) {
        final ring = Path(), size = i * (3.4 + broad * .012);
        ring.addPolygon([
          for (var a = 0.0; a < 2 * math.pi; a += .16)
            Offset(
              l + broad * across + math.cos(a) * size * 1.3 * _bumpy(a, turn),
              y + math.sin(a) * size * .8 * _bumpy(a, turn),
            ),
        ], true);
        p
          ..lay(
            ring,
            mixed(
              const Color(0xFFDDE3B8),
              const Color(0xFFC89B62),
              (4 - i) / 4,
            ),
          )
          ..line(ring, const Color(0xFFA77B4C), .7);
      }
    }
    p.line(
      Path()
        ..moveTo(l, 47)
        ..quadraticBezierTo(l + broad * .5, 40, l + broad * .48, 6),
      _coral,
      1.4,
    );
  });
  p
    ..cut(box(l - 4, 3, r + 4, 7.6, 1.6), _woodDark, lift: .8)
    ..cut(box(l - 4, 66.6, r + 4, 71, 1.6), _woodDark, lift: .8)
    ..desk(top: const Color(0xFFB97F52), light: const Color(0xFFE2B27F));
  if (!p.narrow) p.lightOnTable(at.l, at.r);
  p.setOut(lead, small);
}

double _bumpy(double a, double turn) =>
    1 + .2 * math.sin(a * 2 + turn) + .1 * math.sin(a * 3);

// --- Offices ----------------------------------------------------------------

/// High up, with the city outside. Either with [files] on shelves, or with a
/// window that is nearly the whole wall.
void paintOffice(
  ScenePaper p,
  SceneThing lead,
  List<SceneThing> small, {
  bool files = true,
}) {
  p.room();
  final broad = files ? 50.0 : (p.narrow ? 126.0 : 168.0);
  final at = windowSpan(p, broad, at: files ? null : (p.narrow ? 14 : 26));
  final panes = files ? 2 : 4;
  p.window(
    at.l,
    files ? 8 : 12,
    at.r,
    64,
    across: panes,
    down: files ? 2 : 1,
    foot: 16,
    city: true,
  );
  if (files) {
    final l = p.flip ? 7.0 : at.r + 15, r = p.flip ? at.l - 15 : p.wide - 7;
    if (r - l > 36) {
      _files(p, l, r, 32);
      _files(p, l, r, 64);
    }
  } else {
    repeated(p, broad + 56, 60, (more) {
      final l = p.from(more, 36);
      hung(p, box(l, 14, l + 36, 56), _navy);
      p
        ..lay(box(l + 3, 17, l + 33, 53), _cream)
        ..ridge(l + 5, 44, 26, 9, p.ground)
        ..lay(oval(l + 12, 27, 3), _gold);
    }, broad: 36);
  }
  p
    ..desk(top: const Color(0xFFA9714B), light: const Color(0xFFD9A678))
    ..lightOnTable(at.l, at.r, panes: panes)
    ..setOut(lead, small);
}

/// A shelf with files, a few of each colour together.
void _files(ScenePaper p, double l, double r, double y) {
  wallShelf(p, l, r, y);
  const colors = [_slate, _coral, _gold, _linen, Color(0xFF3F7F86), _navy];
  final some = p.random(y.round());
  var color = colors[some.nextInt(6)], left = 2 + some.nextInt(3);
  for (var x = l + 3; x < r - 11; x += 8.9) {
    if (left-- == 0) {
      color = colors[some.nextInt(6)];
      left = 1 + some.nextInt(3);
      x += some.nextInt(3) * 5;
      if (x > r - 11) break;
    }
    final back = box(x, y - 23, x + 8.4, y, .6);
    p
      ..cut(back, color, lift: .4)
      ..shade(back, box(x + 6.6, y - 24, x + 9, y), .16)
      ..lay(box(x + 1.8, y - 19, x + 6.2, y - 11, .4), _cream)
      ..dot(x + 4, y - 5, 1.5, _cream);
  }
}

/// A bank: the round door of the vault, and small doors beside it.
void paintVault(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  p.room();
  final x = p.from(p.narrow ? 46 : 80, 0);
  const y = 44.0;
  const metal = Color(0xFF9FAFBE);
  final start = p.narrow ? 96.0 : 134.0;
  final l = p.flip ? 6.0 : start, r = p.flip ? p.wide - start : p.wide - 6;
  final many = ((r - l + 2) / 19).floor();
  for (var i = 0; i < many; i++) {
    for (var top = 6.0; top < 74; top += 15) {
      final at = p.flip ? r - 17 - i * 19 : l + i * 19;
      final door = box(at, top, at + 17, top + 13, 1);
      p
        ..lay(door, metal)
        ..shade(door, box(at, top + 11.6, at + 17, top + 13), .16)
        ..lay(box(at + 4, top + 3, at + 13, top + 5.4, .6), _linen)
        ..dot(at + 8.5, top + 9, 1.4, _amber);
    }
  }
  p
    ..area(oval(x + 1.6, y + 3, 42), ScenePaper.shadeOf(.2))
    ..lay(oval(x, y, 42), const Color(0xFF6D7F93))
    ..lay(oval(x, y, 36), metal)
    ..shade(oval(x, y, 36), oval(x + 6, y + 7, 34), .1)
    ..lay(oval(x, y, 27), const Color(0xFF8495A7));
  for (var i = 0; i < 16; i++) {
    final a = i * math.pi / 8;
    p.dot(x + math.cos(a) * 39, y + math.sin(a) * 39, 1.5, _linen);
  }
  final wheel = Path();
  for (var i = 0; i < 3; i++) {
    final a = i * math.pi / 3 + .3;
    wheel
      ..moveTo(x - math.cos(a) * 17, y - math.sin(a) * 17)
      ..lineTo(x + math.cos(a) * 17, y + math.sin(a) * 17);
  }
  p
    ..strip(wheel, _gold, 2.8, lift: .8)
    ..strip(oval(x, y, 12), _gold, 2.8, lift: .8)
    ..cut(oval(x, y, 4.6), _amber, lift: .6)
    ..desk(
      top: const Color(0xFFE6DCC9),
      light: _cream,
      body: mixed(p.ground, _navy, .4),
    )
    ..setOut(lead, small);
}

// --- Law, history, books ----------------------------------------------------

/// Tall windows between columns, and with [books] a case full of law reports.
void paintChamber(
  ScenePaper p,
  SceneThing lead,
  List<SceneThing> small, {
  bool books = true,
}) {
  p.room();
  const step = 60.0;
  final first = p.narrow ? 23.0 : 38.0;
  final windows = books
      ? (p.narrow ? 1 : 2)
      : ((p.wide - first - 6) / step).floor();
  for (var i = 0; i < windows; i++) {
    final l = p.from(first + i * step, 34);
    p.window(l, 8, l + 34, 74, arch: true, down: 3, foot: 15, sun: i == 0);
    if (!books) curtains(p, l - 5, l + 39);
  }
  p
    ..fill(-2, 79, p.wide + 2, 84, mixed(p.dim, Colors.black, .22))
    ..fill(-2, 78, p.wide + 2, 79.6, p.own(ScenePaper.trim));
  for (var i = 0; i <= windows; i++) {
    column(p, p.from(first - 13 + i * step, 0));
  }
  if (books) {
    final at = first - 13 + windows * step + (p.narrow ? 13 : 17);
    p.flip
        ? _bookcase(p, -8, p.wide - at, _reports)
        : _bookcase(p, at, p.wide + 8, _reports);
  }
  final light = p.from(first, 34);
  p
    ..desk(top: const Color(0xFFA9683F), light: const Color(0xFFD79E6C))
    ..lightOnTable(light, light + 34)
    ..setOut(lead, small);
}

/// Curtains, tied back at both sides of a tall window.
void curtains(ScenePaper p, double l, double r) {
  for (final (at, way) in [(l, 1.0), (r, -1.0)]) {
    final cloth = Path()
      ..moveTo(at, 4)
      ..lineTo(at + way * 13, 4)
      ..cubicTo(at + way * 12, 26, at + way * 7, 40, at + way * 2, 48)
      ..cubicTo(at + way * 4, 58, at + way * 5, 68, at + way * 5, 78)
      ..lineTo(at - way * 1.6, 78)
      ..close();
    p
      ..cut(cloth, _coral, lift: .6)
      ..shade(
        cloth,
        corners([at + way * 5, 2, at + way * 8, 2, at + way * 2, 50, at, 50]),
        .14,
      )
      ..lay(
        box(
          math.min(at - way, at + way * 4),
          46,
          math.max(at - way, at + way * 4),
          49.4,
          1,
        ),
        _gold,
      );
  }
  p.cut(box(l - 3, 1.6, r + 3, 4.8, 1.4), _gold, lift: .6);
}

/// Of stone, from the floor up to [top].
void column(ScenePaper p, double x, {double top = 2, double foot = 82}) {
  const half = 7.0;
  final light = p.own(ScenePaper.trim);
  final dim = p.own(const Color(0xFFD5C09B));
  final (l, r) = p.flip ? (x - half - 4, x - half) : (x + half, x + half + 4);
  p
    ..fill(l, top + 7, r, foot - 2, ScenePaper.shadeOf(.14))
    ..fill(x - half, top + 4, x + half, foot, light);
  p.flip
      ? p.fill(x - half, top + 4, x - 2.4, foot, dim)
      : p.fill(x + 2.4, top + 4, x + half, foot, dim);
  for (final at in const [1.2, 4.4]) {
    final line = x - at * p.sense;
    p.fill(line - .5, top + 11, line + .5, foot - 10, dim);
  }
  p
    ..area(box(x - half - 3.4, top, x + half + 3.4, top + 5, 1), light)
    ..fill(x - half - 1.6, top + 5, x + half + 1.6, top + 7.4, dim)
    ..area(box(x - half - 3, foot - 8, x + half + 3, foot, 1), light);
  p.flip
      ? p.fill(x - half - 3, foot - 7.4, x - 2, foot, dim)
      : p.fill(x + 2, foot - 7.4, x + half + 3, foot, dim);
}

typedef _Books = ({List<Color> colors, int least, int more});

/// Bound volumes: long rows in one colour.
const _Books _reports = (
  colors: [
    Color(0xFF9C3F38),
    Color(0xFF2F6B56),
    Color(0xFF34548A),
    Color(0xFFC79A4A),
    Color(0xFF7D3A55),
  ],
  least: 3,
  more: 6,
);

/// And books of every kind.
const _Books _novels = (
  colors: [
    _coral,
    _cream,
    Color(0xFF3F7F86),
    _gold,
    Color(0xFF34548A),
    Color(0xFF7FA25E),
    _linen,
    Color(0xFF8B4A62),
    _sky,
  ],
  least: 1,
  more: 3,
);

/// A bookcase as high as the room.
void _bookcase(ScenePaper p, double l, double r, _Books books) {
  if (r - l < 20) return;
  final some = p.random(l.round() + 5);
  // It stays behind what is on the table.
  final back = mixed(p.ground, const Color(0xFF4A2C22), .6);
  p
    ..fill(l - 3, 3, r + 2, 82, p.own(const Color(0xFF7A4A30)))
    ..fill(l, 6, r, 80, mixed(p.own(const Color(0xFF4A2C22)), p.ground, .2))
    ..fill(l - 5, 1, r + 4, 4.6, p.own(_wood));
  for (final floor in const [22.0, 41.0, 60.0, 80.0]) {
    var color = books.colors[some.nextInt(books.colors.length)];
    var left = books.least + some.nextInt(books.more);
    var high = 12.0 + some.nextInt(3), wide = 4.6;
    final bands = Path();
    for (var x = l + 1.4; x < r - 5; x += wide + .3) {
      if (left-- == 0) {
        color = books.colors[some.nextInt(books.colors.length)];
        left = books.least + some.nextInt(books.more);
        high = 11.0 + some.nextInt(5);
        wide = 4 + some.nextInt(3) * .7;
        if (some.nextDouble() > .78) x += 4;
        if (x > r - 6) break;
      }
      final book = box(x, floor - high, x + wide, floor, .5);
      p
        ..lay(book, mixed(color, back, .34))
        ..shade(book, box(x + wide - 1.2, floor - 20, x + wide + 1, floor), .2);
      bands
        ..addRect(Rect.fromLTWH(x, floor - high + 2.6, wide - .2, 1))
        ..addRect(Rect.fromLTWH(x, floor - 4, wide - .2, 1));
    }
    p
      ..lay(bands, mixed(_gold, back, .36))
      ..fill(l - 3, floor, r + 2, floor + 2.6, p.own(const Color(0xFF8A5638)))
      ..fill(l, floor + 2.6, r, floor + 4.4, ScenePaper.shadeOf(.25));
  }
}

/// Books from wall to wall, a tall window between them, and a ladder. With
/// [reports] they are those of the courts.
void paintLibrary(
  ScenePaper p,
  SceneThing lead,
  List<SceneThing> small, {
  bool reports = false,
}) {
  p.room();
  final first = p.narrow ? 34.0 : 62.0;
  final at = windowSpan(p, 36, at: first);
  void between(double from, double to) => _bookcase(
    p,
    p.flip ? p.wide - to : from,
    p.flip ? p.wide - from : to,
    reports ? _reports : _novels,
  );

  p.window(at.l, 6, at.r, 74, arch: true, down: 3, foot: 15);
  between(-8, first - 12);
  var x = first + 36 + 14;
  for (; x + 190 < p.wide; x += 154) {
    between(x, x + 90);
    final l = p.from(x + 105, 34);
    p.window(l, 6, l + 34, 74, arch: true, down: 3, foot: 15, sun: false);
  }
  between(x, p.wide + 8);
  // The ladder leans against the shelves.
  if (!p.narrow) {
    final foot = p.from(first - 34, 0), top = foot - 6 * p.sense;
    p
      ..strip(way([foot - 8, 88, top - 6, 7]), _woodLight, 2.4)
      ..strip(way([foot + 8, 88, top + 6, 7]), _woodLight, 2.4);
    for (var i = 1; i < 8; i++) {
      final t = i / 8, x = foot + (top - foot) * t, half = 8 - 2 * t;
      p.line(
        way([x - half, 88 - 81 * t, x + half, 88 - 81 * t]),
        _woodLight,
        1.8,
      );
    }
  }
  p
    ..desk(top: const Color(0xFF9B6242), light: const Color(0xFFD19A6C))
    ..lightOnTable(at.l, at.r)
    ..setOut(lead, small);
}

/// Panels of wood, one tall window with curtains, and a clock.
void paintPanelledRoom(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  p.room();
  final at = windowSpan(p, 40, at: p.narrow ? 17 : 36);
  // They stop well below the words and leave the wall above them free.
  final panel = mixed(p.dim, _woodDark, .5);
  p
    ..fill(-2, 46, p.wide + 2, 82, panel)
    ..fill(-2, 44, p.wide + 2, 47.4, p.own(_wood))
    ..fill(-2, 47.4, p.wide + 2, 49, ScenePaper.shadeOf(.2));
  for (var x = 6.0; x < p.wide; x += 30) {
    p
      ..rule(box(x, 53, x + 22, 78), mixed(panel, Colors.black, .22), 1.4)
      ..rule(way([x, 78, x, 53, x + 22, 53]), mixed(panel, _wood, .4), .8);
  }
  p.window(at.l, 6, at.r, 74, down: 3, foot: 15);
  curtains(p, at.l - 7, at.r + 7);
  if (!p.narrow) _clockOnWall(p, p.from(108, 0), 24);
  repeated(p, 142, 74, (more) {
    final l = p.from(more, 44);
    hung(p, box(l, 10, l + 44, 39), _gold);
    p.within(box(l + 3, 13, l + 41, 36), () {
      p
        ..lay(box(l, 10, l + 44, 40), const Color(0xFFBFD8DE))
        ..ridge(l - 8, 31, 60, 12, p.own(const Color(0xFF7D93A6)))
        ..lay(box(l, 30.4, l + 44, 40), const Color(0xFF5F8B78));
    });
  }, broad: 44);
  p
    ..desk(top: const Color(0xFF8E5638), light: const Color(0xFFC68B5E))
    ..lightOnTable(at.l, at.r)
    ..setOut(lead, small);
}

void _clockOnWall(ScenePaper p, double x, double y) {
  hung(p, oval(x, y, 13), _amber);
  p
    ..lay(oval(x, y, 10.6), _cream)
    ..line(way([x, y, x, y - 7.4]), _navy, 1.4)
    ..line(way([x, y, x + 5.4, y + 3]), _navy, 1.4);
  for (var i = 0; i < 4; i++) {
    final a = i * math.pi / 2;
    p.dot(x + math.cos(a) * 8.8, y + math.sin(a) * 8.8, .8, _slate);
  }
}

// --- Health and the mind ----------------------------------------------------

/// A practice: clean tiles, a curtain on its rail, shapes to read from afar.
void paintPractice(ScenePaper p, SceneThing lead, List<SceneThing> small) {
  p.room();
  final at = windowSpan(p, 46);
  p
    ..fill(-2, 56, p.wide + 2, 82, mixed(p.dim, _cream, p.dark ? .22 : .42))
    ..fill(-2, 54.6, p.wide + 2, 57, p.own(ScenePaper.trim))
    ..window(at.l, 8, at.r, 60, across: 1, foot: 14);
  if (!p.narrow) p.at(p.from(92, 34), 8, 1, () => _eyeChart(p));
  // The curtain, half drawn, at the far side.
  final cloth = p.narrow ? 46.0 : 60.0;
  final l = p.flip ? -4.0 : p.wide - cloth, r = l + cloth + 4;
  p.flip
      ? p.fill(-4, 5, r + 20, 7, p.own(_steel))
      : p.fill(l - 20, 5, p.wide + 4, 7, p.own(_steel));
  final folds = box(l, 7, r, 84);
  p.cut(folds, const Color(0xFFBFE0D6), lift: .8);
  for (var x = l; x < r; x += 8) {
    p
      ..shade(folds, box(x + 5, 7, x + 8, 84), .1)
      ..lay(oval(x + 2, 6.2, 1.2, 2), _linen);
  }
  _whiteBench(p);
  p
    ..lightOnTable(at.l, at.r)
    ..setOut(lead, small);
}

/// Dots and squares that get smaller, on a sheet of 34 by 42.
void _eyeChart(ScenePaper p) {
  hung(p, box(0, 0, 34, 42, 1), _cream);
  var y = 8.0;
  for (final (i, size) in const [5.2, 4.0, 3.0, 2.0].indexed) {
    for (var j = 0; j <= i; j++) {
      final x = 17 + (j - i / 2) * (size * 2 + 2.4);
      p.lay(
        (i + j).isEven
            ? oval(x, y, size * .84)
            : box(x - size * .7, y - size * .7, x + size * .7, y + size * .7),
        _navy,
      );
    }
    y += size + 6.4;
  }
}

/// A quiet room to talk: a lamp, an armchair, pictures of nothing much.
void paintConsultingRoom(
  ScenePaper p,
  SceneThing lead,
  List<SceneThing> small,
) {
  p.room(lamp: 0);
  final at = windowSpan(p, 44);
  p.window(at.l, 8, at.r, 62, across: 1, down: 1, foot: 15);
  // A blind, let down a little.
  for (var y = 8.4; y < 18; y += 3.2) {
    p.fill(at.l, y, at.r, y + 2.2, p.own(_linen));
  }
  final first = p.narrow ? p.wide - 15 : 96.0;
  repeated(p, first + 24, 50, (more) {
    final large = more ~/ 50 % 2 == 0;
    final l = p.from(more, 34), high = large ? 34.0 : 28.0;
    hung(p, box(l, 10, l + 34, 10 + high), _cream);
    p.within(box(l + 3, 13, l + 31, 7 + high), () {
      p
        ..lay(box(l, 10, l + 34, 60), large ? _mint : _sky)
        ..lay(oval(l + 12, 8 + high, 14), _coral)
        ..lay(oval(l + 25, 5 + high, 11), _gold);
    });
  });
  // The lamp stands behind the table.
  final lamp = p.from(first, 0);
  final shade = corners([
    lamp - 8, 10, lamp + 8, 10, lamp + 13, 29, lamp - 13, 29, //
  ]);
  if (p.dark) p.warm(lamp, 30, 84, strength: .5);
  p
    ..lay(box(lamp - 1, 28, lamp + 1, 82), _amber)
    ..cut(shade, _gold)
    ..light(
      shade,
      corners([lamp - 8, 10, lamp, 10, lamp - 3, 29, lamp - 13, 29]),
      .24,
    );
  if (!p.narrow) {
    // The back of an armchair looks over the edge.
    final x = p.from(p.wide - 32, 0);
    final back = Path()
      ..moveTo(x - 24, 84)
      ..lineTo(x - 21, 56)
      ..quadraticBezierTo(x - 20, 46, x, 46)
      ..quadraticBezierTo(x + 20, 46, x + 21, 56)
      ..lineTo(x + 24, 84)
      ..close();
    p
      ..cut(back, const Color(0xFF3F7F86))
      ..light(back, box(x - 22, 44, x + 22, 50), .1)
      ..dot(x - 8, 61, 1.2, _navy)
      ..dot(x + 8, 61, 1.2, _navy);
  }
  p
    ..desk(top: const Color(0xFFC08A5E), light: const Color(0xFFE8BE90))
    ..lightOnTable(at.l, at.r)
    ..setOut(lead, small);
}
