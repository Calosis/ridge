import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../art_cache.dart';
import '../campus_sky.dart';
import '../landscape_look.dart';
import '../mountain_art.dart' show tracePoints;
import '../mountain_trace.dart';
import '../scene_light.dart';
import '../start/start_things.dart';

/// One part of a course as a stretch of the way up its mountain.
@immutable
class ClimbStretch {
  const ClimbStretch({required this.share, this.mark});

  /// How long it is: its share of the final mark, out of 100.
  final double share;

  /// How steep it is, from 0 to 1. Null for what is still ahead.
  final double? mark;

  @override
  bool operator ==(Object other) =>
      other is ClimbStretch && other.share == share && other.mark == mark;

  @override
  int get hashCode => Object.hash(share, mark);
}

/// The mountain of one course.
///
/// From left to right it is as long as the course, and as high as the marks
/// have led so far: a stretch of 20 with 60 % climbs by 12 of 100. So the way
/// only ever goes up, and what is ahead is as steep as it has to be.
@immutable
class Climb {
  const Climb({
    required this.stretches,
    required this.summit,
    this.goal = false,
  });

  /// Those that are behind come first.
  final List<ClimbStretch> stretches;

  /// How high the way ahead leads, out of 100.
  final double summit;

  /// Whether the summit is a mark that the student wants to reach.
  final bool goal;

  /// How many of [stretches] are behind.
  int get behind => stretches.where((stretch) => stretch.mark != null).length;

  double get walked => stretches.fold(
    0,
    (sum, stretch) => sum + (stretch.mark == null ? 0 : stretch.share),
  );

  double get earned => stretches.fold(
    0,
    (sum, stretch) => sum + (stretch.mark ?? 0) * stretch.share,
  );

  /// The highest point of the way.
  double get highest => math.max(summit, earned);

  @override
  bool operator ==(Object other) =>
      other is Climb &&
      listEquals(other.stretches, stretches) &&
      other.summit == summit &&
      other.goal == goal;

  @override
  int get hashCode => Object.hash(Object.hashAll(stretches), summit, goal);
}

/// How large a [Climb] is painted. The ground is y = 0.
@immutable
class ClimbLayout {
  const ClimbLayout({required this.width, required this.high, this.top = 100});

  final double width;

  /// The height of [top], in pixels above the valley. That is 100, unless
  /// there were bonus points for more.
  final double high, top;

  /// The way begins a little inside, and behind the summit it goes down again.
  double get start => 22;
  double get end => width * .885;

  /// The valley that the way begins in.
  static const valley = 17.0;

  double x(double share) => start + (end - start) * share / 100;
  double y(double height) => -valley - high * height / top;

  @override
  bool operator ==(Object other) =>
      other is ClimbLayout &&
      other.width == width &&
      other.high == high &&
      other.top == top;

  @override
  int get hashCode => Object.hash(width, high, top);
}

/// The mountain of a [Climb] in one light: once in the pigment of the course,
/// for what is behind, and once far away and pale, for what is ahead.
class ClimbArt {
  ClimbArt(this.climb, this.layout, this.look, this.pigment)
    : light = SceneLight(look.sky, look.light.city) {
    _ridge = _line();
    outline = Path()
      ..addPolygon([
        ..._ridge,
        Offset(layout.width + 30, 40),
        const Offset(-30, 40),
      ], true);
    rock = recordPicture((c) => _mountain(c, pale: false));
    ahead = recordPicture((c) => _mountain(c, pale: true));
    ground = recordPicture(_hills);
    bag = recordPicture((c) {
      // On a ridge there is no ground for its shadow.
      c.clipRect(const Rect.fromLTRB(-20, -40, 20, .4));
      paintBackpack(StartPaper(c, light));
    });
    flag = recordPicture(_flag);
  }

  final Climb climb;
  final ClimbLayout layout;
  final LandscapeLook look;
  final SceneLight light;
  final Color pigment;

  late final List<Offset> _ridge;
  late final Path outline;
  late final ui.Picture rock, ahead, ground, bag, flag;

  CampusSky get _sky => look.sky;

  bool shows(
    Climb climb,
    ClimbLayout layout,
    LandscapeLook look,
    Color pigment,
  ) =>
      climb == this.climb &&
      layout == this.layout &&
      look == this.look &&
      pigment == this.pigment;

  void dispose() {
    for (final picture in [rock, ahead, ground, bag, flag]) {
      picture.dispose();
    }
  }

  /// Where one stretch ends and the next begins, on the skyline.
  late final List<Offset> nodes = () {
    var share = 0.0, height = 0.0;
    final ahead = 100 - climb.walked;
    final rest = climb.summit - climb.earned;
    return [
      Offset(layout.x(0), layout.y(0)),
      for (final stretch in climb.stretches)
        Offset(
          layout.x(share += stretch.share),
          layout.y(
            height += stretch.mark == null
                ? rest * stretch.share / ahead
                : stretch.mark! * stretch.share,
          ),
        ),
    ];
  }();

  /// The skyline between the nodes is rock, not a ruler: it leaves the straight
  /// way a little, and comes back to it at every node.
  List<Offset> _line() {
    final line = <Offset>[Offset(-30, nodes.first.dy + 9)];
    void rough(Offset a, Offset b, int seed) {
      final wide = b.dx - a.dx;
      final steps = math.max(1, (wide / 7).round());
      // A flat stretch is a flat one: the rock never climbs by more than that.
      final by = [wide * .09, 7.5, 1 + (a.dy - b.dy) * .24].reduce(math.min);
      for (var i = 0; i < steps; i++) {
        final t = i / steps;
        final hold = math.sin(t * math.pi);
        final p = Offset.lerp(a, b, t)!;
        final wave =
            .55 * math.sin(t * math.pi * 2 * (wide / 74) + seed * 1.7) +
            .3 * math.sin(p.dx / 6.1 + seed) +
            .25 * math.sin(p.dx / 13.7 + seed * 2.3);
        line.add(p.translate(0, wave * by * math.min(1, hold * 1.8)));
      }
    }

    for (var i = 1; i < nodes.length; i++) {
      rough(nodes[i - 1], nodes[i], i);
    }
    // Behind the summit it goes down, out of the picture.
    final top = nodes.last;
    line
      ..add(top)
      ..add(top.translate(9, 1.5))
      ..add(top.translate(17, 9))
      ..add(top.translate(27, 13))
      ..add(top.translate(41, 30))
      ..add(top.translate(56, 38))
      ..add(top.translate(90, 74));
    return line;
  }

  /// How high the mountain is at [x], as a y above the ground.
  double skyline(double x) {
    for (var i = 1; i < _ridge.length; i++) {
      final a = _ridge[i - 1], b = _ridge[i];
      if (x > b.dx) continue;
      return b.dx == a.dx
          ? b.dy
          : lerpDouble(a.dy, b.dy, (x - a.dx) / (b.dx - a.dx))!;
    }
    return 0;
  }

  /// How the fold at node [i] runs down to the ground.
  List<Offset> _fold(int i) {
    final top = nodes[i], high = -top.dy;
    return [
      for (final (k, bend) in _bends.indexed)
        Offset(top.dx + bend * high, top.dy * (1 - k / (_bends.length - 1))),
    ];
  }

  static const _bends = [.0, .012, .0, -.03, -.035, .01, .05, .06];
  static const _fullness = [.0, .12, .3, .42, .62, .7, .86, .9];

  /// All that is to the left of the fold at node [i].
  Path before(int i) => Path()
    ..addPolygon([
      const Offset(-60, 40),
      Offset(-60, nodes[i].dy - 60),
      nodes[i].translate(0, -60),
      ..._fold(i),
      Offset(nodes[i].dx + _bends.last * -nodes[i].dy, 40),
    ], true);

  final _stretches = <int, Path>{};

  /// The rock under stretch [i].
  Path under(int i) => _stretches[i] ??= () {
    var path = outline;
    if (i < climb.stretches.length - 1) {
      path = Path.combine(PathOperation.intersect, path, before(i + 1));
    }
    return i == 0
        ? path
        : Path.combine(PathOperation.difference, path, before(i));
  }();

  static final _table = [
    for (final p in tracePoints(MountainTrace.table.skyline)) p,
  ];

  static double _tableAt(double x) {
    for (var i = 1; i < _table.length; i++) {
      final a = _table[i - 1], b = _table[i];
      if (x < a.dx || x > b.dx || b.dx == a.dx) continue;
      return lerpDouble(a.dy, b.dy, (x - a.dx) / (b.dx - a.dx))!;
    }
    return 0;
  }

  static const _from = 236.0, _to = 520.0;

  /// The real rock of Table Mountain, laid over this mountain.
  Path _faces(String outlines) {
    final path = Path()..fillType = PathFillType.evenOdd;
    if (outlines.isEmpty) return path;
    for (final outline in outlines.split(';')) {
      path.addPolygon([
        for (final p in tracePoints(outline))
          () {
            final x = (p.dx - _from) / (_to - _from) * (layout.width + 40) - 20;
            final high = _tableAt(p.dx);
            final up = high > -4 ? 0.0 : (p.dy / high).clamp(0.0, 1.0);
            return Offset(x, skyline(x) * up);
          }(),
      ], true);
    }
    return path;
  }

  /// A pigment in the light of this hour. The evening makes it deeper, not
  /// grey.
  Color _seen(Color own) {
    final evening = mixed(mixed(_sky.shade, Colors.white, .5), _sky.bottom, .2);
    final by = mixed(
      Colors.white,
      evening,
      _sky.isDark ? .12 + .55 * light.lamps : .7 * light.lamps,
    );
    return Color.from(
      alpha: 1,
      red: own.r * by.r,
      green: own.g * by.g,
      blue: own.b * by.b,
    );
  }

  Color get air => _sky.isDark
      ? mixed(_sky.mid, _sky.bottom, .1)
      : mixed(_sky.bottom, _sky.mid, .25);

  void _mountain(Canvas c, {required bool pale}) {
    final own = pale ? mixed(_seen(pigment), air, .7) : _seen(pigment);
    final lit = mixed(own, _sky.light, pale ? .34 : .62);
    final dark = mixed(
      own,
      mixed(_sky.shade, Colors.black, pale ? .1 : .72),
      pale ? .3 : .62,
    );
    final top = Offset(0, nodes.last.dy);
    c
      ..drawPath(
        outline,
        Paint()
          ..shader = ui.Gradient.linear(
            top,
            Offset.zero,
            [own, own, mixed(own, _sky.bottom, pale ? .5 : .3)],
            const [0, .5, 1],
          ),
      )
      ..save()
      ..clipPath(outline);
    void face(Path path, double tone, [double strength = 1]) {
      final amount = (tone.abs() * strength).clamp(0.0, .7);
      if (amount < .015) return;
      final color = tone > 0 ? lit : dark;
      c.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            top,
            Offset.zero,
            [
              color.withValues(alpha: amount),
              color.withValues(alpha: amount * .95),
              color.withValues(alpha: amount * .45),
            ],
            const [0, .7, 1],
          ),
      );
    }

    const trace = MountainTrace.table;
    final tones = look.light;
    face(_faces(trace.cliff), .1);
    face(_faces(trace.east), tones.east, 1.5);
    face(_faces(trace.west), tones.west, 1.5);
    face(_faces(trace.eastSteep), tones.eastSteep - tones.east, 1.7);
    face(_faces(trace.westSteep), tones.westSteep - tones.west, 1.7);

    // A fold where one stretch ends: its near side lies in the shade, and what
    // begins there catches the light.
    for (var i = 1; i < nodes.length - 1; i++) {
      final fold = _fold(i);
      void side(double wide, Color color, double strength) => c.drawPath(
        Path()..addPolygon([
          ...fold,
          for (final (k, p) in fold.indexed.toList().reversed)
            p.translate(wide * _fullness[k] * -nodes[i].dy, 0),
        ], true),
        Paint()
          ..shader = ui.Gradient.linear(nodes[i], Offset.zero, [
            color.withValues(alpha: strength),
            color.withValues(alpha: strength * .15),
          ]),
      );
      side(-.26, dark, .62);
      side(.17, lit, .5);
    }
    if (!pale) _path(c);
    c
      ..drawPath(
        Path.combine(
          PathOperation.difference,
          outline,
          outline.shift(const Offset(-1.1, 1.1)),
        ),
        Paint()
          ..color = mixed(
            own,
            _sky.light,
            .7,
          ).withValues(alpha: .35 + .4 * tones.rim.abs()),
      )
      ..restore();
  }

  /// How far under the skyline the path runs.
  static const _below = 7.0;

  /// The path that has been walked, all along the ridge.
  void _path(Canvas c) {
    final path = Path();
    for (final (i, p) in _ridge.indexed) {
      i == 0
          ? path.moveTo(p.dx, p.dy + _below)
          : path.lineTo(p.dx, p.dy + _below);
    }
    c.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeJoin = StrokeJoin.round
        ..color = mixed(
          _seen(pigment),
          _sky.isDark ? _sky.light : Colors.white,
          .62,
        ).withValues(alpha: .7),
    );
  }

  /// How high the flag stands on the summit.
  static const flagHigh = 27.0;

  /// On the summit that the student chose, and a dotted way up to it.
  void _flag(Canvas c) {
    final top = nodes.last, p = StartPaper(c, light);
    for (var x = nodes[climb.behind].dx + 20; x < top.dx - 8; x += 8.5) {
      c.drawCircle(
        Offset(x, skyline(x) + _below),
        1.25,
        Paint()..color = _sky.text.withValues(alpha: .5),
      );
    }
    c
      ..save()
      ..translate(top.dx, top.dy);
    p
      ..line(
        Path()
          ..moveTo(0, 2)
          ..lineTo(0, -flagHigh),
        const Color(0xFF7A5C44),
        1.9,
      )
      ..cut(
        Path()
          ..moveTo(.8, -flagHigh)
          ..lineTo(17, -flagHigh + 5.4)
          ..lineTo(.8, -flagHigh + 10.8)
          ..close(),
        StartPaper.gold,
        lift: .5,
      );
    c.restore();
  }

  /// Soft land far behind, in the colours of the air.
  void _hills(Canvas c) {
    final h = layout.high;
    for (final (top, far, phase) in const [(.34, .6, .3), (.2, .4, 2.1)]) {
      final path = Path()..moveTo(-60, 30);
      for (var x = -60.0; x <= layout.width + 60; x += 12) {
        path.lineTo(
          x,
          -h *
              (top +
                  .045 * math.sin(x / 61 + phase) +
                  .025 * math.sin(x / 27 + phase * 2)),
        );
      }
      path
        ..lineTo(layout.width + 60, 30)
        ..close();
      // The marks along the way stand in front of them.
      final color = _sky.behindText(mixed(_sky.back, _sky.bottom, far));
      c.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, -h * top), Offset.zero, [
            color,
            _sky.behindText(mixed(color, _sky.bottom, .7)),
          ]),
      );
    }
  }
}

/// The way up a [ClimbArt], as far as [walk] has come, and one stretch of it in
/// front.
class ClimbPainter extends CustomPainter {
  ClimbPainter(
    this.art, {
    required this.walk,
    required this.front,
    required this.forward,
    this.bag = true,
  }) : super(repaint: Listenable.merge([walk, front]));

  final ClimbArt art;
  final Animation<double> walk, front;

  /// How far a stretch has come forward, from 0 to 1.
  final double Function(int index) forward;

  /// Whether somebody is on the way.
  final bool bag;

  /// How large the bag is on the mountain. It is 30 high.
  static const bagScale = .74;

  @override
  void paint(Canvas canvas, Size size) {
    final climb = art.climb;
    canvas
      ..clipRect(Offset.zero & size)
      ..translate(0, size.height)
      ..drawPicture(art.ground);
    if (climb.behind < climb.stretches.length || walk.value < 1) {
      canvas.drawPicture(art.ahead);
    }

    final from = art.nodes.first, to = art.nodes[climb.behind];
    final x = lerpDouble(from.dx, to.dx, walk.value)!;
    if (climb.behind > 0) {
      canvas.save();
      if (climb.behind < climb.stretches.length || walk.value < 1) {
        canvas.clipPath(art.before(climb.behind).shift(Offset(x - to.dx, 0)));
      }
      canvas
        ..drawPicture(art.rock)
        ..restore();
    }

    // Whatever isn't meant goes under a thin sheet of air.
    final many = climb.stretches.length;
    final most = [
      0.0,
      for (var i = 0; i < many; i++) forward(i),
    ].reduce(math.max);
    if (most > 0) {
      for (var i = 0; i < many; i++) {
        final behind = most - forward(i);
        if (behind <= 0) continue;
        canvas.drawPath(
          art.under(i),
          Paint()..color = art.air.withValues(alpha: .62 * behind),
        );
      }
    }

    if (climb.goal) canvas.drawPicture(art.flag);
    if (!bag) return;
    canvas
      ..translate(x, art.skyline(x) + 1.5)
      ..scale(bagScale)
      ..drawPicture(art.bag);
  }

  @override
  bool shouldRepaint(ClimbPainter old) => old.art != art || old.bag != bag;
}
