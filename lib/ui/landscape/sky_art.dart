import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'art_cache.dart';
import 'campus_sky.dart';

/// The sky behind the mountain: its gradient, the glow and the sun or moon.
class SkyArt extends LandscapeArt {
  SkyArt._(({CampusSky sky, int? moon}) key)
    : gradient = _gradient(key.sky),
      glow = _glow(key.sky),
      disc = key.moon == null
          ? _sun(key.sky)
          : _moon(key.sky, key.moon! / _moonSteps);

  static const _moonSteps = 60;
  static final _cache = ArtCache<({CampusSky sky, int? moon}), SkyArt>(
    SkyArt._,
  );

  /// [moon] is the phase to draw instead of the sun, from 0 (new) to 1.
  static SkyArt of(CampusSky sky, {double? moon}) =>
      _cache[(
        sky: sky,
        moon: moon == null ? null : (moon * _moonSteps).round() % _moonSteps,
      )];

  /// Where [gradient] reaches [CampusSky.mid] and starts to brighten.
  static const middle = .52;

  /// Fills a unit square; the painter scales it to the header.
  final ui.Picture gradient;

  /// Fills a unit circle.
  final ui.Picture glow;

  /// The sun or moon at its real size, around the origin.
  final ui.Picture disc;

  @override
  Iterable<ui.Picture> get pictures => [gradient, glow, disc];

  static const sunRadius = 13.0;
  static const _moonRadius = 11.0;

  static ui.Picture _gradient(CampusSky sky) => recordPicture(
    (c) => c.drawRect(
      const Rect.fromLTWH(0, 0, 1, 1),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, 1),
          [sky.top, sky.mid, sky.bottom],
          const [0, middle, .84],
        ),
    ),
  );

  static ui.Picture _glow(CampusSky sky) => recordPicture((c) {
    // Over a dark sky a pale glow would turn to grey, so it takes some warmth
    // from the horizon.
    final color = sky.isDark ? Color.lerp(sky.sun, sky.bottom, .55)! : sky.sun;
    final strength = sky.isDark ? .34 : .5;
    c.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          1,
          [
            for (final alpha in const [1.0, .52, .2, .05, 0.0])
              color.withValues(alpha: strength * alpha),
          ],
          const [0, .22, .5, .78, 1],
        ),
    );
  });

  static ui.Picture _sun(CampusSky sky) => recordPicture(
    (c) => c.drawCircle(Offset.zero, sunRadius, Paint()..color = sky.sun),
  );

  /// The moon as it looks from Cape Town: a waxing moon is lit on the left.
  static ui.Picture _moon(CampusSky sky, double phase) => recordPicture((c) {
    const r = _moonRadius;
    const disc = Rect.fromLTRB(-r, -r, r, r);
    c.rotate(-.35);
    // The unlit side still shows a little, in light reflected by the earth.
    c.drawCircle(
      Offset.zero,
      r,
      Paint()..color = sky.sun.withValues(alpha: sky.isDark ? .13 : 0),
    );
    final waxing = phase < .5;
    // Never thinner than a sliver, so that there is always a moon to find.
    final lit = (.5 - .5 * math.cos(phase * 2 * math.pi)).clamp(.05, 1.0);
    final bulge = r * (2 * lit - 1).abs();
    final terminator = Rect.fromLTRB(-bulge, -r, bulge, r);
    final path = Path()
      ..arcTo(disc, -math.pi / 2, waxing ? -math.pi : math.pi, true)
      ..arcTo(
        terminator,
        math.pi / 2,
        (lit > .5) == waxing ? -math.pi : math.pi,
        false,
      )
      ..close();
    c.drawPath(path, Paint()..color = sky.sun);
    // Two quiet seas keep a full moon from reading as a pale sun.
    c.clipPath(path);
    final sea = Paint()..color = sky.mid.withValues(alpha: .13);
    c.drawOval(const Rect.fromLTWH(-6.5, -6, 8, 6.5), sea);
    c.drawOval(const Rect.fromLTWH(-1, 1.5, 6, 4.5), sea);
  });
}

typedef Star = (Offset at, double radius);

/// The night sky, around the words. The Southern Cross and its Pointers really
/// do stand over the mountain, so they get their place among the other stars.
///
/// Stars keep their distance to the top right corner of the header. When that
/// changes size, it uncovers more of the same sky.
class StarField {
  StarField._(Size size, List<Rect> words) {
    final still = [<double>[], <double>[], <double>[]];
    var i = 0;
    for (final (at, radius) in _scatter) {
      if (at.dy > size.height * .62) continue;
      final place = Offset(at.dx + size.width, at.dy);
      if (words.any((rect) => rect.contains(place))) continue;
      if (i++ % 9 == 0) {
        twinkling.add((at, radius));
      } else {
        still[radius < .6 ? 0 : 1]
          ..add(at.dx)
          ..add(at.dy);
      }
    }
    _still = [for (final points in still) Float32List.fromList(points)];
  }

  /// The stars for a header of [size] around its [words]. Nearby sizes share a
  /// field, so that a resize does not sort them again on every frame.
  factory StarField.of(Size size, List<Rect> words) {
    final columns = size.width ~/ _step, rows = (size.height / 32).ceil();
    // Grown to the same coarse grid, and to the left by what the width lost.
    final around = [
      for (final rect in words)
        Rect.fromLTRB(
          (rect.left / 16).floor() * 16 - _step,
          (rect.top / 8).floor() * 8,
          (rect.right / 16).ceil() * 16,
          (rect.bottom / 8).ceil() * 8,
        ),
    ];
    final key = '$columns $rows $around';
    if (_fields.length > 6) _fields.remove(_fields.keys.first);
    return _fields[key] ??= StarField._(
      Size(columns * _step, rows * 32),
      around,
    );
  }

  static const _step = 64.0;
  static final _fields = <String, StarField>{};

  /// Offsets from the top right corner. Some wait above the top edge, for when
  /// a pull uncovers more sky.
  static final List<Star> _scatter = () {
    final random = math.Random(1912);
    return [
      for (var i = 0; i < 1500; i++)
        (
          Offset(-2200 * random.nextDouble(), 690 * random.nextDouble() - 130),
          .45 + math.pow(random.nextDouble(), 3) * .75,
        ),
    ];
  }();

  /// Around the middle of the constellation, in pixels on a phone.
  static const List<Star> _cross = [
    (Offset(-6, -30), 1.55),
    (Offset(5, 24), 1.75),
    (Offset(-17, -2), 1.6),
    (Offset(13, -9), 1.3),
    (Offset(7, 6), .8),
    (Offset(-55, 19), 1.75),
    (Offset(-38, 14), 1.6),
  ];

  /// These shimmer; everything else holds still.
  final List<Star> twinkling = [];
  late final List<Float32List> _still;

  /// Every star in a header of [size], measured from its top left corner.
  @visibleForTesting
  Iterable<Offset> places(Size size, List<Rect> words) sync* {
    for (final points in _still) {
      for (var i = 0; i < points.length; i += 2) {
        yield Offset(size.width + points[i], points[i + 1]);
      }
    }
    for (final (at, _) in twinkling) {
      yield at.translate(size.width, 0);
    }
    final scale = _crossScale(size), middle = _crossAt(size, scale, words);
    if (middle == null) return;
    for (final (at, _) in _cross) {
      yield at * scale + middle;
    }
  }

  /// The first place where the whole constellation stands clear of the words,
  /// if there is one.
  static Offset? _crossAt(Size size, double scale, List<Rect> words) {
    if (scale == 0) return null;
    for (final y in const [.38, .3, .46, .54]) {
      for (final x in const [.75, .8, .85, .89]) {
        final middle = Offset(size.width * x, size.height * y);
        final clear = _cross.every((star) {
          final at = star.$1 * scale + middle;
          return at.dx < size.width - 6 &&
              !words.any((rect) => rect.inflate(4).contains(at));
        });
        if (clear) return middle;
      }
    }
    return null;
  }

  /// A low header has no room for it above the mountain.
  static double _crossScale(Size size) =>
      math.min(size.width / 400, size.height / 320).clamp(.5, 1.25) *
      ((size.height - 145) / 35).clamp(0, 1);

  static final _paint = Paint()..strokeCap = StrokeCap.round;

  /// Draws the stars that hold still, in two batches by size, and the Cross.
  void paint(Canvas c, Size size, List<Rect> words, double opacity) {
    c
      ..save()
      ..translate(size.width, 0);
    for (var i = 0; i < 2; i++) {
      c.drawRawPoints(
        ui.PointMode.points,
        _still[i],
        _paint
          ..color = Colors.white.withValues(alpha: opacity * (.45 + .2 * i))
          ..strokeWidth = const [1.0, 1.7][i],
      );
    }
    c.restore();

    final scale = _crossScale(size), middle = _crossAt(size, scale, words);
    if (middle == null) return;
    c
      ..save()
      ..translate(middle.dx, middle.dy)
      ..scale(scale);
    _paint.color = Colors.white.withValues(alpha: opacity * .85);
    for (final (at, radius) in _cross) {
      c.drawCircle(at, radius / math.max(scale, .7), _paint);
    }
    c.restore();
  }
}
