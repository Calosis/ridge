import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/landscape/art_cache.dart';
import '../../ui/landscape/mountain_relief.dart';
import '../../ui/landscape/scene_light.dart';
import '../../ui/landscape/year/year_ground.dart';
import 'day_travel.dart';
import 'free_day_meadow.dart';

export '../../ui/landscape/year/year_ground.dart' show YearPlace;

/// The land under the days that have nothing on them: Table Mountain as one
/// drawn line, and in front of it the place where the year is.
///
/// It lies behind the days and stays where it is while one free day follows
/// another. Only the sun moves: it stands under the day in the week above, low
/// on a Monday and on a Sunday. On the way to a day that has something on it,
/// the land sinks out of the page with the finger, and it rises on the way back.
///
/// The line draws itself the first time. After that only the sun comes up
/// again.
class FreeDayLand extends StatefulWidget {
  const FreeDayLand({
    super.key,
    required this.travel,
    required this.placeOn,
    required this.week,
    required this.height,
    required this.below,
    required this.child,
  });

  final DayTravel travel;

  /// Where the year is on a day without anything on it. Null for every other.
  final YearPlace? Function(DateTime day) placeOn;

  /// The left and the right end of the week above, from the edges of this.
  final EdgeInsets week;

  /// The least height of a day.
  final double height;

  /// How far the page goes on under the days, behind the dock.
  final double below;

  /// The days. Each free one stands in a [FreeDayRoom].
  final Widget child;

  @override
  State<FreeDayLand> createState() => _FreeDayLandState();
}

class _FreeDayLandState extends State<FreeDayLand>
    with TickerProviderStateMixin {
  late final _drawn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );
  late final _risen = AnimationController(vsync: this);
  final _heights = _Heights();
  final _places = <DateTime, YearPlace?>{};

  /// Each is told only when it moves: from one free day to the next that is the
  /// sun alone.
  final _lie = ValueNotifier<_Lie?>(null);
  final _sun = ValueNotifier<_Sun?>(null);

  /// Nobody has seen the land yet.
  bool _fresh = true;

  /// The day on show has nothing on it.
  bool _free = false;

  @override
  void initState() {
    super.initState();
    widget.travel.addListener(_follow);
    _heights.addListener(_place);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(FreeDayLand old) {
    super.didUpdateWidget(old);
    if (old.travel != widget.travel) {
      old.travel.removeListener(_follow);
      widget.travel.addListener(_follow);
    }
    _places.clear();
    _follow();
  }

  YearPlace? _placeOn(DateTime day) =>
      _places.putIfAbsent(day, () => widget.placeOn(day));

  void _follow() {
    final travel = widget.travel, other = travel.other;
    final free = _placeOn(travel.day) != null;
    final near = free || other != null && _placeOn(other) != null;
    if (context.reduceMotion) {
      _drawn.value = _risen.value = 1;
    } else {
      if (near && _drawn.value == 0) _drawn.forward();
      if (free && !_free) {
        _risen.value = 0;
        // The first time it waits for the mountain.
        _risen.animateTo(
          1,
          duration: Duration(milliseconds: _fresh ? 1150 : 700),
          curve: Interval(_fresh ? .3 : 0, 1, curve: RidgeMotion.enter),
        );
        _fresh = false;
      }
      // Out of sight, so that it can rise again.
      if (!near) _risen.value = 0;
    }
    _free = free;
    _place();
  }

  /// Where the land and the sun are between the two days in sight.
  void _place() {
    final travel = widget.travel;
    final day = travel.day, other = travel.other, offset = travel.offset;
    final here = _placeOn(day), there = other == null ? null : _placeOn(other);
    final gone = offset.abs().clamp(0.0, 1.0);
    double foot(DateTime day) =>
        math.max(widget.height, _heights[day] ?? 0) - _LandPainter.front;

    final _Lie? lie;
    if (here != null && there != null) {
      lie = (
        foot: ui.lerpDouble(foot(day), foot(other!), gone)!,
        first: offset > 0 ? there : here,
        last: offset > 0 ? here : there,
        // Without a difference there is no seam, and nothing moves.
        seam: here == there ? 1 : (offset > 0 ? offset : 1 + offset),
      );
    } else if (here ?? there case final place?) {
      // One of the two has something on it. The land goes down behind the
      // dock, as far as that day is in sight.
      final away = other == null
          ? 0.0
          : here != null
          ? gone
          : 1 - gone;
      final deep =
          _LandPainter.standOn(MediaQuery.sizeOf(context)) + widget.below;
      lie = (
        foot: foot(here != null ? day : other!) + away * deep,
        first: place,
        last: place,
        seam: 1,
      );
    } else {
      lie = null;
    }
    _lie.value = lie;
    _sun.value = lie == null
        ? null
        : (foot: lie.foot, column: _columnBetween(day, other, gone));
  }

  /// 0 on a Monday, 6 on a Sunday, and between them on the way from [day] to
  /// [other].
  double _columnBetween(DateTime day, DateTime? other, double gone) {
    final from = day.weekday - 1.0;
    if (other == null) return from;
    if (day.difference(other).inDays.abs() >= 7) {
      return ui.lerpDouble(from, other.weekday - 1.0, gone)!;
    }
    return (widget.travel.selection - DayTravel.number(day) + from) % 7;
  }

  @override
  void dispose() {
    widget.travel.removeListener(_follow);
    _drawn.dispose();
    _risen.dispose();
    _heights.dispose();
    _lie.dispose();
    _sun.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      for (final painter in [
        _SunPainter(
          sun: _sun,
          risen: _risen,
          week: widget.week,
          screen: MediaQuery.sizeOf(context),
          color: context.rc.sun,
        ),
        _LandPainter(
          lie: _lie,
          drawn: _drawn,
          below: widget.below,
          screen: MediaQuery.sizeOf(context),
          colors: context.rc,
          dark: context.isNight,
        ),
      ])
        Positioned.fill(
          child: RepaintBoundary(child: CustomPaint(painter: painter)),
        ),
      _HeightsScope(heights: _heights, child: widget.child),
    ],
  );
}

/// Where the mountain stands, in the page of the days, and what lies before it.
/// While two places are in sight they meet at [seam], a part of the width.
typedef _Lie = ({double foot, YearPlace first, YearPlace last, double seam});

/// Over which day of the week the sun is, from the same [foot].
typedef _Sun = ({double foot, double column});

/// A free day on the [FreeDayLand]: what it says, and under that room for the
/// mountain.
class FreeDayRoom extends SingleChildRenderObjectWidget {
  const FreeDayRoom({
    super.key,
    required this.day,
    required Widget super.child,
  });

  final DateTime day;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRoom(day, _HeightsScope.of(context), _LandPainter.roomOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderRoom).update(
        day,
        _HeightsScope.of(context),
        _LandPainter.roomOf(context),
      );
}

/// How high each day in sight is, so that the land can stand at the end of it.
/// Known once the days are laid out, which is before anything is painted.
class _Heights extends ChangeNotifier {
  final _of = <DateTime, double>{};

  double? operator [](DateTime day) => _of[day];

  void set(DateTime day, double height) {
    if (_of[day] == height) return;
    _of[day] = height;
    if (_of.length > 6) _of.remove(_of.keys.first);
    notifyListeners();
  }
}

class _HeightsScope extends InheritedWidget {
  const _HeightsScope({required this.heights, required super.child});

  final _Heights heights;

  static _Heights of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HeightsScope>()!.heights;

  @override
  bool updateShouldNotify(_HeightsScope old) => old.heights != heights;
}

class _RenderRoom extends RenderProxyBox {
  _RenderRoom(this._day, this._heights, this._room);

  DateTime _day;
  _Heights _heights;
  double _room;

  void update(DateTime day, _Heights heights, double room) {
    if (day == _day && heights == _heights && room == _room) return;
    _day = day;
    _heights = heights;
    _room = room;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child!..layout(constraints, parentUsesSize: true);
    size = constraints.constrain(
      Size(child.size.width, child.size.height + _room),
    );
    _heights.set(_day, size.height);
  }
}

/// The sun, which goes behind the mountain.
class _SunPainter extends CustomPainter {
  _SunPainter({
    required this.sun,
    required this.risen,
    required this.week,
    required this.screen,
    required this.color,
  }) : super(repaint: Listenable.merge([sun, risen]));

  final ValueNotifier<_Sun?> sun;
  final Animation<double> risen;
  final EdgeInsets week;
  final Size screen;
  final Color color;

  static const size = 12.0, over = 3.0, glow = 46.0;
  static final _pictures = PictureCache<Color>(2);

  @override
  void paint(Canvas canvas, Size size) {
    final sun = this.sun.value;
    if (sun == null || risen.value == 0) return;

    final high = _LandPainter.mountainOn(screen).height;
    final (:foot, :column) = sun;
    // After a Sunday it sets on the right while it comes up on the left.
    for (final column in [column, if (column > 6) column - 7]) {
      final across = (column + .5) / 7;
      final up = 1 - math.pow(2 * across - 1, 2);
      // Low on a Monday and on a Sunday, and gone at the ends of the week.
      final gone = math.max(0.0, (column - 3).abs() - 3);
      canvas
        ..save()
        ..translate(
          week.left + (size.width - week.horizontal) * across,
          foot -
              ui.lerpDouble(16, high + over, up.toDouble())! +
              gone * 130 +
              (1 - risen.value) * (high + 40),
        )
        ..drawPicture(_pictures.of(color, _draw))
        ..restore();
    }
  }

  void _draw(Canvas canvas) => canvas
    ..drawCircle(
      Offset.zero,
      glow,
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, glow, [
          color.withValues(alpha: .26),
          color.withValues(alpha: 0),
        ]),
    )
    ..drawCircle(Offset.zero, size, Paint()..color = color);

  @override
  bool shouldRepaint(_SunPainter old) =>
      old.sun != sun ||
      old.week != week ||
      old.screen != screen ||
      old.color != color;
}

/// The mountain and what lies before it. Both are recorded once and then only
/// moved.
class _LandPainter extends CustomPainter {
  _LandPainter({
    required this.lie,
    required this.drawn,
    required this.below,
    required this.screen,
    required this.colors,
    required this.dark,
  }) : super(repaint: Listenable.merge([lie, drawn]));

  final ValueNotifier<_Lie?> lie;
  final Animation<double> drawn;
  final double below;
  final Size screen;
  final RidgeColors colors;
  final bool dark;

  /// How much of the land is seen above the end of the days, and how far it
  /// goes on as a picture. The rest is behind the dock.
  static const front = 26.0, _strip = 56.0, _scale = 1.25;

  /// The land goes on under the page, for when it is pulled up past its end.
  static const _onward = 800.0;

  /// The mountain, as wide as a phone and larger on a tablet.
  static Size mountainOn(Size screen) {
    final wide = math.min(
      screen.width,
      screen.shortestSide < 600 ? 620.0 : 900.0,
    );
    return Size(wide, (wide * .185).clamp(60, math.max(104, wide * .16)));
  }

  /// From the end of a day to the highest light over the mountain.
  static double standOn(Size screen) =>
      front + mountainOn(screen).height + _SunPainter.over + _SunPainter.glow;

  /// Up to where nothing may stand on a free day, from its end.
  static double roomOf(BuildContext context) =>
      front +
      mountainOn(MediaQuery.sizeOf(context)).height +
      _SunPainter.over +
      _SunPainter.size +
      4;

  @override
  void paint(Canvas canvas, Size size) {
    final lie = this.lie.value;
    if (lie == null) return;

    final w = size.width, foot = lie.foot;
    final mountain = mountainOn(screen);
    canvas
      ..save()
      ..translate((w - mountain.width) / 2, foot - mountain.height);
    if (drawn.value == 1) {
      canvas.drawPicture(
        _mountains.of((
          mountain,
          dark,
          colors.ink3,
        ), (canvas) => _mountain(canvas, mountain, 1)),
      );
    } else {
      _mountain(
        canvas,
        mountain,
        const Interval(
          .12,
          1,
          curve: Curves.easeInOutCubic,
        ).transform(drawn.value),
      );
    }
    // The land comes up with the mountain.
    final up = RidgeMotion.enter.transform((drawn.value / .6).clamp(0, 1));
    canvas
      ..restore()
      ..save()
      ..translate(0, foot + (1 - up) * 70);
    if (lie.first == lie.last) {
      _ground(canvas, w, lie.first);
    } else {
      final seam = lie.seam * w;
      for (final (place, from, to) in [
        (lie.first, 0.0, seam),
        (lie.last, seam, w),
      ]) {
        canvas
          ..save()
          ..clipRect(Rect.fromLTRB(from, -200, to, front + below + _onward));
        _ground(canvas, w, place);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  void _ground(Canvas canvas, double w, YearPlace place) => canvas
    ..drawPicture(
      _strips.of((
        place,
        dark,
        w,
        colors.canvas,
      ), (canvas) => _paintStrip(canvas, w, place)),
    )
    ..drawRect(
      Rect.fromLTRB(0, _strip + 10, w, front + below + _onward),
      Paint()..color = _shoreOf(place),
    );

  static final _mountains = PictureCache<(Size, bool, Color)>(4);

  // The pen needs the line on every frame, always at the same size.
  static Size? _drawnAt;
  static late Path _line, _body;
  static late ui.PathMetric _way;

  /// As far as the [pen] has come, from 0 to 1.
  void _mountain(Canvas canvas, Size size, double pen) {
    final onto = Matrix4.diagonal3Values(
      size.width / MountainRelief.width,
      size.height / MountainRelief.height,
      1,
    ).storage;
    final bottom = size.height + 8;
    if (_drawnAt != size) {
      _drawnAt = size;
      _line = MountainRelief.skyline.transform(onto);
      _way = _line.computeMetrics().first;
      _body = Path.from(_line)
        ..lineTo(size.width, bottom)
        ..lineTo(0, bottom)
        ..close();
    }
    if (pen == 0) return;

    // As pale as the air in front of it.
    final sky = _light.sky;
    final haze = dark ? sky.ridge : sky.mid;
    canvas
      ..save()
      ..clipPath(_body);
    // A wash of colour follows the pen, wet at its edge.
    final x = _way.getTangentForOffset(_way.length * pen)!.position.dx;
    if (pen < 1) canvas.clipRect(Rect.fromLTRB(0, 0, x, bottom));
    canvas
      ..save()
      ..transform(onto)
      ..drawPicture(MountainRelief.on(haze).bright)
      ..restore();
    if (pen < 1) {
      final wet = size.width * .3 * (1 - pen) + 20;
      canvas.drawRect(
        Rect.fromLTRB(x - wet, 0, x, bottom),
        Paint()
          ..shader = ui.Gradient.linear(Offset(x - wet, 0), Offset(x, 0), [
            colors.canvas.withValues(alpha: 0),
            colors.canvas,
          ]),
      );
    }
    canvas
      ..restore()
      ..drawPath(
        pen == 1 ? _line : _way.extractPath(0, _way.length * pen),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = colors.ink3,
      );
  }

  static final _strips = PictureCache<(YearPlace, bool, double, Color)>(8);

  /// A bright morning, or the blue hour when Ridge is dark. Not the light of
  /// this minute: the day on show may be far away.
  SceneLight get _light => dark ? _blueHour : _morning;
  static final _morning = SceneLight.at(
    DateTime.utc(1, 1, 15, 9),
    Brightness.light,
  );
  static final _blueHour = SceneLight.at(
    DateTime.utc(1, 1, 15, 20, 22),
    Brightness.dark,
  );

  YearGround _groundOf(YearPlace place) =>
      _grounds[(place, dark)] ??= YearGround.of(place, _light);
  static final _grounds = <(YearPlace, bool), YearGround>{};

  /// The land in front, down to the end of the page. A term is only sketched.
  Color _shoreOf(YearPlace place) => place.away
      ? _grassOn(place)
      : mixed(_grassOn(place), colors.canvas, FreeDayMeadow.pale);

  /// At night the land takes the plum of the mountain, except for the sand.
  Color _grassOn(YearPlace place) {
    final own = _groundOf(place).on(_near(place)).color;
    final sand = place.away && place.season == CapeSeason.summer;
    return !dark || sand
        ? own
        : place.away
        ? mixed(own, _light.sky.shade, .7)
        : mixed(own, _light.sky.ridge, .72);
  }

  /// What the land in front is made of.
  static Color _near(YearPlace place) => switch (place) {
    // design: the sand of BeachGround
    (season: CapeSeason.summer, away: true) => const Color(0xFFEBD3A6),
    // design: stubble at the end of the vines
    (season: CapeSeason.autumn, away: true) => const Color(0xFFD8CB92),
    // design: wet grass, pale enough for the words of the dock
    (season: CapeSeason.winter, away: true) => const Color(0xFF94C796),
    // design: the meadow under the daisies, as pale
    (season: CapeSeason.spring, away: true) => const Color(0xFFA3CC8C),
    // design: a dry lawn, like that of CampusGround
    (season: CapeSeason.summer, away: false) => const Color(0xFFA9B377),
    // design: the same lawn in autumn
    (season: CapeSeason.autumn, away: false) => const Color(0xFFA3A768),
    // design: the same lawn after the rain
    (season: CapeSeason.winter, away: false) => const Color(0xFF6FA876),
    // design: the same lawn in spring
    (season: CapeSeason.spring, away: false) => const Color(0xFF86B777),
  };

  void _paintStrip(Canvas c, double w, YearPlace place) {
    final ground = _groundOf(place);
    final wide = w / _scale;
    const deep = _strip / _scale;
    c
      ..save()
      ..scale(_scale);
    (place.away
            ? ground
            : FreeDayMeadow(
                ground.light,
                season: place.season,
                grass: _grassOn(place),
                paper: colors.canvas,
              ))
        .paint(c, wide, deep, wide > 480 ? wide - 170 : wide * .60);
    c
      ..drawPath(
        ground.land(wide, deep + 12, const [
          deep - 2, deep - 4, deep - 1, deep - 5, deep - 2, //
        ]),
        Paint()..color = _shoreOf(place),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_LandPainter old) =>
      old.lie != lie ||
      old.below != below ||
      old.screen != screen ||
      old.colors != colors ||
      old.dark != dark;
}
