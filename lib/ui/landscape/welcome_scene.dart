import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import 'campus_animals.dart';
import 'campus_sky.dart';
import 'celestial.dart';
import 'jammie_bus.dart';
import 'landscape_look.dart';
import 'mountain_art.dart';
import 'mountain_trace.dart';
import 'paper_trees.dart';
import 'ridge_word.dart';
import 'scene_light.dart';
import 'sky_art.dart';

/// Where everything stands in a scene of one size.
///
/// The name and the mountain belong together and grow as one. What is left of
/// the height goes to the sky and to the slopes in front.
@immutable
class WelcomeFrame {
  const WelcomeFrame._({
    required this.size,
    required this.aside,
    required this.unit,
    required this.middle,
    required this.table,
    required this.crest,
    required this.near,
  });

  /// With [aside] the hill of the page comes in from the right and the name
  /// keeps the left. Otherwise the page begins at [crest], under the scene.
  factory WelcomeFrame(
    Size size, {
    required EdgeInsets insets,
    required double crest,
    bool aside = false,
  }) {
    final room = aside ? size.width * .50 - insets.left : size.width;
    final margin = (room * .035).clamp(12.0, 40.0);
    final open = crest - insets.top;
    const emblem = _above + _height;
    // With little height the mountain goes on without the road, but never
    // without some ground before it.
    const least = 38.0;
    final whole = (open - 8) / (emblem + _ground);
    final unit = math
        .min(
          (room - margin * 2) / (RidgeWord.wide * _type),
          whole > .8 ? whole : math.min(.8, (open - 8 - least) / emblem),
        )
        .clamp(.4, 1.8)
        .toDouble();
    final rest = open - unit * emblem;
    final ground = math
        .max(rest * (aside ? .6 : .46), math.min(rest - 8, _ground * unit))
        .clamp(least, 116 * math.max(unit, .9))
        .toDouble();
    return WelcomeFrame._(
      size: size,
      aside: aside,
      unit: unit,
      middle: aside ? insets.left + room / 2 : size.width / 2,
      table: crest - ground - unit * _height,
      crest: crest,
      near: (ground / 104).clamp(.3, 1.5),
    );
  }

  /// At [unit] 1: the type size of the name, what stands over the table, how
  /// high the table is, how large the mountain is drawn, and what the slopes
  /// with the road need.
  static const _type = 116.0, _above = 106.0, _height = 115.6;
  static const _zoom = 1.36, _ground = 70.0;

  final Size size;
  final bool aside;
  final double unit;

  /// The middle of the name, and the height of the table.
  final double middle;
  final double table;

  /// Where the road runs, at the middle of a phone.
  final double crest;

  /// How large the trees and the bus are.
  final double near;

  /// Whether there is room for the road with its bus.
  bool get hasRoad => near > .5;

  double get foot => table + unit * _height;
  double get zoom => unit * _zoom;

  RidgeWord get word => RidgeWord(unit * _type);

  /// The left end of the line the letters stand on, just behind the ridge.
  Offset get base => Offset(
    middle - RidgeWord.wide * _type * unit / 2 - 3 * unit,
    table + 8.5 * unit,
  );

  Offset get dot => base + word.dot;

  /// Where the panorama begins.
  double get left => middle - 379 * zoom;

  double road(double x) {
    final along = aside ? x / size.width * 1.7 : x / size.width;
    final bow = 13 * near.clamp(.5, 1.2);
    return crest + bow * (1 - math.sin(math.pi * (.1 + .8 * along)));
  }

  @override
  bool operator ==(Object other) =>
      other is WelcomeFrame &&
      other.size == size &&
      other.aside == aside &&
      other.unit == unit &&
      other.middle == middle &&
      other.table == table &&
      other.crest == crest;

  @override
  int get hashCode => Object.hash(size, aside, unit, middle, table, crest);
}

/// The hour over the welcome page. The light on the mountain comes from the
/// dot of the i, wherever the sun really stands.
@immutable
class WelcomeHour {
  factory WelcomeHour(DateTime date, Brightness brightness, Color paper) {
    final sun = capeTownSun(date), hour = date.hour + date.minute / 60;
    final up = hour > sun.rise - .3 && hour < sun.set + .3;
    return WelcomeHour._(
      CampusSky.at(date).forAppearance(brightness),
      MountainLight.at(date, null),
      paper,
      up ? null : (moonPhase(date) * 60).round() / 60,
    );
  }

  const WelcomeHour._(this.sky, this.light, this.paper, this.moon);

  final CampusSky sky;
  final MountainLight light;
  final Color paper;

  /// How full the moon is, when it stands there instead of the sun.
  final double? moon;

  SceneLight get near => SceneLight(sky, light.city);

  /// [left] for what stands to the right of the dot.
  LandscapeLook look({required bool left}) => LandscapeLook(
    sky: sky,
    canvas: paper,
    light: (light.rim <= 0) == left
        ? light
        : MountainLight(
            east: light.west,
            eastSteep: light.westSteep,
            west: light.east,
            westSteep: light.eastSteep,
            cliff: light.cliff,
            rim: -light.rim,
            city: light.city,
          ),
  );

  /// After dark the owl has the place of the dassie.
  bool get late => light.city >= .6;

  /// What changes at once instead of little by little.
  Object get turn => (paper, sky.isDark, moon == null, late);

  @override
  bool operator ==(Object other) =>
      other is WelcomeHour &&
      other.sky == sky &&
      other.light == light &&
      other.paper == paper &&
      other.moon == moon;

  @override
  int get hashCode => Object.hash(sky, light, paper, moon);
}

/// The first picture of Ridge: its name comes up behind the mountain it is
/// named after, and the sun or the moon of this hour is the dot of the i.
///
/// Every part is painted once. While [opening] runs from 0 to 1 only layers
/// move, and the line of the ridge is drawn.
class WelcomeScene extends StatelessWidget {
  const WelcomeScene({
    super.key,
    required this.frame,
    required this.hour,
    required this.opening,
  });

  final WelcomeFrame frame;
  final WelcomeHour hour;
  final Animation<double> opening;

  Animation<double> _part(
    double from,
    double to, [
    Curve curve = Curves.easeOutCubic,
  ]) => opening.drive(CurveTween(curve: Interval(from, to, curve: curve)));

  /// Never quite gone before its time, so that it is painted with the first
  /// frame and not in the middle of the opening.
  Widget _fading(Animation<double> part, Widget child) => FadeTransition(
    opacity: part.drive(Tween(begin: .004, end: 1)),
    child: child,
  );

  Widget _still(void Function(Canvas) paint) => RepaintBoundary(
    child: CustomPaint(
      painter: _Layer((frame, hour), paint),
      size: Size.infinite,
    ),
  );

  /// [far] is where it comes from.
  Widget _moving(Animation<double> part, Offset far, Widget child) =>
      AnimatedBuilder(
        animation: part,
        child: child,
        builder: (_, child) =>
            Transform.translate(offset: far * (1 - part.value), child: child),
      );

  @override
  Widget build(BuildContext context) {
    final u = frame.unit;
    return ExcludeSemantics(
      child: AnimatedSwitcher(
        duration: context.reduceMotion ? Duration.zero : RidgeMotion.sky,
        child: Stack(
          key: ValueKey(hour.turn),
          fit: StackFit.expand,
          children: [
            _still(_sky),
            _fading(
              _part(.40, .56),
              _moving(_part(.44, 1), Offset(0, 118 * u), _still(_dot)),
            ),
            _fading(
              // Once the mountain is there to come up behind.
              _part(.37, .39, const Threshold(.5)),
              _moving(
                _part(.38, .78, RidgeMotion.enter),
                Offset(0, 108 * u),
                Stack(
                  fit: StackFit.expand,
                  children: [_still(_letters), _sitting()],
                ),
              ),
            ),
            _fading(_part(.14, .38, Curves.easeInOut), _still(_mountain)),
            RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: _RidgeDrawn(frame, RidgeWord.ink(hour.sky), opening),
              ),
            ),
            _still(_slopes),
            if (frame.hasRoad)
              _moving(
                _part(.1, .95, Curves.easeOutQuart),
                Offset(-_busStop - 20, 0),
                _still(_bus),
              ),
            _still(
              (c) => c.drawPath(
                _page(frame.hasRoad ? 9 * _roadWide : 0),
                Paint()..color = hour.paper,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _letters(Canvas c) {
    c.translate(frame.base.dx, frame.base.dy);
    frame.word.paint(c, hour.sky);
  }

  Widget _sitting() {
    final at = frame.base + frame.word.perch;
    return ScaleTransition(
      scale: _part(
        .74,
        .97,
        Curves.easeOutBack,
      ).drive(Tween(begin: .01, end: 1)),
      alignment: Alignment(
        at.dx / frame.size.width * 2 - 1,
        at.dy / frame.size.height * 2 - 1,
      ),
      child: _still((c) {
        c
          ..translate(at.dx, at.dy + frame.unit)
          ..scale(frame.unit);
        hour.late ? paintOwl(c, hour.near) : paintDassie(c, hour.near);
      }),
    );
  }

  double get _roadWide => frame.near.clamp(.7, 1.3);

  void _sky(Canvas c) {
    final size = frame.size, sky = hour.sky;
    final foot = frame.foot + 14 * frame.unit;
    // The evening stays off the letters: it begins at the ridge.
    final ridge = frame.table + 14 * frame.unit;
    c.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, foot),
          [sky.top, sky.mid, sky.bottom],
          [0, ridge / foot, 1],
        ),
    );
    if (sky.stars <= .1) return;

    final word = Rect.fromLTRB(
      frame.base.dx - 8,
      frame.table - 104 * frame.unit,
      frame.base.dx + frame.word.width + 8,
      ridge,
    );
    final random = math.Random(11), star = Paint();
    final many = (size.width * ridge / 850).round().clamp(60, 420);
    for (var i = 0; i < many; i++) {
      final at = Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * ridge,
      );
      final r = .35 + math.pow(random.nextDouble(), 3) * .95;
      final strength =
          (.35 + .6 * random.nextDouble()) * (1 - .6 * at.dy / ridge);
      if (word.contains(at)) continue;
      c.drawCircle(
        at,
        r,
        star..color = Colors.white.withValues(alpha: sky.stars * strength),
      );
    }
  }

  void _dot(Canvas c) {
    final u = frame.unit;
    c
      ..translate(frame.dot.dx, frame.dot.dy)
      ..save()
      ..scale(165 * u, 130 * u)
      ..drawPicture(SkyArt.of(hour.sky, moon: hour.moon).glow)
      ..restore();
    paintDot(c, hour.sky, RidgeWord.dotRadius * frame.word.size, hour.moon);
  }

  void _mountain(Canvas c) {
    // Devil's Peak has the dot on its right, everything else on its left.
    final rest = MountainArt.of(hour.look(left: true));
    final peak = MountainArt.of(hour.look(left: false));
    c
      ..translate(frame.left, frame.foot)
      ..scale(frame.zoom);
    for (final massif in Massif.values) {
      if (massif == Massif.boland) continue;
      final art = massif == Massif.devilsPeak ? peak : rest;
      c.drawPicture(art.massifs[massif.index]);
    }
    if (rest.city case final city?) c.drawPicture(city);
  }

  /// Soft land from edge to edge, by its depths under the mountain.
  Path _land(List<double> depths) {
    final w = frame.size.width, h = frame.size.height;
    final deep = (frame.crest - frame.foot) / 96;
    final y = [for (final depth in depths) frame.foot + depth * deep];
    return Path()
      ..moveTo(0, y[0])
      ..cubicTo(w * .18, y[1], w * .32, y[2], w * .5, y[3])
      ..cubicTo(w * .68, y[4], w * .82, y[5], w, y[6])
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
  }

  /// The land along the road as far as [end], [under] the edge of the road.
  Path _flat(double under, double end) {
    final h = frame.size.height + 4;
    final path = Path()
      ..moveTo(-4, h)
      ..lineTo(-4, frame.road(-4) + under);
    for (var x = 0.0; x < end; x += 6) {
      path.lineTo(x, frame.road(x) + under);
    }
    return path
      ..lineTo(end, frame.road(end) + under)
      ..lineTo(end, h);
  }

  /// The near hill, in the colour of the page.
  Path _page(double under) {
    final w = frame.size.width, h = frame.size.height;
    if (!frame.aside) return _flat(under, w + 4)..close();
    final flat = w * .34, y = frame.road(flat) + under;
    return _flat(under, flat)
      ..lineTo(flat, y)
      ..cubicTo(w * .46, y + 4, w * .475, h * .62, w * .52, h * .36)
      ..cubicTo(w * .56, h * .14, w * .68, h * .10, w + 4, h * .06)
      ..lineTo(w + 4, h + 4)
      ..close();
  }

  /// Where the front of the bus comes to rest.
  double get _busStop => frame.aside
      ? frame.size.width * .33
      : frame.size.width / 2 + 58 * frame.near;

  void _slopes(Canvas c) {
    final w = frame.size.width, sky = hour.sky, near = hour.near;
    final foot = frame.foot, k = frame.near, u = frame.unit;
    final deep = (frame.crest - foot) / 96;
    c
      ..drawRect(
        Rect.fromLTRB(0, foot - 34 * u, w, frame.size.height),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, foot - 34 * u),
            Offset(0, foot + 6 * u),
            [sky.bottom.withValues(alpha: 0), sky.bottom],
          ),
      )
      ..drawPath(
        _land(const [40, 14, 10, 34, 58, 30, 22]),
        Paint()..color = mixed(sky.back, sky.bottom, .42),
      );
    if (frame.hasRoad) {
      final far = PaperTrees();
      for (final (x, depth, high, seed) in const [
        (.74, 50.0, 30.0, 7),
        (.83, 45.0, 38.0, 23),
        (.93, 41.0, 32.0, 11),
      ]) {
        far.pine(w * x, foot + depth * deep, high * k, seed);
      }
      far
        ..shrubs(
          Rect.fromLTRB(w * .69, foot + 44 * deep, w * .8, foot + 60 * deep),
          9,
          size: 3.4 * k,
        )
        ..shrubs(
          Rect.fromLTRB(w * .8, foot + 38 * deep, w + 6, foot + 60 * deep),
          19,
          size: 3.4 * k,
        )
        ..paint(c, near, far: .34);
    }
    c.drawPath(
      _land(const [92, 92, 86, 68, 50, 38, 40]),
      Paint()..color = mixed(near.on(const Color(0xFF6F9079)), sky.bottom, .34),
    );
    if (!frame.hasRoad) return;

    final trees = PaperTrees()
      ..pine(w * .075, frame.road(w * .075) - 3, 72 * k, 31)
      ..shrubs(
        Rect.fromLTRB(-4, frame.road(0) - 14 * k, 62 * k, frame.road(0) + 4),
        9,
        size: 5 * k,
      );
    if (!frame.aside) {
      trees
        ..pine(w * .905, frame.road(w * .905) - 2, 56 * k, 4)
        ..shrubs(
          Rect.fromLTRB(
            w - 77 * k,
            frame.road(w) - 14 * k,
            w + 4,
            frame.road(w) + 4,
          ),
          12,
          size: 5 * k,
        );
    }
    trees.paint(c, near, far: .04);
    // Beside a hill, the road goes on behind it.
    c.drawPath(
      _flat(0, frame.aside ? w * .56 : w + 4)..close(),
      Paint()..color = near.shaded(const Color(0xFF6E7480), .16),
    );
  }

  void _bus(Canvas c) {
    final front = _busStop, scale = .92 * frame.near;
    final long = 100 * scale;
    final (nose, tail) = (front - long * .15, front - long * .7);
    c
      ..translate(front, frame.road(front) + 5 * _roadWide)
      ..rotate(math.atan2(frame.road(nose) - frame.road(tail), nose - tail))
      ..scale(scale)
      ..drawPicture(JammieBusArt.of(hour.near).picture);
  }
}

class _Layer extends CustomPainter {
  const _Layer(this.look, this.draw);

  final Object look;
  final void Function(Canvas) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas);

  @override
  bool shouldRepaint(_Layer old) => old.look != look;
}

/// The line of the launcher icon draws itself, and becomes the mountain.
class _RidgeDrawn extends CustomPainter {
  _RidgeDrawn(this.frame, this.ink, this.opening) : super(repaint: opening);

  final WelcomeFrame frame;
  final Color ink;
  final Animation<double> opening;

  late final ui.PathMetric _line =
      (Path()..addPolygon([
            for (final point in tracePoints(MountainTrace.contour))
              if (point * frame.zoom + Offset(frame.left, frame.foot)
                  case final at
                  when at.dx > -40 && at.dx < frame.size.width + 40)
                at,
          ], false))
          .computeMetrics()
          .first;

  @override
  void paint(Canvas canvas, Size size) {
    final t = opening.value;
    final drawn = Curves.easeInOut.transform((t / .34).clamp(0, 1));
    final gone = ((t - .36) / .28).clamp(0.0, 1.0);
    if (drawn == 0 || gone == 1) return;
    canvas.drawPath(
      _line.extractPath(0, _line.length * drawn),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = (3.4 - 2.4 * gone) * math.sqrt(frame.unit)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = ink.withValues(alpha: 1 - gone),
    );
  }

  @override
  bool shouldRepaint(_RidgeDrawn old) =>
      old.frame != frame || old.ink != ink || old.opening != opening;
}
