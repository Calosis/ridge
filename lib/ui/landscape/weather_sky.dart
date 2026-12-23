import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/campus/campus_weather.dart';
import '../../theme/ridge_theme.dart';
import 'art_cache.dart';
import 'campus_sky.dart';
import 'celestial.dart' show moonPhase;
import 'landscape_clock.dart';
import 'sky_art.dart';
import 'weather_art.dart' show Lightning;

/// What stands in the sky. Each comes from the forecast of one hour.
enum SkyClouds {
  /// The forecast does not say, so nothing does.
  unknown,
  wisps,
  few,
  some,
  mist,
  full,
}

/// How fast the clouds drift, in the steps in which a student feels it.
enum SkyWind {
  calm(1.4),
  fresh(3.2),
  strong(6.5);

  const SkyWind(this.speed);

  /// Of the nearest clouds, in pixels a second.
  final double speed;

  static SkyWind of(int? wind) => switch (wind ?? 0) {
    >= strongWind => strong,
    >= 22 => fresh,
    _ => calm,
  };
}

/// How much falls out of it.
enum SkyRain {
  none,
  little,
  steady,

  /// At least two and a half millimetres in the hour.
  heavy;

  static SkyRain of(CampusHour hour) => switch (hour.rain) {
    HourRain.dry => none,
    HourRain.little => little,
    HourRain.rain => (hour.millimetres ?? 0) >= 2.5 ? heavy : steady,
  };
}

/// The sky over the chosen campus in one hour of the forecast: its colours and
/// what is in it, and nothing the forecast does not have.
@immutable
class SkyScene {
  const SkyScene._({
    required this.time,
    required this.sky,
    required this.clouds,
    required this.wind,
    required this.rain,
    required this.storm,
    required this.snow,
    required this.decks,
    required this.zenith,
    required this.middle,
    required this.pale,
    required this.haze,
    required this.night,
  });

  factory SkyScene(CampusHour hour, DateTime time, Brightness brightness) {
    final kind = hour.kind;
    final sun = capeTownSun(time);
    final at = time.hour + time.minute / 60;
    final daylight = math.min(at - sun.rise, sun.set - at);
    final sky = _colours(kind, time, brightness, sun.set - at, daylight);
    final night = ((-.5 - daylight) / .8).clamp(0.0, 1.0);
    final deep = HSLColor.fromColor(sky.top);
    // Nothing is written on the top of the sky, so it may be deeper there than
    // the words could bear. At night it may not, or it is a hole in the page.
    final zenith = Color.lerp(
      deep
          .withLightness((deep.lightness * .84).clamp(0, 1))
          .withSaturation((deep.saturation * 1.08).clamp(0, 1))
          .toColor(),
      Color.lerp(sky.mid, sky.bottom, .06),
      night,
    )!;
    final warm = kind == null || kind.cloudCover < .5 ? .45 * (1 - night) : 0.0;
    // A sky that is too bright for its words keeps its colour as far as it can.
    Color readable(Color color) => sky.behindText(
      sky.isDark ? sky.behindText(color, towards: sky.mid) : color,
    );
    final clouds = switch (kind) {
      null => SkyClouds.unknown,
      CampusWeatherKind.clear => SkyClouds.wisps,
      CampusWeatherKind.partlyCloudy =>
        hour.mostlyClear ? SkyClouds.few : SkyClouds.some,
      CampusWeatherKind.fog => SkyClouds.mist,
      _ => SkyClouds.full,
    };
    final rain = SkyRain.of(hour);
    final storm = kind == CampusWeatherKind.thunderstorm;
    final snow = kind == CampusWeatherKind.snow;
    final decks = clouds == SkyClouds.full
        ? _decks(sky, snow ? SkyRain.none : rain, storm, night)
        : const <Color>[];
    final low = decks.isEmpty ? null : readable(decks.last);
    // Under a closed sky its lowest deck runs out in one colour: to the light
    // on the horizon by day, and to the dark at night.
    Color under(double t) => readable(
      Color.lerp(
        low,
        sky.isDark ? sky.mid : sky.bottom,
        t * (sky.isDark || rain == SkyRain.none || snow ? 1 : .6),
      )!,
    );
    return SkyScene._(
      time: time,
      sky: sky,
      clouds: clouds,
      wind: SkyWind.of(hour.wind),
      rain: rain,
      storm: storm,
      snow: snow,
      decks: [...decks.take(2), ?low],
      zenith: decks.firstOrNull ?? zenith,
      middle:
          low ??
          readable(
            Color.lerp(
              Color.lerp(sky.top, sky.mid, .62),
              Color.lerp(sky.mid, sky.bottom, .2),
              night,
            )!,
          ),
      pale: low != null
          ? under(.45)
          : readable(Color.lerp(sky.mid, sky.bottom, sky.isDark ? .3 : .5)!),
      haze: low != null
          ? under(.85)
          : readable(Color.lerp(sky.bottom, const Color(0xFFFFDFB4), warm)!),
      night: night,
    );
  }

  /// Grey when it stays dry. The more falls, the heavier and the bluer: slate,
  /// never black.
  static List<Color> _decks(
    CampusSky sky,
    SkyRain rain,
    bool storm,
    double night,
  ) {
    final slate = Color.lerp(
      Color.lerp(sky.ridge, sky.shade, sky.isDark ? .35 : .5),
      sky.bottom,
      .3 * night,
    )!;
    final weight =
        switch (rain) {
          SkyRain.none => sky.isDark ? .34 : .22,
          SkyRain.little => sky.isDark ? .56 : .46,
          SkyRain.steady => sky.isDark ? .76 : .72,
          SkyRain.heavy => sky.isDark ? .84 : .82,
        } +
        (storm ? .06 : 0);
    return [
      for (final layer in const [.1, 0.0, .07])
        Color.lerp(sky.cloud, slate, weight + layer)!,
    ];
  }

  /// Clouds hide the sunrise and the sunset. Under them the day only goes from
  /// light grey to dark grey.
  static CampusSky _colours(
    CampusWeatherKind? kind,
    DateTime time,
    Brightness brightness,
    double left,
    double daylight,
  ) {
    // The mountain turns golden long before the sun sets. Here that would say
    // that it sets then, so the afternoon stays until an hour before.
    final painted = switch (left) {
      >= 1 && < 2.7 => 2.7,
      > .35 && < 1 => .35 + (left - .35) * (2.7 - .35) / (1 - .35),
      _ => left,
    };
    return switch (kind?.cloudCover ?? 0) {
      > .5 => CampusSky.mix(
        CampusSky.at(DateTime.utc(time.year, time.month, time.day, 12, 30)),
        CampusSky.at(DateTime.utc(time.year, time.month, time.day)),
        ((.4 - daylight) / 1.4).clamp(0.0, 1.0),
      ),
      _ => CampusSky.at(
        time.subtract(Duration(minutes: ((painted - left) * 60).round())),
      ),
    }.forAppearance(brightness).forWeather(kind);
  }

  final DateTime time;
  final CampusSky sky;
  final SkyClouds clouds;
  final SkyWind wind;
  final SkyRain rain;
  final bool storm;
  final bool snow;

  /// The colours of the three decks of a closed sky, from the highest to the
  /// lowest. Empty when it is open.
  final List<Color> decks;

  /// The sky from top to bottom. Words can be read from [middle] down.
  final Color zenith;
  final Color middle;
  final Color pale;
  final Color haze;

  /// How far the night has come, from 0 to 1.
  final double night;

  Color get ink => sky.text;

  /// Whether the sun or the moon can be seen, or only its light.
  bool get isOpen => switch (clouds) {
    SkyClouds.wisps || SkyClouds.few || SkyClouds.some => true,
    _ => false,
  };

  /// Whether going from [old] to this is a change one would see at once.
  bool differsFrom(SkyScene old) =>
      clouds != old.clouds ||
      wind != old.wind ||
      rain != old.rain ||
      storm != old.storm ||
      snow != old.snow ||
      _distance(middle, old.middle) + _distance(zenith, old.zenith) > .05;

  static double _distance(Color a, Color b) =>
      (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs();

  @override
  bool operator ==(Object other) =>
      other is SkyScene &&
      other.time == time &&
      other.sky == sky &&
      other.clouds == clouds &&
      other.wind == wind &&
      other.rain == rain &&
      other.storm == storm &&
      other.snow == snow;

  @override
  int get hashCode => Object.hash(time, sky, clouds, wind, rain, storm, snow);
}

/// The painted sky behind the hours. Its upper [lane] pixels are free of words:
/// the sun, the stars and everything bright stay there.
class WeatherSky extends StatefulWidget {
  const WeatherSky({super.key, required this.scene, this.lane = 48});

  final SkyScene scene;
  final double lane;

  @override
  State<WeatherSky> createState() => WeatherSkyState();
}

class WeatherSkyState extends State<WeatherSky>
    with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(
    vsync: this,
    duration: RidgeMotion.sky,
    value: 1,
  );
  late final AppLifecycleListener _app;
  final _drift = _Drift();
  ScrollPosition? _page;
  SkyScene? _from;

  /// Whether the clouds drift at this moment.
  @visibleForTesting
  bool get drifts => _drift.runs;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _drift.awake = state == null || state == AppLifecycleState.resumed;
    _app = AppLifecycleListener(
      onShow: () => _drift.awake = true,
      onResume: () => _drift.awake = true,
      onHide: () => _drift.awake = false,
    );
    _fade.addStatusListener((status) {
      if (status.isCompleted) setState(() => _from = null);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drift.wanted =
        !context.reduceMotion && TickerMode.valuesOf(context).enabled;
    _page?.removeListener(_look);
    _page = Scrollable.maybeOf(context)?.position;
    _page?.addListener(_look);
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  void _look() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;

    final top = box.localToGlobal(Offset.zero).dy;
    _drift.seen =
        top < MediaQuery.sizeOf(context).height && top + box.size.height > 0;
  }

  @override
  void didUpdateWidget(WeatherSky oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.scene.differsFrom(oldWidget.scene)) return;
    if (context.reduceMotion) return;
    _from = oldWidget.scene;
    _fade.forward(from: 0);
  }

  @override
  void dispose() {
    _page?.removeListener(_look);
    _app.dispose();
    _fade.dispose();
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = context.reduceMotion;
    Widget painted(SkyScene scene) => Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(painter: SkyBackPainter(scene, widget.lane)),
        ),
        // On a layer of its own, so that a drifting cloud repaints nothing else.
        RepaintBoundary(
          child: CustomPaint(
            painter: SkyAirPainter(
              scene,
              widget.lane,
              clock: still ? null : LandscapeClock.instance,
              ticks: _drift,
            ),
          ),
        ),
      ],
    );
    final from = _from;
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (from != null) painted(from),
          FadeTransition(
            key: const ValueKey('sky'),
            opacity: _fade,
            child: painted(widget.scene),
          ),
        ],
      ),
    );
  }
}

/// The ticks of the slow clock, but only while somebody can see the sky. It
/// stops at once and by itself: an app that is hidden builds nothing any more.
class _Drift extends ChangeNotifier {
  bool _awake = true;
  bool _seen = true;
  bool _wanted = false;
  bool runs = false;

  set awake(bool value) => _update(() => _awake = value);
  set seen(bool value) => _update(() => _seen = value);
  set wanted(bool value) => _update(() => _wanted = value);

  void _update(VoidCallback change) {
    change();
    final run = _awake && _seen && _wanted;
    if (run == runs) return;
    runs = run;
    run
        ? LandscapeClock.instance.addListener(notifyListeners)
        : LandscapeClock.instance.removeListener(notifyListeners);
  }

  @override
  void dispose() {
    awake = false;
    super.dispose();
  }
}

/// The [ink] of a sky, which fades along when the sky does.
class SkyInk extends StatelessWidget {
  const SkyInk(this.ink, {super.key, required this.builder});

  final Color ink;
  final Widget Function(BuildContext context, Color ink) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: ColorTween(end: ink),
    duration: context.reduceMotion ? Duration.zero : RidgeMotion.sky,
    builder: (context, color, _) => builder(context, color ?? ink),
  );
}

/// What holds still: the colours, the stars, and the sun or the moon.
class SkyBackPainter extends CustomPainter {
  const SkyBackPainter(this.scene, this.lane);

  final SkyScene scene;
  final double lane;

  /// Whether it is day, and how much of the day or the night is over.
  static (bool, double) moment(DateTime time) {
    final sun = capeTownSun(time);
    final hour = time.hour + time.minute / 60;
    final length = sun.set - sun.rise;
    return hour >= sun.rise && hour <= sun.set
        ? (true, (hour - sun.rise) / length)
        : (false, ((hour - sun.set + 24) % 24) / (24 - length));
  }

  /// Like over the mountain it comes up on the left and goes down on the right.
  Offset place(Size size) {
    final (_, along) = moment(scene.time);
    final high = math.sin(math.pi * along.clamp(0, 1));
    return Offset(
      30 + (size.width - 60) * along,
      ui.lerpDouble(lane - 13, 21, math.pow(high, .7).toDouble())!,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sky = scene.sky;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, size.height),
            [scene.zenith, scene.middle, scene.pale, scene.haze],
            [0, lane / size.height, .76, 1],
          ),
      );
    if (scene.isOpen && sky.stars > .1) _stars(canvas, size, sky.stars);
    if (!scene.isOpen && scene.clouds != SkyClouds.mist) return;

    final (day, along) = moment(scene.time);
    final art = SkyArt.of(sky, moon: day ? null : moonPhase(scene.time));
    final at = place(size);
    final low = math.pow((2 * along - 1).abs(), 1.5).toDouble();
    canvas
      ..save()
      ..translate(at.dx, at.dy);
    // Far light in the air, wide and low when the sun is, and close around it
    // the light that blinds, so that the disc has no hard edge.
    final far = day ? 52 + 44 * low : 34.0;
    // Light words cannot stand in it, so over them it only runs out.
    final deep = sky.isDark ? lane - at.dy + 9 : double.infinity;
    for (final (rx, ry) in [(far * (1 + low * .6), math.min(far, deep))]) {
      canvas
        ..save()
        ..scale(rx, ry)
        ..drawPicture(art.glow)
        ..restore();
    }
    if (scene.isOpen && day) {
      // A white disc on navy is a moon.
      final warm = Color.lerp(
        sky.sun,
        const Color(0xFFFFD27A),
        sky.isDark ? .6 : .15,
      )!;
      final close = sky.isDark ? lane - at.dy + 1 : 25.0;
      _Tufts(canvas, warm)
        ..add(0, 0, 25, math.min(25, close), .34)
        ..add(0, 0, 16, math.min(16, close), .5);
      canvas.drawCircle(Offset.zero, 9.5, Paint()..color = warm);
    } else if (scene.isOpen) {
      canvas
        ..scale(.86)
        ..drawPicture(art.disc);
    }
    canvas.restore();
  }

  static final _star = Paint()..strokeCap = StrokeCap.round;
  static final _scatter = () {
    final random = math.Random(1912);
    return [
      for (var i = 0; i < 2; i++)
        Float32List.fromList([
          for (var n = 0; n < (i == 0 ? 90 : 34); n++) ...[
            random.nextDouble() * 1200,
            // Fewer towards the horizon.
            math.pow(random.nextDouble(), 1.35).toDouble(),
          ],
        ]),
    ];
  }();

  void _stars(Canvas canvas, Size size, double strength) {
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, size.width, lane - 2));
    for (final (i, points) in _scatter.indexed) {
      final placed = Float32List.fromList(points);
      for (var n = 1; n < placed.length; n += 2) {
        placed[n] = 4 + placed[n] * (lane - 8);
      }
      canvas.drawRawPoints(
        ui.PointMode.points,
        placed,
        _star
          ..strokeWidth = const [1.0, 1.7][i]
          ..color = Colors.white.withValues(
            alpha: strength * const [.5, .85][i],
          ),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SkyBackPainter old) =>
      old.scene != scene || old.lane != lane;
}

/// What moves: the clouds, the mist, the rain.
class SkyAirPainter extends CustomPainter {
  SkyAirPainter(this.scene, this.lane, {this.clock, Listenable? ticks})
    : super(repaint: ticks);

  final SkyScene scene;
  final double lane;

  /// Null holds everything still.
  final LandscapeClock? clock;

  // Made once, as a tick only moves things.
  late final _key = _AirKey(scene);
  late final _drops = _dropsOf(scene.rain, scene.storm, scene.snow, scene.wind);

  /// Near and far drops, over the open sky and, quieter, behind the words.
  late final _fallPaints = [
    for (final strength in const [1.0, .66])
      for (final near in const [true, false])
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = scene.snow ? (near ? 2.4 : 1.6) : (near ? 1.2 : .8)
          ..color = _key.fall.withValues(
            alpha:
                strength * (scene.snow ? (near ? .9 : .6) : (near ? .8 : .5)),
          ),
  ];

  /// Where the clouds of an open sky are: along the width, down the lane, their
  /// size and shape, and how fast they are for the wind.
  static const _few = [
    (x: .30, y: .72, size: .60, stretch: 1.25, shape: 0, speed: 1.0),
    (x: .80, y: .46, size: .40, stretch: 1.6, shape: 1, speed: .7),
  ];
  static const _some = [
    (x: .40, y: .32, size: .36, stretch: 1.7, shape: 1, speed: .5),
    (x: .92, y: .46, size: .50, stretch: 1.2, shape: 2, speed: .65),
    (x: .14, y: .68, size: .74, stretch: 1.15, shape: 0, speed: .85),
    (x: .66, y: .86, size: .88, stretch: 1.3, shape: 3, speed: 1.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final time = clock?.seconds ?? 0;
    final art = _AirArt._cache[_key];
    canvas.clipRect(Offset.zero & size);
    switch (scene.clouds) {
      case SkyClouds.unknown:
        break;
      case SkyClouds.wisps:
        _strip(canvas, size, art.strips[0], 0, time * .6);
      case SkyClouds.few || SkyClouds.some:
        final clouds = scene.clouds == SkyClouds.few ? _few : _some;
        // A strong wind pulls them out ahead, and threads of cloud between them.
        final torn = scene.wind == SkyWind.strong;
        if (torn) _strip(canvas, size, art.strips[0], 4, time * .8);
        // A wide sky shows more clouds, not larger ones.
        final run = math.max(360.0, size.width / (size.width / 360).round());
        for (final cloud in clouds) {
          final x =
              (cloud.x * run + time * scene.wind.speed * cloud.speed) % run;
          for (var at = x - run; at < size.width + 80; at += run) {
            canvas
              ..save()
              ..translate(at, cloud.y * lane)
              ..skew(torn ? -.42 : 0, 0)
              ..scale(cloud.size * cloud.stretch * (torn ? 1.2 : 1), cloud.size)
              ..drawPicture(art.clouds[cloud.shape])
              ..restore();
          }
        }
      case SkyClouds.mist || SkyClouds.full:
        for (final (i, strip) in art.strips.indexed) {
          // It falls out of the lowest deck.
          if (i == 2 && scene.storm) _lightning(canvas, size, time);
          if (i == 2 && scene.rain != SkyRain.none) _fall(canvas, size, time);
          _strip(
            canvas,
            size,
            strip,
            lane *
                (scene.clouds == SkyClouds.mist
                    ? const [.7, 1.1, 1.65][i]
                    : const [-.12, .2, .56][i]),
            time * const [.45, .7, 1.0][i],
          );
        }
    }
  }

  /// A strip of cloud repeats itself, so it can drift on for ever.
  void _strip(
    Canvas canvas,
    Size size,
    ui.Picture strip,
    double y,
    double time,
  ) {
    canvas
      ..save()
      ..translate(time * scene.wind.speed % _AirArt.run - _AirArt.run, y);
    for (var x = 0.0; x < size.width + _AirArt.run; x += _AirArt.run) {
      canvas
        ..drawPicture(strip)
        ..translate(_AirArt.run, 0);
    }
    canvas.restore();
  }

  static const _sheet = 180.0;
  static const _width = 420.0;

  /// Drops as lines or flakes as points, near and far, each on a sheet that
  /// repeats itself. By rain, and by how much the wind slants it.
  static final _sheets = <(SkyRain, bool, bool, SkyWind), List<Float32List>>{};

  static List<Float32List> _dropsOf(
    SkyRain rain,
    bool storm,
    bool snow,
    SkyWind wind,
  ) => _sheets[(rain, storm, snow, wind)] ??= () {
    final random = math.Random(63);
    final slant = snow ? 0.0 : _slant(wind);
    final (count, length) = snow
        ? (60, 0.0)
        : switch (rain) {
            _ when storm => (270, 17.0),
            SkyRain.heavy => (270, 17.0),
            SkyRain.steady => (170, 14.0),
            _ => (80, 8.0),
          };
    return [
      for (final near in const [1.0, .68])
        Float32List.fromList([
          for (var i = 0; i < count; i++)
            ...() {
              // Evenly spread, as rain is.
              final x = (i + random.nextDouble()) / count * _width;
              final y = random.nextDouble() * _sheet;
              return snow
                  ? [x, y]
                  : [x, y, x - slant * length * near, y + length * near];
            }(),
        ]),
    ];
  }();

  static double _slant(SkyWind wind) => switch (wind) {
    SkyWind.calm => -.14,
    SkyWind.fresh => -.28,
    SkyWind.strong => -.5,
  };

  void _fall(Canvas canvas, Size size, double time) {
    final snow = scene.snow;
    final slant = snow ? 0.0 : _slant(scene.wind);
    final mode = snow ? ui.PointMode.points : ui.PointMode.lines;
    for (var part = 0; part < 2; part++) {
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTRB(
            0,
            part == 0 ? lane * .7 : lane,
            size.width,
            part == 0 ? lane : size.height,
          ),
        );
      for (var i = 0; i < 2; i++) {
        final speed = snow ? const [12.0, 8.0][i] : const [78.0, 56.0][i];
        for (
          var y = time * speed % _sheet - _sheet;
          y < size.height;
          y += _sheet
        ) {
          for (
            var x = (-slant * y) % _width - _width;
            x < size.width;
            x += _width
          ) {
            canvas
              ..save()
              ..translate(x, y)
              ..drawRawPoints(mode, _drops[i], _fallPaints[part * 2 + i])
              ..restore();
          }
        }
      }
      canvas.restore();
    }
  }

  static final _light = Paint()
    ..shader = ui.Gradient.radial(
      Offset.zero,
      1,
      [
        for (final fall in const [1.0, .55, .16, 0.0])
          const Color(0xFFF3F1FA).withValues(alpha: fall),
      ],
      const [0, .35, .7, 1],
    );

  /// Light inside the clouds, that swells now and then. It never flashes.
  void _lightning(Canvas canvas, Size size, double time) {
    final glow = clock == null ? 0.0 : Lightning.glow(time);
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, size.width, lane))
      ..translate(size.width * .7, lane * .5)
      ..scale(74, 24)
      ..drawCircle(
        Offset.zero,
        1,
        _light..color = Colors.black.withValues(alpha: .34 + .4 * glow),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(SkyAirPainter old) =>
      old.scene != scene || old.lane != lane || old.clock != clock;
}

/// Everything that decides how the clouds look.
@immutable
class _AirKey {
  _AirKey(SkyScene scene)
    : clouds = scene.clouds,
      rain = scene.rain,
      storm = scene.storm,
      sky = scene.sky,
      middle = scene.middle,
      zenith = scene.zenith,
      decks = scene.decks;

  final SkyClouds clouds;
  final SkyRain rain;
  final bool storm;
  final CampusSky sky;
  final Color middle;
  final Color zenith;
  final List<Color> decks;

  Color get fall => sky.behindText(
    Color.lerp(sky.isDark ? sky.cloud : Colors.white, sky.bottom, .2)!,
  );

  @override
  bool operator ==(Object other) =>
      other is _AirKey &&
      other.clouds == clouds &&
      other.rain == rain &&
      other.storm == storm &&
      other.sky == sky &&
      listEquals(other.decks, decks);

  @override
  int get hashCode => Object.hash(clouds, rain, storm, sky);
}

/// The clouds of one sky, painted once and then only moved.
class _AirArt extends LandscapeArt {
  _AirArt(_AirKey key)
    : clouds = switch (key.clouds) {
        SkyClouds.few ||
        SkyClouds.some => [for (var i = 0; i < 4; i++) _cumulus(i, key)],
        _ => const [],
      },
      strips = switch (key.clouds) {
        SkyClouds.wisps || SkyClouds.few || SkyClouds.some => [_wisps(key)],
        SkyClouds.mist => [for (var i = 0; i < 3; i++) _mist(i, key)],
        SkyClouds.full => [for (var i = 0; i < 3; i++) _bank(i, key)],
        _ => const [],
      };

  static final _cache = ArtCache<_AirKey, _AirArt>(_AirArt.new, size: 6);

  /// The length of a strip.
  static const run = 420.0;

  final List<ui.Picture> clouds;
  final List<ui.Picture> strips;

  @override
  Iterable<ui.Picture> get pictures => [...clouds, ...strips];

  /// A heap of tufts, about 110 wide, on a flat foot at y = 0. The far ones
  /// come first, and every tuft is lit from above, so that the near ones stand
  /// out from the heap without a line around them.
  static ui.Picture _cumulus(int shape, _AirKey key) => recordPicture((c) {
    final sky = key.sky;
    final random = math.Random(shape * 13 + 5);
    final light = Color.lerp(sky.cloud, sky.sun, .4)!;
    final shade = Color.lerp(sky.cloud, key.zenith, sky.isDark ? .55 : .42)!;
    final tones = [
      for (final t in const [0.0, .3, .6, 1.0])
        _Tufts(c, Color.lerp(shade, light, t)!),
    ];
    final foot = _Tufts(c, shade);
    // Where the heap is highest, and a second top beside it.
    final top = const [-.22, .3, .02, -.12][shape];
    final second = const [.42, -.42, .55, .5][shape];
    double height(double u) {
      double hump(double at, double width) =>
          math.exp(-math.pow((u - at) / width, 2).toDouble());
      return (hump(top, .3) + .62 * hump(second, .3) + .1) *
          (1 - math.pow(u.abs(), 3));
    }

    for (var row = 0; row < 4; row++) {
      final up = 1 - row / 3;
      const count = 11;
      for (var i = 0; i < count; i++) {
        final u = -1 + 2 * (i + random.nextDouble()) / count;
        final high = height(u);
        final r = (3.5 + 9 * high) * (.7 + random.nextDouble() * .6);
        final x = u * 43;
        final y = -2.5 - high * 20 * up - random.nextDouble() * 3;
        // Both ends fray out.
        final there = 1 - math.pow(u.abs(), 2.4).toDouble();
        final lit = up * .7 + high * .4 + random.nextDouble() * .25 - .1;
        tones[(lit * 3).round().clamp(0, 3)].add(x, y, r * 1.4, r, .78 * there);
        if (lit > .2) {
          tones[3].add(
            x - r * .2,
            y - r * .3,
            r * .9,
            r * .6,
            .5 * lit * there,
          );
        }
      }
    }
    // Its foot is flat, and dissolves in shade.
    for (var i = 0; i < 6; i++) {
      final u = (-1 + 2 * (i + random.nextDouble()) / 6) * .4;
      foot.add(
        u * 50,
        -2.5 - random.nextDouble() * 2,
        17,
        3.2,
        sky.isDark ? .26 : .34,
      );
    }
  });

  /// A deck of cloud across the whole sky, that dissolves downwards. Where its
  /// billows are thin the light comes through, here and there.
  static ui.Picture _bank(int layer, _AirKey key) => recordPicture((c) {
    final sky = key.sky;
    final body = key.decks[layer];
    final light = Color.lerp(
      body,
      sky.cloud,
      key.storm
          ? .3
          : switch (key.rain) {
              SkyRain.none => .9,
              SkyRain.little => .6,
              SkyRain.steady => .42,
              SkyRain.heavy => .34,
            },
    )!;
    final random = math.Random(layer * 11 + 4);
    final depth = const [34.0, 36.0, 52.0][layer];
    c.drawRect(
      Rect.fromLTWH(0, 0, run, depth),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, depth),
          [
            body.withValues(alpha: 0),
            body.withValues(alpha: .9),
            body.withValues(alpha: .55),
            body.withValues(alpha: 0),
          ],
          const [0, .22, .5, 1],
        ),
    );
    final heap = _Tufts(c, body);
    final glow = _Tufts(c, light);
    final under = _Tufts(
      c,
      layer == 2 ? body : Color.lerp(body, sky.shade, .25)!,
    );
    void around(double x, double rx, void Function(double x) add) {
      add(x);
      if (x < rx) add(x + run);
      if (x > run - rx) add(x - run);
    }

    for (var x = 0.0; x < run; x += 13 + random.nextDouble() * 15) {
      final wave = math.sin(x / run * 6 * math.pi + layer * 2.1);
      final r = 11 + 5 * wave + random.nextDouble() * 9;
      final y = 6 - 3 * wave + random.nextDouble() * 5;
      final lit = math.pow(random.nextDouble(), 1.6).toDouble();
      around(x, r * 2.4, (x) {
        glow.add(x, y - r * .3, r * 1.9, r * .8, .35 + .55 * lit);
        heap.add(x + 3, y + r * .28, r * 2.0, r * .78, .8);
        under.add(x + 6, y + r * .85, r * 1.7, r * .4, .3);
      });
    }
  });

  /// High ice: long threads, all combed the same way.
  static ui.Picture _wisps(_AirKey key) => recordPicture((c) {
    final random = math.Random(9);
    final tufts = _Tufts(c, key.sky.cloud);
    for (final (x, y, long) in const [
      (62.0, 13.0, 1.0),
      (205.0, 33.0, .7),
      (318.0, 17.0, 1.2),
    ]) {
      for (var i = 0; i < 26; i++) {
        final along = random.nextDouble() * 2 - 1;
        final across = random.nextDouble() * 2 - 1;
        tufts.add(
          x + along * 44 * long,
          y - along * 4.5 + across * 5,
          (14 + random.nextDouble() * 26) * long,
          .7 + random.nextDouble() * 1.5,
          (key.sky.isDark ? .16 : .3) * (1 - along.abs() * .6),
        );
      }
    }
  });

  static ui.Picture _mist(int layer, _AirKey key) => recordPicture((c) {
    final random = math.Random(layer + 8);
    final tufts = _Tufts(
      c,
      key.sky.behindText(Color.lerp(key.sky.cloud, key.sky.bottom, .35)!),
    );
    for (var x = 0.0; x < run; x += 30) {
      final rx = 60 + random.nextDouble() * 50;
      final wave = math.sin(x / run * 4 * math.pi + layer * 1.7);
      final y = random.nextDouble() * 12 - 6 + wave * 6,
          ry = 6 + random.nextDouble() * 9;
      final strength = .3 + random.nextDouble() * .3;
      for (final at in [x, if (x < 120) x + run, if (x > run - 120) x - run]) {
        tufts.add(at, y, rx, ry, strength);
      }
    }
  });
}

/// Soft round tufts of one colour, as in the clouds over the mountain. One
/// shader serves all of them, so nothing needs a blur.
class _Tufts {
  _Tufts(this.canvas, Color color)
    : _paint = Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          1,
          [
            for (final alpha in const [1.0, .94, .62, .22, .05, 0.0])
              color.withValues(alpha: alpha),
          ],
          const [0, .38, .62, .82, .93, 1],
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
