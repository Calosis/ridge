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
import 'paper_trees.dart';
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
    this.trees = true,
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

  /// Whether trees stand in front. Not where a page draws land of its own.
  final bool trees;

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
      other.trees == trees &&
      listEquals(other.words, words);

  @override
  int get hashCode =>
      Object.hash(look, date, height, pan, parallax, pull, trees, words.length);
}

abstract class _ScenePainter extends CustomPainter {
  const _ScenePainter(this.scene, {super.repaint});

  final LandscapeScene scene;

  @override
  bool shouldRepaint(covariant _ScenePainter old) => old.scene != scene;
}

/// Everything but the ground. Header heights are rarely whole pixels, and
/// whatever reached the last one would shine through under it as a line.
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

/// The five massifs, the city lights, and the ground that ends the picture.
class MountainPainter extends _ScenePainter {
  const MountainPainter(super.scene);

  static final _ground = ArtCache<CampusSky, _GroundArt>(_GroundArt.new);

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

    // The slope one stands on. It ends in a straight line, like every other
    // picture in Ridge.
    final ground = _ground[scene.look.sky];
    final deep = size.height - frame.shore;
    canvas
      ..save()
      // The land across the flats ends on the shore, and nothing may show a
      // line there.
      ..translate(0, frame.shore)
      ..scale(size.width, deep)
      ..drawPicture(ground.earth)
      ..restore();
    if (!scene.trees) return;

    // Close by, so they pass quicker than the mountain when the view turns.
    final view = scene.pan.at(0);
    final middle =
        size.width / 2 - (view.center - LandscapeView.today.center) * 460;
    final scale = deep / _GroundArt.deep;
    canvas
      ..translate(middle, size.height)
      ..scale(scale);
    // A wide screen sees the end of the row, where it begins again.
    const row = _GroundArt.row;
    final last = ((size.width - middle) / scale / row + .5).floor();
    for (var i = (-middle / scale / row + .5).floor(); i <= last; i++) {
      canvas
        ..save()
        ..translate(i * row, 0)
        ..drawPicture(ground.trees)
        ..restore();
    }
  }
}

/// The ground and what grows on it, on the slope under the university.
class _GroundArt extends LandscapeArt {
  _GroundArt(CampusSky sky)
    : earth = recordPicture((c) {
        c.drawRect(
          const Rect.fromLTRB(0, -.5, 1, 1.02),
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(0, -.5),
              const Offset(0, 1),
              [
                sky.bottom.withValues(alpha: 0),
                sky.bottom,
                Color.lerp(sky.ridge, sky.bottom, .55)!,
              ],
              const [0, 1 / 3, 1],
            ),
        );
      }),
      trees = recordPicture((c) {
        final dark = Color.lerp(sky.ridge, const Color(0xFF0B1626), .34)!;
        _grove().flat(c, dark, Color.lerp(dark, sky.bottom, .22)!);
      });

  /// How deep the ground is that [trees] are drawn for.
  static const deep = 50.0;

  /// How long a row of [trees] is, with its middle at zero.
  static const row = 2000.0;

  final ui.Picture earth;

  /// From the middle of the picture, with their feet at zero.
  final ui.Picture trees;

  /// Groups of trees with room between them, where the mountain stands free.
  static PaperTrees _grove() {
    final trees = PaperTrees()
      ..shrubs(const Rect.fromLTRB(-1000, -11, 1000, 2), 3, size: 7);
    for (final (index, x) in const [
      -930.0, -770.0, -620.0, -470.0, -330.0, -150.0, //
      172.0, 330.0, 500.0, 650.0, 800.0, 950.0,
    ].indexed) {
      trees.shrubs(Rect.fromLTRB(x - 58, -17, x + 58, 2), index + 5, size: 8);
      final big = 60.0 + index * 7 % 5 * 4;
      switch (index % 3) {
        case 0:
          trees.pine(x + 12, -1, big + 6, index * 3 + 4);
        case 1:
          trees
            ..cypress(x - 52, -1, big * .62, index + 2)
            ..cypress(x - 36, -1, big * .84, index + 7)
            ..pine(x + 22, -1, big * .92, index * 3 + 1);
        case _:
          trees
            ..pine(x - 24, -1, big, index * 3 + 4)
            ..pine(x + 30, -1, big * .7, index * 5 + 9)
            ..cypress(x + 66, -1, big * .7, index + 2);
      }
    }
    return trees;
  }

  @override
  Iterable<ui.Picture> get pictures => [earth, trees];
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
        // It lands behind the ground.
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
    // In a close view the ground stands halfway up the cliffs.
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
