import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_type.dart';
import 'art_cache.dart';
import 'scene_light.dart';

/// One of UCT's blue buses for forty, from the driver's side. In South Africa
/// that is its right, so it drives to the right, and the doors are not seen.
///
/// Every measure is from a photograph of that bus, straightened. One unit is
/// ten centimetres: the front is at 0, the road at 0, up and back are negative.
class JammieBusArt implements LandscapeArt {
  JammieBusArt._(this.picture);

  /// One that is not [inService] has no lights, and nobody in it.
  static JammieBusArt of(SceneLight light, {bool inService = true}) =>
      _cache[(light, inService)];

  static final _cache = ArtCache(
    ((SceneLight, bool) key) =>
        JammieBusArt._(recordPicture(_Bus(key.$1, key.$2).paint)),
    size: 3,
  );

  static const length = 93.5;
  static const height = 33.4;

  final ui.Picture picture;

  @override
  Iterable<ui.Picture> get pictures => [picture];
}

class _Bus {
  _Bus(this.light, this.inService);

  final SceneLight light;
  final bool inService;

  /// The wheels, and the arches around them.
  static const _front = -19.0, _rear = -67.0, _tyre = 4.95, _arch = 5.75;

  /// From the roof down: the glass, the body, the line half way, the skirt.
  static const _roof = -32.8, _band = -31.3, _sill = -19.9;
  static const _line = -12.8, _skirt = -3.5;

  /// Between the windows. The last one ends at the driver's.
  static const _joints = [-76.0, -59.5, -43.0, -26.6, -12.6];

  static const _blue = Color(0xFF1597DE);

  /// How strongly the light inside shows.
  late final double _inside = inService ? light.lamps : 0;

  late final body = light.on(_blue);
  late final high = mixed(light.lit(_blue), Colors.white, .34);
  late final low = light.shaded(_blue, .24);
  late final _dark = mixed(const Color(0xFF10162A), light.sky.shade, .10);
  late final _seam = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .22
    ..color = light.shaded(const Color(0xFF0B4C78), .2);

  void paint(Canvas c) {
    _ground(c);
    _underside(c);
    final shell = _shell();
    c
      ..drawPath(shell, _fill(body))
      ..save()
      ..clipPath(shell);
    _panels(c);
    _glass(c);
    _driver(c);
    _nose(c);
    c.restore();
    _livery(c);
    _hatches(c);
    for (final x in const [_rear, _front]) {
      _archAt(c, x);
      _wheelAt(c, x);
    }
    _mirror(c);
    _edge(c);
  }

  static Paint _fill(Color color) => Paint()..color = color;

  static RRect _box(double l, double t, double r, double b, [double q = 0]) =>
      RRect.fromLTRBR(l, t, r, b, Radius.circular(q));

  static Path _shape(List<Offset> points) => Path()..addPolygon(points, true);

  void _ground(Canvas c) {
    // Darkest under the floor, and out from there to where the tyres stand.
    const night = Color(0xFF070D17);
    c.drawPath(
      Path()
        ..moveTo(-88, -4.2)
        ..quadraticBezierTo(-93, -1.2, -93.5, .1)
        ..quadraticBezierTo(-90, 1.1, -78, 1.1)
        ..lineTo(-12, 1.1)
        ..quadraticBezierTo(-1, 1.1, 1, .1)
        ..quadraticBezierTo(-1, -1.2, -6, -4.2)
        ..close(),
      _fill(night.withValues(alpha: .5)),
    );
    if (_inside == 0) return;
    // The headlights lie on the road in front of it.
    paintGlow(c, const Offset(15, .3), 20, 2.9, lampNear, .58 * _inside);
    paintGlow(c, const Offset(0, -9.4), 9, 6.4, lampNear, .5 * _inside);
  }

  /// What hangs under the floor, and the dark behind the wheels.
  void _underside(Canvas c) {
    final dark = _fill(mixed(const Color(0xFF0B121C), light.sky.shade, .08));
    c.drawRRect(_box(-60, -5, -26, -2.5, .8), dark);
    for (final x in const [_front, _rear]) {
      c.drawPath(_opening(x, _arch + .3), dark);
    }
  }

  /// A wheel arch: round above, and open to the road.
  static Path _opening(double x, double radius) => Path()
    ..moveTo(x - radius - .2, _skirt)
    ..lineTo(x - radius, -5.6)
    ..arcToPoint(Offset(x + radius, -5.6), radius: Radius.circular(radius))
    ..lineTo(x + radius + .2, _skirt)
    ..close();

  Path _shell() {
    var hull = Path()
      ..moveTo(-5, _skirt)
      ..cubicTo(-2.8, _skirt - .1, -1.6, -5.2, -1.2, -7.6)
      ..cubicTo(-.7, -10.6, -.9, -13, -1.4, -16)
      ..cubicTo(-2.3, -21.4, -3.5, -25.6, -5.1, -29.4)
      ..cubicTo(-6.2, -31.7, -8.2, _roof, -11, _roof)
      ..lineTo(-91, _roof)
      ..quadraticBezierTo(-93.1, _roof, -93.2, -30.4)
      ..lineTo(-93.5, -12)
      ..lineTo(-93.2, -5.4)
      ..quadraticBezierTo(-93, _skirt - .4, -91.4, _skirt - .4)
      ..lineTo(-76, _skirt)
      ..close();
    for (final x in const [_front, _rear]) {
      hull = Path.combine(PathOperation.difference, hull, _opening(x, _arch));
    }
    return hull;
  }

  void _panels(Canvas c) {
    c
      // The edge of the roof has the most light.
      ..drawRect(const Rect.fromLTRB(-94, _roof, 0, _band + .1), _fill(high))
      ..drawRect(
        const Rect.fromLTRB(-94, _line, 0, -9.6),
        _fill(mixed(body, high, .13)),
      )
      ..drawRect(const Rect.fromLTRB(-94, -4.6, 0, 0), _fill(low));
    // Long soft light on the paint, under the windows and on the flaps.
    final shine = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = .34
      ..color = mixed(body, high, .42);
    for (final (from, to, y) in const [
      (-92.0, -63.0, -18.9),
      (-52.0, -21.0, -18.9),
      (-90.0, -76.0, -14.2),
      (-59.0, -42.0, -9.0),
      (-38.6, -27.4, -8.6),
    ]) {
      c.drawLine(Offset(from, y), Offset(to, y), shine);
    }
    c
      ..drawLine(const Offset(-94, _line), const Offset(-11.9, _line), _seam)
      ..drawPath(
        Path()
          ..moveTo(-87.6, _line)
          ..lineTo(-87.6, _skirt)
          ..moveTo(-73.5, _line)
          ..lineTo(-73.6, _skirt)
          ..moveTo(-60.4, _line)
          ..lineTo(-60.8, _skirt)
          ..moveTo(-39.9, _line)
          ..lineTo(-40, -5.4)
          ..lineTo(-40.7, _skirt)
          ..moveTo(-25.3, _line)
          ..lineTo(-25.6, _skirt)
          ..moveTo(-11.9, _line)
          ..lineTo(-12, -5.4)
          ..lineTo(-12.7, _skirt)
          ..moveTo(-11.9, -9.9)
          ..lineTo(-7, -9.9),
        _seam,
      );
    // Air for the engine, behind the rear wheel.
    final slits = Path();
    for (final from in const [-86.6, -80.6]) {
      for (var i = 0; i < 7; i++) {
        slits.addRRect(
          _box(from + i * .74, -12, from + i * .74 + .46, -5.7, .1),
        );
      }
    }
    c.drawPath(slits, _fill(_dark));
    // The line that shines when a car comes near.
    final yellow = _fill(light.on(const Color(0xFFF0A81E)));
    for (final (from, to) in const [
      (-92.6, -73.8),
      (-60.6, -25.8),
      (-12.4, -5.3),
    ]) {
      c.drawRect(Rect.fromLTRB(from, -5.25, to, -4.6), yellow);
    }
    final orange = _fill(
      mixed(
        light.on(const Color(0xFFF59A23)),
        const Color(0xFFFFB04A),
        _inside,
      ),
    );
    for (final (x, y) in const [(-72.4, -9.7), (-50.7, -6.6), (-27.7, -6.6)]) {
      c.drawRect(
        Rect.fromCenter(center: Offset(x, y), width: 1.2, height: .5),
        orange,
      );
    }
    c.drawOval(const Rect.fromLTRB(-14.1, -10.25, -12.7, -9.55), orange);
    // What the flaps are opened by.
    final grip = _fill(_dark);
    for (final x in const [-50.2, -32.9]) {
      c
        ..drawRRect(_box(x - .7, -10.7, x + .7, -9.95, .3), grip)
        ..drawRRect(_box(x - .85, -6.3, x + .85, -5.35, .2), grip);
    }
    for (final x in const [-10.8, -5.6]) {
      c.drawRRect(_box(x - .26, -5.4, x + .26, -4.45, .2), grip);
    }
  }

  /// The black band. Behind the front wheel it sweeps down to the headlamp, so
  /// that the blue ends in a slant.
  static final _black = Path()
    ..moveTo(-92.9, _band)
    ..lineTo(-8.6, _band)
    ..quadraticBezierTo(-7.6, _band, -7.2, -32)
    ..lineTo(-6.8, -34)
    ..lineTo(1, -34)
    ..lineTo(1, -8)
    ..lineTo(-3, -8.7)
    ..lineTo(-8.6, -10.1)
    ..quadraticBezierTo(-10, -10.4, -10.8, -11.4)
    ..lineTo(-15.6, -17.8)
    ..quadraticBezierTo(-17.1, _sill, -19.4, _sill)
    ..lineTo(-92.9, _sill)
    ..quadraticBezierTo(-92.9, -26, -92.9, _band)
    ..close();

  void _glass(Canvas c) {
    c
      ..save()
      ..clipPath(_black)
      ..drawPath(_black, _fill(_dark));
    final sky = light.sky;
    final day = 1 - _inside;
    // Through the upper row one sees the sky on the other side.
    final upper = mixed(_dark, sky.mid, sky.isDark ? .22 : .34);
    final lower = mixed(_dark, sky.mid, sky.isDark ? .10 : .15);
    final panes = Path(), slides = Path(), below = Path();
    for (final (i, right) in _joints.indexed) {
      final left = i == 0 ? -92.4 : _joints[i - 1];
      final half = left + (right - left) * .47;
      slides.addRRect(_box(left + 1.2, -29.2, half, -26.1, .4));
      panes.addRRect(_box(half + .4, -29.1, right - .5, -26.4, .4));
      below.addRRect(_box(left + .6, -25.5, right - .4, -20.3, .3));
    }
    c
      ..drawPath(below, _fill(lower))
      ..drawPath(panes, _fill(upper))
      ..drawPath(slides, _fill(upper));
    if (_inside > 0) {
      // Brightest behind the driver, dimmer to the back.
      final warm = Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-12, 0),
          const Offset(-92, 0),
          [
            lampNear.withValues(alpha: _inside),
            mixed(lampNear, lampWarm, .7).withValues(alpha: .9 * _inside),
            const Color(0xFFC98A50).withValues(alpha: .74 * _inside),
          ],
          const [0, .45, 1],
        );
      c
        ..drawPath(below, warm)
        ..drawPath(panes, warm)
        ..drawPath(slides, warm);
    }
    _seats(c, below);
    if (day > 0) {
      // The sky lies in the glass, as broad slanted light.
      final shine = Path();
      for (final (x, wide) in const [
        (-88.0, 6.0),
        (-70.0, 9.0),
        (-58.4, 2.6),
        (-41.0, 8.0),
        (-21.0, 4.0),
      ]) {
        shine.addPolygon([
          Offset(x + 5, _band),
          Offset(x + 5 + wide, _band),
          Offset(x + wide, _sill),
          Offset(x, _sill),
        ], true);
      }
      c.drawPath(
        shine,
        _fill(
          mixed(
            sky.mid,
            Colors.white,
            .2,
          ).withValues(alpha: (sky.isDark ? .07 : .10) * day),
        ),
      );
    }
    // The part that slides has a rim of its own.
    c.drawPath(
      slides,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .2
        ..color = mixed(_dark, sky.light, .34 * (1 - .5 * _inside)),
    );
    final joint = Paint()
      ..strokeWidth = .24
      ..color = mixed(_dark, sky.light, .22);
    for (final x in _joints) {
      c.drawLine(Offset(x, _band), Offset(x, _sill), joint);
    }
    c.restore();
  }

  /// High backs with a pale side, and those who sit in them.
  void _seats(Canvas c, Path panes) {
    final backs = Path(), pale = Path(), people = Path();
    for (var i = 0; i < 9; i++) {
      final x = -84.2 + i * 7.4;
      backs
        ..moveTo(x - 3.4, _sill)
        ..lineTo(x - 3.7, -23.6)
        ..quadraticBezierTo(x - 3.6, -24.6, x - 2.4, -24.6)
        ..lineTo(x + 1.6, -24.6)
        ..quadraticBezierTo(x + 2.7, -24.4, x + 2.6, -23)
        ..lineTo(x + 3.9, _sill)
        ..close();
      pale
        ..moveTo(x + .1, -23.9)
        ..quadraticBezierTo(x - .5, -22.8, x, -22)
        ..quadraticBezierTo(x + .7, -21, x + 1.1, _sill);
      if (!inService || !const {1, 3, 4, 7, 8}.contains(i)) continue;
      people.addOval(Rect.fromLTWH(x + 1.4, -26.1, 2.1, 2.6));
    }
    final glass = mixed(_dark, light.sky.shade, .1);
    c
      ..save()
      ..clipPath(panes)
      ..drawPath(
        people..addPath(backs, Offset.zero),
        _fill(mixed(glass, const Color(0xFF7A4C38), .62 * _inside)),
      )
      ..drawPath(
        pale,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..color = mixed(
            mixed(_dark, const Color(0xFFB9C4DC), light.sky.isDark ? .28 : .5),
            const Color(0xFFC79A74),
            _inside,
          ),
      )
      ..restore();
  }

  /// The driver's window is lower than the others, and its pane that slides has
  /// a round corner. Around it all is black down to the headlamp.
  void _driver(Canvas c) {
    final sky = light.sky;
    final window = _shape(const [
      Offset(-11.2, -24.5),
      Offset(-5, -24.5),
      Offset(-3.6, -18.1),
      Offset(-11.2, -18.1),
    ]);
    c
      ..drawLine(
        const Offset(-12.4, _sill),
        const Offset(-12.4, -12.4),
        Paint()
          ..strokeWidth = .24
          ..color = mixed(_dark, sky.light, .16),
      )
      ..drawPath(window, _fill(mixed(_dark, sky.mid, sky.isDark ? .26 : .46)))
      ..drawPath(
        window,
        _fill(mixed(lampNear, lampWarm, .4).withValues(alpha: .8 * _inside)),
      );
    if (inService) {
      c
        ..save()
        ..clipPath(window)
        ..drawPath(
          Path()
            ..addOval(const Rect.fromLTWH(-9.7, -23, 2, 2.5))
            ..addRRect(_box(-10.9, -20.4, -7.6, -16, 1.3))
            ..addRRect(_box(-8.6, -19.7, -5.4, -19.0, .3)),
          _fill(mixed(_dark, const Color(0xFF4A2F2C), .4 * _inside)),
        )
        ..restore();
    }
    c.drawPath(
      Path()
        ..moveTo(-11.1, -18.2)
        ..lineTo(-11.1, -24.2)
        ..lineTo(-9.4, -24.2)
        ..quadraticBezierTo(-7, -23.8, -7, -20.8)
        ..lineTo(-7, -18.2)
        ..close(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .62
        ..color = _dark,
    );
  }

  /// The windscreen, the headlamp, and the blue that points into the black.
  void _nose(Canvas c) {
    final sky = light.sky;
    c
      ..drawPath(
        Path()
          ..moveTo(-5, -29.2)
          ..cubicTo(-4.2, -25, -2.9, -19, -2.5, -14.4)
          ..lineTo(1, -14.4)
          ..lineTo(1, -30)
          ..close(),
        _fill(
          mixed(
            mixed(_dark, sky.mid, sky.isDark ? .3 : .5),
            lampNear,
            .6 * _inside,
          ),
        ),
      )
      ..drawPath(
        Path()
          ..moveTo(-5.1, -29.2)
          ..cubicTo(-4.3, -25, -3, -19, -2.6, -14.4),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .32
          ..color = mixed(_dark, sky.light, .62),
      )
      ..drawPath(
        Path()
          ..moveTo(-6.2, -13.1)
          ..quadraticBezierTo(-6.2, -13.7, -5.4, -13.6)
          ..lineTo(0, -12.8)
          ..lineTo(0, -10.8)
          ..lineTo(-4.4, -11.8)
          ..quadraticBezierTo(-5.6, -12, -6.2, -13.1)
          ..close(),
        _fill(mixed(body, high, .3)),
      )
      ..drawPath(
        Path()
          ..moveTo(-2.8, -14.4)
          ..lineTo(-2.9, -8.6)
          ..quadraticBezierTo(-3.2, -5.4, -4.9, _skirt),
        _seam,
      )
      ..drawPath(
        Path()
          ..moveTo(-3.6, -9.9)
          ..quadraticBezierTo(-2.2, -10.9, 0, -10.9)
          ..lineTo(0, -7.7)
          ..quadraticBezierTo(-2.4, -8, -3.6, -9.9)
          ..close(),
        _fill(mixed(light.on(const Color(0xFFE4EBF0)), lampNear, _inside)),
      );
  }

  /// Two arrow heads that point away from the words between them.
  void _livery(Canvas c) {
    final navy = _fill(light.on(const Color(0xFF283E70)));
    final red = _fill(light.on(const Color(0xFFD0263B)));
    final white = _fill(
      mixed(light.on(const Color(0xFFF3F2FA)), lampNear, .3 * light.lamps),
    );
    final blue = _fill(light.on(const Color(0xFF3E93EE)));
    for (final (at, turned) in const [(-45.0, false), (-45.0, true)]) {
      c
        ..save()
        ..translate(at, -14.5)
        ..scale(turned ? -1 : 1, 1)
        ..drawPath(
          _shape(const [Offset(10, -4.55), Offset(17.1, 0), Offset(9.7, 4.5)]),
          navy,
        )
        ..drawPath(
          _shape(const [Offset(9, -3.65), Offset(14.8, 0), Offset(8.7, 3.6)]),
          red,
        )
        ..drawPath(
          _shape(const [
            Offset(9.3, -3.1),
            Offset(14.2, 0),
            Offset(9.05, 3.05),
          ]),
          white,
        )
        ..drawPath(
          _shape(const [
            Offset(10.55, -2.0),
            Offset(13.6, 0),
            Offset(10.4, 1.9),
          ]),
          blue,
        )
        ..restore();
    }
    final text = TextPainter(
      text: TextSpan(
        text: 'UCT Shuttle',
        style: TextStyle(
          fontFamily: RidgeType.family,
          fontSize: 3.05,
          height: 1,
          fontWeight: FontWeight.w700,
          color: white.color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final base = text.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    c
      ..save()
      ..translate(-53.1, -14.05)
      ..scale(16.2 / text.width, 1);
    text.paint(c, Offset(0, -base));
    c.restore();
    text.dispose();
  }

  void _hatches(Canvas c) {
    for (final (from, to) in const [(-32.6, -21.6), (-80.0, -70.4)]) {
      c.drawRRect(
        RRect.fromLTRBAndCorners(
          from,
          _roof - .55,
          to,
          _roof,
          topLeft: const Radius.circular(.5),
          topRight: const Radius.circular(.5),
        ),
        _fill(mixed(high, Colors.white, .3)),
      );
    }
  }

  /// Its raised edge.
  void _archAt(Canvas c, double x) {
    const r = _arch + .42;
    c.drawPath(
      Path()
        ..moveTo(x - r - .25, _skirt)
        ..lineTo(x - r, -5.6)
        ..arcToPoint(Offset(x + r, -5.6), radius: const Radius.circular(r))
        ..lineTo(x + r + .25, _skirt),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .84
        ..color = mixed(body, high, .62),
    );
  }

  /// A bright rim with a ring of holes.
  void _wheelAt(Canvas c, double x) {
    final at = Offset(x, -_tyre);
    final rubber = mixed(const Color(0xFF1D2028), light.sky.shade, .10);
    final steel = light.on(const Color(0xFFDADCDE));
    c
      ..drawCircle(at, _tyre, _fill(rubber))
      ..drawCircle(at, 4.1, _fill(mixed(rubber, Colors.black, .25)))
      ..drawCircle(at, 3.1, _fill(steel))
      ..drawCircle(at, 2.62, _fill(mixed(steel, _dark, .26)));
    final holes = Path();
    for (var i = 0; i < 7; i++) {
      final turn = i * 2 * math.pi / 7 + .2;
      holes.addOval(
        Rect.fromCircle(
          center: at + Offset(math.cos(turn), math.sin(turn)) * 1.98,
          radius: .5,
        ),
      );
    }
    c
      ..drawPath(holes, _fill(mixed(steel, _dark, .86)))
      ..drawCircle(at, 1.15, _fill(steel))
      ..drawCircle(at, .42, _fill(light.on(const Color(0xFF4C6C93))))
      // The body hangs over the top of it.
      ..save()
      ..clipRect(Rect.fromLTRB(x - 6, -_tyre * 2, x + 6, -8.4))
      ..drawCircle(at, _tyre, _fill(Colors.black.withValues(alpha: .4)))
      ..restore();
  }

  /// Blue like the body, on an arm from the roof out over the windscreen.
  void _mirror(Canvas c) {
    c
      ..drawPath(
        Path()
          ..moveTo(-8, -28.7)
          ..cubicTo(-7.4, -29.7, -5.4, -29.4, -4, -29.4)
          ..cubicTo(-1.4, -29.6, .8, -29.3, 2.2, -28.6)
          ..cubicTo(4.6, -27.4, 5.5, -25.6, 5.4, -23.4)
          ..cubicTo(5.3, -21.9, 4.6, -21.5, 3.9, -21.9)
          ..cubicTo(3.2, -23.2, 3.4, -25.2, 2.5, -26.4)
          ..cubicTo(1.6, -27.8, -.6, -28.6, -2.7, -28.5)
          ..cubicTo(-4.4, -28.2, -5.6, -27.7, -6.8, -27.8)
          ..cubicTo(-7.8, -27.9, -8.2, -28.2, -8, -28.7)
          ..close(),
        _fill(body),
      )
      // Light along the top, and the glass of the mirror.
      ..drawPath(
        Path()
          ..moveTo(-7, -29)
          ..cubicTo(-3, -29.4, .6, -29.3, 2.2, -28.3)
          ..cubicTo(4.2, -27.2, 4.9, -25.8, 5, -24),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = .42
          ..color = high,
      )
      ..drawPath(
        Path()
          ..moveTo(3.3, -25.6)
          ..lineTo(4.1, -25.7)
          ..lineTo(4.4, -22.8)
          ..lineTo(3.8, -22.4)
          ..close(),
        _fill(mixed(_dark, light.sky.light, light.sky.isDark ? .3 : .55)),
      );
  }

  /// At night the street lamps draw the front, which would be lost in the dark.
  void _edge(Canvas c) {
    if (light.lamps == 0) return;
    c.drawPath(
      Path()
        ..moveTo(-24, _roof)
        ..lineTo(-11, _roof)
        ..cubicTo(-8.2, _roof, -6.2, -31.7, -5.1, -29.4)
        ..moveTo(-3.7, -26.4)
        ..cubicTo(-2.6, -22.6, -1.7, -18.4, -1.2, -14.6)
        ..moveTo(-5, -29.5)
        ..cubicTo(-1.4, -29.7, .8, -29.4, 2.2, -28.7)
        ..cubicTo(4.7, -27.4, 5.6, -25.6, 5.5, -23.4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = .5
        ..color = mixed(
          lampNear,
          light.sky.light,
          .35,
        ).withValues(alpha: .6 * light.lamps),
    );
  }
}
