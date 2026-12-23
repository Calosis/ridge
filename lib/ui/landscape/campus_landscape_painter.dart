import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/campus/campus_weather.dart';
import 'art_cache.dart';
import 'campus_sky.dart';
import 'celestial.dart';
import 'landscape_clock.dart';
import 'landscape_look.dart';
import 'landscape_view.dart';
import 'mountain_art.dart';
import 'mountain_trace.dart';
import 'sky_art.dart';
import 'weather_art.dart';

/// Where the panorama falls in a header of a given size.
///
/// The mountain always keeps its proportions. A phone sees the mountain from
/// edge to edge. As a header gets wider than it is high, the view moves in and
/// makes room for the flats, the far mountains and the sea on either side.
@immutable
class LandscapeFrame {
  const LandscapeFrame._({
    required this.scale,
    required this.left,
    required this.horizon,
    required this.shore,
    required this.spread,
  });

  factory LandscapeFrame(Size size, double height, LandscapeView view) {
    final width = size.width;
    final wide = view.wide;
    final spread = spreadOf(Size(width, height));
    final near =
        math.min(width / 400, (height * .27 + 16.5) / _summit) * view.zoom;
    // A very low header keeps a little more of its height for the words.
    final room =
        (wide.reach * height - ((150 - height) * .2).clamp(0, 6)) / _summit;
    final far = math.min(width / 620 * wide.zoom, room / (1 - wide.sink));
    double mix(double a, double b) => a + (b - a) * spread;

    final scale = mix(near, far);
    final sink = mix(view.sink, math.max(0, 1 - room / far));
    final shore = size.height - (height * .15).clamp(24.0, 50.0);
    return LandscapeFrame._(
      scale: scale,
      left:
          mix(view.anchor, wide.anchor) * width -
          mix(view.center, wide.center) * MountainTrace.width * scale,
      horizon: shore + _summit * scale * sink,
      shore: shore,
      spread: spread,
    );
  }

  /// How far a header has gone from a phone's (0) to a wide one's (1).
  static double spreadOf(Size size) {
    double ramp(double x, double from, double to) {
      final t = ((x - from) / (to - from)).clamp(0.0, 1.0);
      return t * t * (3 - 2 * t);
    }

    // A phone in split screen has a header as low as a phone on its side. That
    // goes by height alone, so that nothing jumps while the width changes.
    final aspect = size.width / math.max(size.height, 1);
    return math.max(
      ramp(size.width, 440, 640) * ramp(aspect, 1.5, 2.4),
      1 - ramp(size.height, 168, 172),
    );
  }

  /// The height of the table in panorama units.
  static const _summit = 85.0;

  /// Logical pixels per panorama unit.
  final double scale;

  /// Where the panorama's left end and its sea level are in the picture.
  final double left;
  final double horizon;

  /// Where the horizon would be if the view did not sink it.
  final double shore;

  final double spread;

  /// The top of the table.
  double get summit => horizon - _summit * scale;

  void apply(Canvas canvas, {double dy = 0}) => canvas
    ..translate(left, horizon + dy)
    ..scale(scale);

  /// The mountains across the flats stand on the horizon however close the
  /// view is, and lower than they really are, to leave the title clear. They
  /// slide in from the left as the header widens.
  void applyFar(Canvas canvas, {double dy = 0}) => canvas
    ..translate(left + (190 - 260 * (1 - spread)) * scale, shore + dy)
    ..scale(scale * .78)
    ..translate(-190, 0);
}

/// A change of view on its way: which part of the panorama each layer sees.
@immutable
class LandscapePan {
  const LandscapePan(this.from, this.to, this.progress);
  const LandscapePan.still(LandscapeView view) : this(view, view, 1);

  final LandscapeView from;
  final LandscapeView to;
  final double progress;

  /// Near layers set off first and all of them arrive together, which gives
  /// the turn some depth.
  LandscapeView at(double lag) {
    if (progress >= 1 || from == to) return to;
    final t = ((progress - lag * .35) / (1 - lag * .35)).clamp(0.0, 1.0);
    return LandscapeView.lerp(from, to, Curves.easeOutCubic.transform(t));
  }

  @override
  bool operator ==(Object other) =>
      other is LandscapePan &&
      other.from == from &&
      other.to == to &&
      other.progress == progress;

  @override
  int get hashCode => Object.hash(from, to, progress);
}

/// What all layers of one header share. Only the numbers change on scroll.
@immutable
class LandscapeScene {
  const LandscapeScene({
    required this.look,
    required this.date,
    required this.height,
    required this.pan,
    this.parallax = 0,
    this.pull = 0,
    this.words = const [],
  });

  final LandscapeLook look;
  final DateTime date;

  /// The header's own height, without the sky revealed by an overscroll.
  final double height;
  final LandscapePan pan;
  final double parallax;
  final double pull;

  /// The text and buttons in front of the sky.
  final List<Rect> words;

  /// The [words], or the usual place of a greeting if nobody said.
  List<Rect> wordsIn(Size size) => words.isNotEmpty
      ? words
      : [
          Rect.fromLTRB(
            0,
            24,
            size.width * (size.width < 600 ? .62 : .5),
            size.height * .6,
          ),
        ];

  CampusWeatherKind? get weather => look.weather;
  double get cover => weather?.cloudCover ?? 0;

  LandscapeFrame frame(Size size, [double lag = 0]) =>
      LandscapeFrame(size, height, pan.at(lag));

  @override
  bool operator ==(Object other) =>
      other is LandscapeScene &&
      other.look == look &&
      other.date == date &&
      other.height == height &&
      other.pan == pan &&
      other.parallax == parallax &&
      other.pull == pull &&
      listEquals(other.words, words);

  @override
  int get hashCode =>
      Object.hash(look, date, height, pan, parallax, pull, words.length);
}

abstract class _ScenePainter extends CustomPainter {
  const _ScenePainter(this.scene, {super.repaint});

  final LandscapeScene scene;

  @override
  bool shouldRepaint(covariant _ScenePainter old) => old.scene != scene;
}

/// Everything but the dunes. Header heights are rarely whole pixels, and
/// whatever reached the last one would shine through under the dunes as a line.
Rect _aboveEdge(Size size) =>
    Rect.fromLTRB(0, 0, size.width, math.max(0, size.height - 4));

/// The sky, the still stars and the sun or moon.
class SkyPainter extends _ScenePainter {
  const SkyPainter(super.scene);

  /// The greeting owns the left of the sky. So the sun comes up in the saddle
  /// beside Devil's Peak, passes behind the table, climbs on the right, and
  /// goes down past Lion's Head. x is a fraction of the width; y is 0 at the
  /// summit and 1 at the highest point.
  static final _tall = CatmullRomSpline(const [
    Offset(.16, -1),
    Offset(.235, -.42),
    Offset(.63, -.32),
    Offset(.75, .55),
    Offset(.81, 1),
    Offset(.86, .85),
    Offset(.90, .4),
    Offset(.93, -.25),
    Offset(.945, -1),
  ]);

  /// Under a page title there is only room between the title and the actions.
  static final _short = CatmullRomSpline(const [
    Offset(.54, -1),
    Offset(.55, -.6),
    Offset(.57, .1),
    Offset(.60, .75),
    Offset(.64, 1),
    Offset(.71, .85),
    Offset(.80, .4),
    Offset(.89, -.3),
    Offset(.93, -1),
  ]);

  /// In a wide header it rises behind Devil's Peak, stands over the table, and
  /// sinks towards the saddle before Lion's Head. That keeps it between the
  /// title and the buttons.
  static final _broad = CatmullRomSpline(const [
    Offset(.50, -1),
    Offset(.53, -.5),
    Offset(.558, .4),
    Offset(.585, .9),
    Offset(.615, 1),
    Offset(.65, .75),
    Offset(.70, .05),
    Offset(.78, -.3),
    Offset(.90, -.6),
    Offset(.93, -1),
  ]);

  /// Whether the sun is up, and how far through its day or night the sun or
  /// moon has come.
  (bool, double) get _moment {
    final solar = capeTownSun(scene.date);
    final hour = scene.date.hour + scene.date.minute / 60;
    final length = solar.set - solar.rise;
    return hour >= solar.rise && hour <= solar.set
        ? (true, (hour - solar.rise) / length)
        : (false, ((hour - solar.set + 24) % 24) / (24 - length));
  }

  /// The middle of the sun or moon.
  Offset place(Size size) {
    final time = _moment.$2.clamp(0.0, 1.0);
    final frame = scene.frame(size, .4);
    final height = scene.height;
    final a = _tall.transform(time);
    final b = _short.transform(time);
    final tall = Offset(
      a.dx,
      frame.summit - a.dy * (a.dy > 0 ? (height - 178) * .5 : 64 * frame.scale),
    );
    final short = Offset(
      b.dx,
      size.height - height * (.40 + (b.dy > 0 ? .20 : .42) * b.dy),
    );
    var at = Offset.lerp(short, tall, ((height - 210) / 50).clamp(0, 1))!;
    if (frame.spread > 0) {
      final c = _broad.transform(time);
      // On Today the greeting runs along the top, so the sun stays lower.
      final low = ((height - 185) / 50).clamp(0.0, 1.0);
      final top = size.height - height * (.80 - .17 * low);
      final wide = Offset(
        c.dx,
        frame.summit +
            (c.dy > 0 ? c.dy * (top - frame.summit) : -c.dy * 64 * frame.scale),
      );
      at = Offset.lerp(at, wide, frame.spread)!;
    }
    at = _clearOfWords(Offset(size.width * at.dx, at.dy), size);
    return Offset(at.dx, at.dy + scene.parallax * .5 - scene.pull * .55);
  }

  /// Stretches the sky a little where that keeps the last line of text above
  /// the bright horizon.
  double _calm(Size size) {
    if (scene.words.isEmpty) return 1;
    final last = scene.words.map((rect) => rect.bottom).reduce(math.max);
    return (last / (scene.height * SkyArt.middle)).clamp(1, 1.24);
  }

  /// Lowers the sun to just under any words it would stand behind, where the
  /// mountain usually covers part of it.
  Offset _clearOfWords(Offset at, Size size) {
    const gap = SkyArt.sunRadius + 2;
    final lift = size.height - scene.height;
    var y = at.dy;
    for (final rect in scene.words) {
      final top = rect.top + lift - gap, under = rect.bottom + lift + gap;
      if (y <= top || y >= under) continue;
      final beside = math.max(rect.left - at.dx, at.dx - rect.right);
      y = ui.lerpDouble(under, y, ((beside - gap) / 28).clamp(0, 1))!;
    }
    return Offset(at.dx, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final look = scene.look;
    final sky = look.sky;
    final (day, t) = _moment;
    final art = SkyArt.of(sky, moon: day ? null : moonPhase(scene.date));

    canvas.clipRect(_aboveEdge(size));
    canvas
      ..save()
      ..scale(size.width, size.height * _calm(size))
      ..drawPicture(art.gradient)
      ..restore();

    if (sky.stars > .1) {
      canvas
        ..save()
        ..translate(0, size.height - scene.height);
      final header = Size(size.width, scene.height);
      final words = scene.wordsIn(header);
      StarField.of(header, words).paint(canvas, header, words, sky.stars);
      canvas.restore();
    }

    final visible = switch (scene.weather) {
      null || CampusWeatherKind.clear => 1.0,
      CampusWeatherKind.partlyCloudy => 1.0,
      CampusWeatherKind.fog => .4,
      _ => 0.0,
    };
    if (visible == 0) return;

    final center = place(size);
    // A low sun spreads its warmth along the horizon.
    final low = math.pow((2 * t - 1).abs(), 1.5) as double;
    final reach = scene.height * (day ? .26 + .3 * low : .2);
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..save()
      ..scale(reach * (1 + low * .35), reach)
      ..drawPicture(art.glow)
      ..restore();
    if (visible == 1) canvas.drawPicture(art.disc);
    canvas.restore();
  }
}

/// The five massifs, the city lights, and the dunes that end the picture.
class MountainPainter extends _ScenePainter {
  const MountainPainter(super.scene);

  static final _dunes = ArtCache<(CampusSky, Color), _DuneArt>(_DuneArt.new);

  @override
  void paint(Canvas canvas, Size size) {
    final art = MountainArt.of(scene.look);
    canvas
      ..save()
      ..clipRect(_aboveEdge(size));
    for (final massif in Massif.values) {
      final frame = scene.frame(size, massif.lag);
      final dy = scene.parallax * massif.drift;
      canvas.save();
      if (massif != Massif.boland) {
        frame.apply(canvas, dy: dy);
      } else if (frame.spread > 0) {
        frame.applyFar(canvas, dy: dy);
      } else {
        canvas.restore();
        continue;
      }
      canvas
        ..drawPicture(art.massifs[massif.index])
        ..restore();
    }
    final frame = scene.frame(size);
    if (art.city case final city?) {
      canvas.save();
      frame.apply(canvas);
      canvas
        ..drawPicture(city)
        ..restore();
    }

    canvas
      ..restore()
      ..clipRect(Offset.zero & size);

    // The near dunes end the picture in the page's own colour, so the change
    // from sky to page is an edge in the landscape at any hour.
    final top = frame.shore - (size.height - frame.shore) * .25;
    canvas
      ..save()
      ..translate(0, top)
      ..scale(_duneWidth(size.width), size.height - top)
      ..drawPicture(_dunes[(scene.look.sky, scene.look.canvas)].picture)
      ..restore();
  }
}

/// A wide header shows more dunes rather than wider ones.
double _duneWidth(double width) =>
    width <= 440 ? width : 440 + (width - 440) * .22;

class _DuneArt extends LandscapeArt {
  _DuneArt((CampusSky, Color) look)
    : picture = recordPicture((c) {
        final (sky, canvas) = look;
        c.drawRect(
          const Rect.fromLTWH(0, 0, 5, .9),
          Paint()
            ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, .34), [
              sky.bottom.withValues(alpha: 0),
              sky.bottom,
            ]),
        );
        final dune = Color.lerp(sky.ridge, sky.bottom, .3)!;
        c.drawPath(
          _far,
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(0, .2),
              const Offset(0, .8),
              [dune, Color.lerp(dune, sky.bottom, .55)!],
            ),
        );
        c.drawPath(_near, Paint()..color = canvas);
      });

  // The two cross, so they read as ground and not as a pair of waves.
  // Only the near one, in the colour of the page, reaches the edge.
  static final _far = Path()
    ..moveTo(0, .34)
    ..cubicTo(.1, .24, .17, .22, .27, .3)
    ..cubicTo(.4, .4, .5, .56, .66, .66)
    ..cubicTo(.76, .6, .86, .44, 1, .36)
    ..cubicTo(1.12, .29, 1.24, .27, 1.38, .36)
    ..cubicTo(1.54, .47, 1.66, .6, 1.84, .58)
    ..cubicTo(2.04, .55, 2.14, .27, 2.4, .25)
    ..cubicTo(2.7, .23, 2.84, .56, 3.1, .56)
    ..cubicTo(3.4, .56, 3.6, .3, 3.9, .3)
    ..cubicTo(4.3, .3, 4.6, .5, 5, .5)
    ..lineTo(5, .9)
    ..lineTo(0, .9)
    ..close();
  static final _near = Path()
    ..moveTo(0, .74)
    ..cubicTo(.12, .76, .26, .74, .4, .62)
    ..cubicTo(.52, .52, .62, .46, .73, .52)
    ..cubicTo(.84, .58, .92, .68, 1, .7)
    ..cubicTo(1.16, .75, 1.3, .74, 1.46, .64)
    ..cubicTo(1.62, .54, 1.74, .47, 1.9, .5)
    ..cubicTo(2.12, .54, 2.2, .72, 2.44, .72)
    ..cubicTo(2.7, .72, 2.86, .5, 3.1, .5)
    ..cubicTo(3.4, .5, 3.5, .72, 3.8, .72)
    ..cubicTo(4.2, .72, 4.5, .55, 5, .55)
    ..lineTo(5, 1.02)
    ..lineTo(0, 1.02)
    ..close();

  final ui.Picture picture;

  @override
  Iterable<ui.Picture> get pictures => [picture];
}

/// Clouds behind the mountain, the stars that twinkle, and distant lightning.
class CloudPainter extends _ScenePainter {
  CloudPainter(super.scene, {this.clock}) : super(repaint: clock);

  /// Null holds everything still.
  final LandscapeClock? clock;

  static final _star = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final time = clock?.seconds ?? 0;
    canvas.clipRect(Offset.zero & size);
    final header = Size(size.width, scene.height);
    final lift = size.height - scene.height;
    final stars = scene.look.sky.stars;
    if (stars > .1) {
      final field = StarField.of(header, scene.wordsIn(header));
      for (final (i, (at, r)) in field.twinkling.indexed) {
        final shimmer = .62 + .38 * math.sin(time * (.5 + i % 5 * .11) + i * 2);
        canvas.drawCircle(
          Offset(size.width + at.dx, at.dy + lift),
          r,
          _star..color = Colors.white.withValues(alpha: stars * shimmer),
        );
      }
    }
    if (scene.cover == 0) return;

    final art = WeatherArt.of(scene.look);
    final scale = (size.width / 400).clamp(.8, 1.4) * scene.height / 320;
    final spread = LandscapeFrame.spreadOf(header);
    for (final (i, cloud) in WeatherArt.plan(scene.weather).indexed) {
      // Clouds wander to and fro rather than across: a bright one behind the
      // greeting would make it hard to read.
      final drift = 30 * math.sin(time * .022 * cloud.speed);
      if (cloud.wide && spread == 0) continue;
      canvas
        ..save()
        ..translate(
          cloud.x * size.width + drift,
          cloud.y * scene.height + lift + scene.parallax * .3,
        )
        ..scale(cloud.size * scale.clamp(.62, 1.5) * (cloud.wide ? spread : 1))
        ..drawPicture(art.clouds[i])
        ..restore();
    }
    if (scene.weather == CampusWeatherKind.thunderstorm) {
      canvas.translate(0, lift);
      Lightning.paint(canvas, header, clock?.seconds);
    }
  }
}

/// What passes in front of the mountain: the tablecloth, rain and snow, and
/// now and then a cable car.
class ForegroundPainter extends _ScenePainter {
  ForegroundPainter(super.scene, {this.clock}) : super(repaint: clock);

  final LandscapeClock? clock;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final time = clock?.seconds ?? 0;
    if (scene.cover > 0) _tablecloth(canvas, size, time);
    if (scene.cover < .5) _cableCar(canvas, size, time);
    if (Precipitation.falls(scene.weather)) {
      final lift = size.height - scene.height;
      canvas
        ..translate(0, lift)
        // It lands behind the dunes.
        ..clipRect(
          Rect.fromLTRB(0, -lift, size.width, scene.frame(size).shore - lift),
        );
      Precipitation.of(
        Size(size.width, scene.height),
        scene.weather!,
      ).paint(canvas, Size(size.width, scene.height), scene.look, time);
    }
  }

  /// The south-easter pushes cloud over the plateau. It pours down the cliffs
  /// and dissolves, so each fold keeps reaching down and drawing back.
  void _tablecloth(Canvas canvas, Size size, double time) {
    final art = WeatherArt.of(scene.look);
    final frame = scene.frame(size, Massif.table.lag);
    // In a close view the dunes stand halfway up the cliffs.
    final ground = (frame.shore - frame.horizon) / frame.scale - 5;
    canvas.save();
    frame.apply(canvas, dy: scene.parallax * Massif.table.drift);
    for (final fold in WeatherArt.spills) {
      final breath = math.sin(time * .13 + fold.phase);
      final length = math.min(
        fold.length * (1 + .24 * breath),
        ground - fold.y,
      );
      if (length < 4) continue;
      canvas
        ..save()
        ..translate(fold.x + breath * 1.8, fold.y)
        ..scale(fold.width, length)
        ..drawPicture(art.folds[fold.shape])
        ..restore();
    }
    canvas
      ..translate(1.8 * math.sin(time * .07), 0)
      ..drawPicture(art.cap)
      ..restore();
    if (art.fog case final fog?) {
      // Banks have no shape to keep, so they may stretch over the width.
      final high = (scene.height / 300).clamp(.55, 1.2);
      canvas
        ..save()
        ..translate(size.width * .5, frame.shore)
        ..scale(math.max(high, size.width / 1250), high)
        ..translate(8 * math.sin(time * .05) - 195, 0)
        ..drawPicture(fog)
        ..restore();
    }
  }

  static final _cabin = Paint();
  static final _cable = Paint()..strokeWidth = .3;
  static const _ride = 36.0;
  static const _wait = 90.0;

  /// A cabin goes up every couple of minutes. It is there to be noticed once.
  void _cableCar(Canvas canvas, Size size, double time) {
    if (clock == null) return;
    final t = (time % (_ride + _wait) - 10) / _ride;
    if (t <= 0 || t >= 1) return;
    final [x0, y0, x1, y1] = MountainTrace.cableway;
    final eased = Curves.easeInOutSine.transform(t);
    final shown = math.min(1.0, math.min(t, 1 - t) * 10);
    final look = scene.look;
    final color = Color.lerp(
      Color.lerp(look.sky.light, Colors.white, .5),
      const Color(0xFFFFE2B0),
      look.light.city,
    )!;
    canvas.save();
    scene
        .frame(size, Massif.table.lag)
        .apply(canvas, dy: scene.parallax * Massif.table.drift);
    canvas
      ..drawLine(
        Offset(x0, -y0),
        Offset(x1, -y1),
        _cable..color = color.withValues(alpha: .3 * shown),
      )
      ..translate(ui.lerpDouble(x0, x1, eased)!, -ui.lerpDouble(y0, y1, eased)!)
      ..drawRRect(_car, _cabin..color = color.withValues(alpha: shown))
      ..restore();
  }

  static final _car = RRect.fromLTRBR(
    -1.3,
    0,
    1.3,
    2,
    const Radius.circular(.7),
  );
}
