import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../data/campus/campus_weather.dart';
import 'art_cache.dart';
import 'landscape_look.dart';
import 'mountain_trace.dart';

/// Reads the generator's "x,y x,y" outlines, turning y to point down.
List<Offset> tracePoints(String outline) {
  var x = 0, y = 0;
  return [
    for (final pair in outline.trim().split(' '))
      if (pair.indexOf(',') case final comma)
        Offset(
          (x += int.parse(pair.substring(0, comma))) / 10,
          -(y += int.parse(pair.substring(comma + 1))) / 10,
        ),
  ];
}

Path _shape(String outlines) {
  final path = Path()..fillType = PathFillType.evenOdd;
  if (outlines.isEmpty) return path;
  for (final outline in outlines.split(';')) {
    path.addPolygon(tracePoints(outline), true);
  }
  return path;
}

/// The massifs from back to front. [depth] is how much of the air between here
/// and there softens it, and [drift] how far it lags behind a scrolling page.
enum Massif {
  boland(MountainTrace.boland, depth: .56, drift: .17, lag: .36),
  apostles(MountainTrace.apostles, depth: .5, drift: .16, lag: .30),
  table(MountainTrace.table, depth: .14, drift: .11, lag: .18),
  devilsPeak(MountainTrace.devilsPeak, depth: .07, drift: .08, lag: .08),
  lionsHead(MountainTrace.lionsHead, depth: .06, drift: .07, lag: .06),
  signalHill(MountainTrace.signalHill, depth: 0, drift: .04, lag: 0);

  const Massif(
    this.trace, {
    required this.depth,
    required this.drift,
    required this.lag,
  });

  final MassifTrace trace;
  final double depth;
  final double drift;

  /// How late this layer follows a change of view, as a share of the move.
  final double lag;
}

/// The outlines of one massif as paths, decoded once for the whole app.
class _Outlines {
  _Outlines(MassifTrace trace)
    : skyline = _shape(trace.skyline),
      east = _shape(trace.east),
      eastSteep = _shape(trace.eastSteep),
      west = _shape(trace.west),
      westSteep = _shape(trace.westSteep),
      cliff = _shape(trace.cliff) {
    rimEast = _rim(const Offset(.8, .8));
    rimWest = _rim(const Offset(-.8, .8));
  }

  final Path skyline;
  final Path east;
  final Path eastSteep;
  final Path west;
  final Path westSteep;
  final Path cliff;

  /// Slivers along the edges that catch a low light from either side.
  late final Path rimEast;
  late final Path rimWest;

  Path _rim(Offset away) =>
      Path.combine(PathOperation.difference, skyline, skyline.shift(away));

  static final all = [for (final m in Massif.values) _Outlines(m.trace)];
}

/// The painted mountain for one [LandscapeLook], in panorama units with the
/// horizon at y = 0. Scrolling, panning and resizing only move these pictures.
class MountainArt extends LandscapeArt {
  MountainArt._(LandscapeLook look)
    : massifs = [for (final m in Massif.values) _paintMassif(m, look)],
      city = look.light.city < .02 ? null : _paintCity(look);

  final List<ui.Picture> massifs;
  final ui.Picture? city;

  static final _cache = ArtCache<LandscapeLook, MountainArt>(MountainArt._);

  static MountainArt of(LandscapeLook look) => _cache[look];

  @override
  Iterable<ui.Picture> get pictures => [...massifs, ?city];

  static const _foot = Offset.zero;

  static ui.Picture _paintMassif(Massif massif, LandscapeLook look) {
    final sky = look.sky;
    final light = look.light;
    final shapes = _Outlines.all[massif.index];
    final fog = look.weather == CampusWeatherKind.fog;
    final cover = look.weather?.cloudCover ?? 0;
    final air = math.min(1.0, massif.depth + cover * .10 + (fog ? .22 : 0));
    Color far(Color c, [double more = 0]) =>
        Color.lerp(c, sky.bottom, math.min(1, air + more))!;

    final boland = massif == Massif.boland;
    final distant = boland || massif == Massif.apostles;
    final summit = Offset(0, boland ? -52 : -87);
    final rock = far(distant ? sky.back : sky.ridge);
    final foot = far(distant ? sky.back : sky.ridge, distant ? .3 : .5);

    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.drawPath(
      shapes.skyline,
      Paint()
        ..shader = ui.Gradient.linear(
          summit,
          _foot,
          [rock, Color.lerp(rock, foot, .3)!, foot, sky.bottom],
          const [0, .5, .84, .99],
        ),
    );
    c.save();
    c.clipPath(shapes.skyline);

    // Relief fades towards the foot, where the haze over the city lies.
    void face(Path path, double tone, {double strength = 1, Color? color}) {
      final amount = (tone.abs() * strength * (1 - air * .55)).clamp(0.0, .82);
      if (amount < .015) return;
      final paint = far(color ?? (tone > 0 ? sky.light : sky.shade));
      c.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            summit,
            _foot,
            [
              paint.withValues(alpha: amount),
              paint.withValues(alpha: amount * .8),
              paint.withValues(alpha: 0),
            ],
            const [.1, .5, .92],
          ),
      );
    }

    // Bare sandstone is warmer and paler than the fynbos on the slopes below.
    face(
      shapes.cliff,
      1,
      strength: .2,
      color: Color.lerp(sky.light, sky.ridge, .3),
    );
    face(shapes.cliff, light.cliff, strength: 1.1);
    face(shapes.east, light.east, strength: 1.5);
    face(shapes.west, light.west, strength: 1.5);
    face(shapes.eastSteep, light.eastSteep - light.east, strength: 1.7);
    face(shapes.westSteep, light.westSteep - light.west, strength: 1.7);

    face(
      light.rim > 0 ? shapes.rimWest : shapes.rimEast,
      light.rim.abs(),
      strength: distant ? .3 : .72,
    );

    if (look.weather == CampusWeatherKind.snow && !distant) {
      final snow = Color.lerp(sky.cloud, Colors.white, sky.isDark ? 0 : .6)!;
      c.drawPaint(
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, -86),
            const Offset(0, -54),
            [snow.withValues(alpha: .75), snow.withValues(alpha: 0)],
          ),
      );
    }
    c.restore();
    if (boland && light.city >= .02) _paintFlats(c, light.city);
    return recorder.endRecording();
  }

  /// The lights of the Cape Flats, at the foot of the far mountains.
  static void _paintFlats(Canvas c, double on) {
    final random = math.Random(27);
    final points = <double>[
      for (var x = -520.0; x < 172; x += 2 + random.nextDouble() * 9)
        if (random.nextDouble() < on) ...[
          x,
          -1.5 - math.pow(random.nextDouble(), 2) * 5,
        ],
    ];
    c.drawRawPoints(
      ui.PointMode.points,
      Float32List.fromList(points),
      Paint()
        ..color = const Color(0xFFFFD49A).withValues(alpha: .6 * on)
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round,
    );
  }

  static final _streets = tracePoints(MountainTrace.cityLights);

  /// Street lights come on a few at a time. Three sizes read as near and far.
  static ui.Picture _paintCity(LandscapeLook look) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final on = look.light.city;
    // The glow of the city gathers in the bowl and climbs the lower slopes.
    void glow(Rect area, double alpha) {
      c
        ..save()
        ..translate(area.center.dx, area.center.dy)
        ..scale(area.width / 2, area.height / 2)
        ..drawCircle(
          Offset.zero,
          1,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset.zero,
              1,
              [
                for (final fall in const [1.0, .55, .16, 0.0])
                  const Color(0xFFFFA95C).withValues(alpha: alpha * fall * on),
              ],
              const [0, .4, .75, 1],
            ),
        )
        ..restore();
    }

    glow(const Rect.fromLTRB(120, -30, 690, 26), .16);
    glow(const Rect.fromLTRB(270, -46, 540, 34), .24);

    const sizes = [1.0, 1.35, 1.9];
    const colors = [Color(0xFFFFCB8A), Color(0xFFFFDDAB), Color(0xFFFFF0D2)];
    for (var size = 0; size < 3; size++) {
      final points = <double>[];
      for (var i = 0; i < _streets.length; i++) {
        final roll = (i * 7919 % 101) / 101;
        final kind = roll < .62 ? 0 : (roll < .9 ? 1 : 2);
        if (kind != size || (i * 4733 % 97) / 97 > on) continue;
        points
          ..add(_streets[i].dx)
          ..add(_streets[i].dy);
      }
      c.drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList(points),
        Paint()
          ..color = colors[size].withValues(alpha: [.62, .8, .95][size] * on)
          ..strokeWidth = sizes[size]
          ..strokeCap = StrokeCap.round,
      );
    }
    return recorder.endRecording();
  }
}
