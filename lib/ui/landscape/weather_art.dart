import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../data/campus/campus_weather.dart';
import 'art_cache.dart';
import 'landscape_look.dart';
import 'mountain_art.dart';
import 'mountain_trace.dart';

/// One cloud: its place as fractions of the header, its size in pixels per
/// unit, and the seed of its shape. The [wide] ones fill out a wide header.
typedef Cloud = ({
  double x,
  double y,
  double size,
  double stretch,
  int seed,
  double speed,
  double strength,
  bool wide,
});

/// Soft round tufts of one colour, from which every cloud here is built. One
/// shader serves all of them, so nothing needs a blur.
class _Tufts {
  _Tufts(this.canvas, Color color)
    : _paint = Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          1,
          [
            for (final alpha in const [1.0, .94, .66, .26, .06, 0.0])
              color.withValues(alpha: alpha),
          ],
          const [0, .34, .58, .78, .91, 1],
        );

  final Canvas canvas;
  final Paint _paint;

  void add(double x, double y, double rx, double ry, double strength) {
    canvas
      ..save()
      ..translate(x, y)
      ..scale(rx, ry)
      ..drawCircle(
        Offset.zero,
        1,
        _paint..color = Colors.black.withValues(alpha: strength),
      )
      ..restore();
  }
}

/// Clouds in the sky and the cloth on the table, painted for one look.
class WeatherArt extends LandscapeArt {
  WeatherArt._(LandscapeLook look)
    : clouds = [for (final cloud in plan(look.weather)) _cloud(cloud, look)],
      cap = _cap(look),
      folds = [for (var i = 0; i < 3; i++) _fold(i, look)],
      fog = look.weather == CampusWeatherKind.fog ? _fog(look) : null;

  static final _cache = ArtCache<LandscapeLook, WeatherArt>(WeatherArt._);

  static WeatherArt of(LandscapeLook look) => _cache[look];

  /// One picture for each cloud of [plan], about 100 wide, sitting on y = 0.
  final List<ui.Picture> clouds;

  /// The cloud that lies along the top of the table, in panorama units.
  final ui.Picture cap;

  /// Folds of the cloth, one unit wide and long, hanging from the origin. The
  /// painter stretches them to the [spills].
  final List<ui.Picture> folds;

  /// Low banks across the city, in panorama units.
  final ui.Picture? fog;

  @override
  Iterable<ui.Picture> get pictures => [...clouds, cap, ...folds, ?fog];

  /// The clouds for the weather. Those behind the greeting stay very faint.
  static List<Cloud> plan(CampusWeatherKind? weather) => switch (weather) {
    null || CampusWeatherKind.clear => const [],
    CampusWeatherKind.partlyCloudy => _fair,
    CampusWeatherKind.fog => _thin,
    _ => _full,
  };

  static const List<Cloud> _fair = [
    (
      x: 0.83,
      y: 0.3,
      size: 1.25,
      stretch: 1.2,
      seed: 4,
      speed: 1.0,
      strength: 0.9,
      wide: false,
    ),
    (
      x: 1.12,
      y: 0.45,
      size: 0.9,
      stretch: 1.3,
      seed: 7,
      speed: 0.8,
      strength: 0.8,
      wide: false,
    ),
    (
      x: 0.66,
      y: 0.5,
      size: 0.5,
      stretch: 1.7,
      seed: 9,
      speed: 0.6,
      strength: 0.6,
      wide: false,
    ),
    (
      x: 0.06,
      y: 0.66,
      size: 0.7,
      stretch: 2.2,
      seed: 5,
      speed: 0.5,
      strength: 0.7,
      wide: true,
    ),
    (
      x: 0.27,
      y: 0.72,
      size: 0.45,
      stretch: 2.4,
      seed: 3,
      speed: 0.7,
      strength: 0.5,
      wide: true,
    ),
    (
      x: 0.96,
      y: 0.62,
      size: 0.6,
      stretch: 1.9,
      seed: 2,
      speed: 0.6,
      strength: 0.7,
      wide: true,
    ),
    (
      x: 0.52,
      y: 0.16,
      size: 0.8,
      stretch: 2.0,
      seed: 8,
      speed: 0.9,
      strength: 0.35,
      wide: true,
    ),
  ];
  static const List<Cloud> _thin = [
    (
      x: 0.82,
      y: 0.26,
      size: 1.6,
      stretch: 2.0,
      seed: 9,
      speed: 0.6,
      strength: 0.4,
      wide: false,
    ),
    (
      x: 0.5,
      y: 0.47,
      size: 1.1,
      stretch: 2.6,
      seed: 4,
      speed: 0.5,
      strength: 0.3,
      wide: false,
    ),
    (
      x: 0.1,
      y: 0.6,
      size: 1.2,
      stretch: 2.6,
      seed: 5,
      speed: 0.5,
      strength: 0.3,
      wide: true,
    ),
    (
      x: 0.96,
      y: 0.52,
      size: 1.2,
      stretch: 2.4,
      seed: 2,
      speed: 0.4,
      strength: 0.35,
      wide: true,
    ),
  ];
  static const List<Cloud> _full = [
    (
      x: 0.22,
      y: 0.06,
      size: 2.6,
      stretch: 1.9,
      seed: 7,
      speed: 0.4,
      strength: 0.5,
      wide: false,
    ),
    (
      x: 0.82,
      y: 0.13,
      size: 2.5,
      stretch: 1.6,
      seed: 4,
      speed: 0.5,
      strength: 0.7,
      wide: false,
    ),
    (
      x: 0.98,
      y: 0.3,
      size: 1.7,
      stretch: 1.5,
      seed: 2,
      speed: 0.8,
      strength: 0.8,
      wide: false,
    ),
    (
      x: 0.66,
      y: 0.34,
      size: 1.3,
      stretch: 1.9,
      seed: 9,
      speed: 0.7,
      strength: 0.5,
      wide: false,
    ),
    (
      x: 0.82,
      y: 0.47,
      size: 1.0,
      stretch: 1.9,
      seed: 5,
      speed: 1.1,
      strength: 0.7,
      wide: false,
    ),
    (
      x: 0.34,
      y: 0.52,
      size: 0.9,
      stretch: 2.4,
      seed: 3,
      speed: 0.6,
      strength: 0.3,
      wide: false,
    ),
    (
      x: 0.52,
      y: 0.1,
      size: 2.4,
      stretch: 2.2,
      seed: 8,
      speed: 0.4,
      strength: 0.5,
      wide: true,
    ),
    (
      x: 0.02,
      y: 0.14,
      size: 2.0,
      stretch: 1.8,
      seed: 6,
      speed: 0.5,
      strength: 0.45,
      wide: true,
    ),
    (
      x: 0.08,
      y: 0.62,
      size: 1.3,
      stretch: 2.4,
      seed: 9,
      speed: 0.7,
      strength: 0.55,
      wide: true,
    ),
    (
      x: 0.44,
      y: 0.66,
      size: 0.9,
      stretch: 2.2,
      seed: 7,
      speed: 0.8,
      strength: 0.4,
      wide: true,
    ),
  ];

  /// Storm clouds are dark, and the cloth under them somewhat less so.
  static Color _tint(LandscapeLook look, [double storm = .25]) =>
      look.weather == CampusWeatherKind.thunderstorm
      ? Color.lerp(look.sky.cloud, look.sky.shade, storm)!
      : look.sky.cloud;

  static ui.Picture _cloud(Cloud cloud, LandscapeLook look) => recordPicture((
    c,
  ) {
    // These may drift behind a greeting.
    final tint = look.sky.behindText(_tint(look, .55), towards: look.sky.mid);
    final random = math.Random(cloud.seed);
    c.scale(cloud.stretch, 1);
    // A shaded underside first, then the billows that catch the light.
    final under = _Tufts(c, Color.lerp(tint, look.sky.ridge, .34)!);
    final billows = _Tufts(c, tint);
    final tufts = [
      for (var i = 0; i < 11; i++)
        () {
          final x = -1 + 2 * (i + random.nextDouble() * .7) / 11;
          final swell = math.pow(1 - x * x * .94, .8) as double;
          final r = 5 + swell * (7 + random.nextDouble() * 9);
          return (x: x * 42, y: -r * .62, r: r);
        }(),
    ];
    under.add(0, 1, 52, 8, cloud.strength * .4);
    for (var i = 0; i < tufts.length; i += 2) {
      final t = tufts[i];
      under.add(t.x, t.y + 3.5, t.r * 1.7, t.r * .9, cloud.strength * .42);
    }
    for (final t in tufts) {
      billows.add(
        t.x - 1,
        t.y - 1.5,
        t.r * 1.05,
        t.r * .8,
        cloud.strength * .62,
      );
    }
  });

  static const _west = 460.0;
  static const _east = 316.0;

  /// The skyline of the table, which the cloth has to follow.
  static final _edge = tracePoints(MountainTrace.table.skyline);

  static double _top(double x) {
    for (var i = 1; i < _edge.length; i++) {
      final a = _edge[i - 1], b = _edge[i];
      if (x <= b.dx && b.dx > a.dx) {
        return ui.lerpDouble(a.dy, b.dy, (x - a.dx) / (b.dx - a.dx))!;
      }
    }
    return 0;
  }

  static ui.Picture _cap(LandscapeLook look) => recordPicture((c) {
    final tufts = _Tufts(c, _tint(look));
    final random = math.Random(5);
    final heavy = (look.weather?.cloudCover ?? 0) >= .5;
    final full = heavy ? 1.0 : .86;
    // It comes over from the south-east, so it is deepest on the left, thins
    // out towards the western edge, and slips through the saddle beside
    // Devil's Peak.
    for (final (x, y, r) in const [
      (296.0, -57.0, 7.0),
      (303.0, -63.0, 9.0),
      (309.0, -71.0, 9.0),
      (314.0, -78.0, 9.0),
    ]) {
      tufts.add(x, y, r * 1.3, r * .8, .5 * full);
    }
    for (var x = _east; x < _west; x += 5.5) {
      final along = (x - _east) / (_west - _east);
      final wave =
          .5 + .3 * math.sin(along * 13 + 1) + .2 * math.sin(along * 29);
      final depth = (1 - along * .55) * (.45 + .55 * wave);
      final top = _top(x.clamp(_east + 4, _west - 4));
      final r = 3 + depth * (heavy ? 7.5 : 5.5);
      tufts
        ..add(
          x + random.nextDouble() * 4,
          top + 1.5 - r * .42,
          r * 1.9 + 3,
          r * .95,
          .78 * full,
        )
        ..add(
          x + random.nextDouble() * 5,
          top + 3 + depth * 4,
          9 + random.nextDouble() * 5,
          4 + depth * 5,
          .5 * full,
        );
    }
  });

  /// Three tufts, each lower, wider and thinner than the one before.
  static ui.Picture _fold(int seed, LandscapeLook look) => recordPicture((c) {
    final tufts = _Tufts(c, _tint(look));
    final random = math.Random(seed + 11);
    double sway() => random.nextDouble() * .5 - .25;
    tufts
      ..add(0, .12, .75, .3, .5)
      ..add(sway(), .4, .85, .34, .42)
      ..add(sway() * 1.6, .7, .95, .32, .24)
      ..add(sway() * 2, .95, .8, .26, .12);
  });

  /// Where the cloth pours over the edge. It runs furthest down the gullies.
  static final spills = () {
    final random = math.Random(21);
    return [
      for (var x = _east + 3; x < _west - 8; x += 9)
        (
          x: x + random.nextDouble() * 5,
          y: _top(x) + 1,
          width: 8 + random.nextDouble() * 9,
          length:
              12 +
              math.pow(random.nextDouble(), 1.5) *
                  34 *
                  (1 - .45 * (x - _east) / (_west - _east)),
          phase: random.nextDouble() * 2 * math.pi,
          shape: random.nextInt(3),
        ),
    ];
  }();

  static ui.Picture _fog(LandscapeLook look) => recordPicture((c) {
    final tufts = _Tufts(c, Color.lerp(look.sky.bottom, look.sky.cloud, .55)!);
    final random = math.Random(8);
    for (var i = -20; i < 32; i++) {
      final depth = random.nextDouble();
      tufts.add(
        60 + i * 27 + random.nextDouble() * 30,
        -8 - depth * 42,
        70 + random.nextDouble() * 60,
        8 + random.nextDouble() * 9,
        .5 - depth * .22,
      );
    }
  });
}

/// Rain and snow, thinning out towards the words on the left.
///
/// The drops fall as whole sheets: a sheet is one list of points that repeats
/// every [_sheet] pixels, so a step only moves the canvas. Each step is about
/// as long as a streak, which reads as falling even at a few steps a second.
class Precipitation {
  Precipitation._(Size size, CampusWeatherKind weather)
    : _snow = weather == CampusWeatherKind.snow,
      _light = weather == CampusWeatherKind.drizzle {
    final density = switch (weather) {
      CampusWeatherKind.drizzle => 34,
      CampusWeatherKind.snow => 40,
      CampusWeatherKind.thunderstorm => 74,
      _ => 58,
    };
    final random = math.Random(63);
    final words = size.width * (size.width < 600 ? .4 : .42);
    _sheets = [
      for (final near in const [true, false])
        Float32List.fromList([
          for (var i = 0; i < density * (size.width + 120) / 400; i++)
            ..._drop(
              random.nextDouble() * (size.width + 120),
              random.nextDouble() * _sheet,
              random.nextDouble(),
              near,
              size.height * .55,
              words,
              size.width * .3,
            ),
        ]),
    ];
  }

  /// Nearby sizes share their sheets, so a resize does not redo them on every
  /// frame.
  factory Precipitation.of(Size size, CampusWeatherKind weather) {
    final columns = (size.width / 64).ceil(), rows = (size.height / 32).ceil();
    if (_recent.length > 6) _recent.clear();
    return _recent[(columns, rows, weather)] ??= Precipitation._(
      Size(columns * 64, rows * 32),
      weather,
    );
  }

  static final _recent = <(int, int, CampusWeatherKind), Precipitation>{};

  static bool falls(CampusWeatherKind? weather) => switch (weather) {
    CampusWeatherKind.drizzle ||
    CampusWeatherKind.rain ||
    CampusWeatherKind.thunderstorm ||
    CampusWeatherKind.snow => true,
    _ => false,
  };

  static const _sheet = 240.0;
  static const _slant = .3;

  final bool _snow;
  final bool _light;

  /// Near and far.
  late final List<Float32List> _sheets;
  static final _paint = Paint()..strokeCap = StrokeCap.round;

  /// A drop keeps to one slanting line, which starts at [x] on the top edge.
  /// Lines that would cross the words are left out.
  List<double> _drop(
    double x,
    double y,
    double roll,
    bool near,
    double foot,
    double words,
    double fade,
  ) {
    final lean = _snow ? 0.0 : _slant;
    final clear = (x - lean * foot - words) / fade;
    if (clear < roll) return const [];
    final at = x - lean * y;
    if (_snow) return [at, y];
    final length = (near ? 15.0 : 10.0) * (_light ? .6 : 1);
    return [at, y, at - lean * length, y + length];
  }

  void paint(Canvas c, Size size, LandscapeLook look, double time) {
    final color = _snow
        ? Colors.white
        : Color.lerp(look.sky.cloud, look.sky.bottom, .3)!;
    for (final (i, points) in _sheets.indexed) {
      final speed = _snow
          ? [13.0, 8.0][i]
          : [80.0, 55.0][i] * (_light ? .6 : 1);
      final sway = _snow ? 3 * math.sin(time * .5 + i * 2) : 0.0;
      _paint
        ..color = color.withValues(alpha: _snow ? [.9, .6][i] : [.62, .38][i])
        ..strokeWidth = _snow ? [2.6, 1.7][i] : [1.2, .9][i];
      final mode = _snow ? ui.PointMode.points : ui.PointMode.lines;
      for (
        var y = time * speed % _sheet - _sheet;
        y < size.height;
        y += _sheet
      ) {
        c
          ..save()
          ..translate(sway - (_snow ? 0 : _slant * y), y)
          ..drawRawPoints(mode, points, _paint)
          ..restore();
      }
    }
  }
}

/// Lightning far behind the mountain: now and then the clouds light up softly,
/// and every second time a bolt shows. Never two close together.
abstract final class Lightning {
  static const _every = 14.0;

  /// How bright the sky is at [time], from 0 to 1. It swells and fades over
  /// more than a second and stays dark for at least eight.
  static double glow(double time) {
    final (_, since) = _strike(time);
    if (since < 0 || since > 1.5) return 0;
    return since < .4 ? since / .4 : 1 - (since - .4) / 1.1;
  }

  /// The number of the strike, and the seconds since it began.
  static (int, double) _strike(double time) {
    final n = time ~/ _every;
    return (n, time - n * _every - 2 - (n * 37 % 11) / 11 * 4.5);
  }

  static final _bolt = Path()
    ..moveTo(4, 0)
    ..lineTo(-5, 21)
    ..lineTo(2, 19)
    ..lineTo(-7, 44);

  static final _sheet = Paint()
    ..shader = ui.Gradient.radial(
      Offset.zero,
      1,
      [
        for (final fall in const [1.0, .6, .2, 0.0])
          const Color(0xFFFFF0CE).withValues(alpha: fall),
      ],
      const [0, .35, .7, 1],
    );
  static final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  /// Without a [time] nothing flashes, and a single bolt stands in the sky.
  static void paint(Canvas c, Size size, double? time) {
    final strength = time == null ? 1.0 : glow(time);
    if (strength == 0) return;
    c
      ..save()
      ..translate(size.width * .86, size.height * .4);
    if (time != null) {
      c
        ..save()
        ..translate(0, -size.height * .1)
        ..scale(math.min(size.width * .3, size.height * .7), size.height * .42)
        ..drawCircle(
          Offset.zero,
          1,
          _sheet..color = Colors.black.withValues(alpha: .3 * strength),
        )
        ..restore();
    }
    if (time == null || _strike(time).$1.isOdd) {
      c.scale((size.height / 320).clamp(.6, 1.2));
      c.drawPath(
        _bolt,
        _line
          ..strokeWidth = 5
          ..color = const Color(0xFFFFE9BC).withValues(alpha: .16 * strength),
      );
      c.drawPath(
        _bolt,
        _line
          ..strokeWidth = 1.7
          ..color = const Color(0xFFFFF0CE).withValues(alpha: .9 * strength),
      );
    }
    c.restore();
  }
}
