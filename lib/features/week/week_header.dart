import 'dart:math' as math;

import 'package:flutter/rendering.dart'
    show OverScrollHeaderStretchConfiguration;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../core/week/week_ahead.dart';
import '../../core/week/week_words.dart';
import '../../data/campus_info/campus_words.dart' show rangeWords;
import '../../data/personal/personal_models.dart' show campusDay;
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/landscape/landscape_look.dart';
import '../../ui/landscape/scene_light.dart';
import '../../ui/landscape/week/week_swell.dart';
import '../../ui/landscape/year/year_ground.dart' show heightOver;
import '../../ui/ridge_components.dart';
import 'week_strip.dart';

/// The week as Table Bay: a swell for every day, higher the more is on, with
/// the days in a row under it. The sky is that of this minute, and a boat is
/// where the student is in the week.
class WeekHeader extends StatefulWidget {
  const WeekHeader({
    super.key,
    required this.week,
    required this.isNext,
    required this.onOther,
    required this.onDay,
  });

  final WeekAhead week;

  /// Whether this is the week after the present one.
  final bool isNext;

  /// Shows the other one of the two.
  final VoidCallback onOther;
  final ValueChanged<DateTime> onDay;

  @override
  State<WeekHeader> createState() => _WeekHeaderState();
}

class _WeekHeaderState extends State<WeekHeader>
    with SingleTickerProviderStateMixin {
  /// The boat sails to its place, once for each week that is looked at.
  late final _sail = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _sail.value = 1;
    } else if (_sail.isDismissed) {
      _sail.forward();
    }
  }

  @override
  void didUpdateWidget(WeekHeader old) {
    super.didUpdateWidget(old);
    if (old.week.monday != widget.week.monday && !context.reduceMotion) {
      _sail.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _sail.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final week = widget.week;
    final now = ClockScope.now(context);
    final scope = RidgeSkyScope.maybeOf(context);
    final free = scope?.campusLight ?? true;
    final sky = (free ? CampusSky.at(now) : CampusSky.brand)
        .forAppearance(Theme.of(context).brightness)
        .forWeather(scope?.weather);
    final hour = free ? now : DateTime.utc(now.year, now.month, now.day, 13);
    final gutters = ridgeGutters(context, max: RidgeSpace.maxWide);
    final size = MediaQuery.sizeOf(context);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35);
    final short = context.window.short;
    final type = context.type;
    final name = widget.isNext ? 'Next week' : 'This week';
    final headline = weekHeadline(week, unknown: name);
    TextSpan span(String text, TextStyle style) => TextSpan(
      text: text,
      style: style.copyWith(color: sky.text),
    );
    final lines = [
      if (headline.count.isNotEmpty)
        TextSpan(
          children: [
            span(headline.count, type.figure(short ? 46 : 72)),
            span(' ${headline.unit}', type.heading),
          ],
        ),
      if (headline.words.isNotEmpty)
        span(
          keptTogether(headline.words),
          headline.count.isEmpty && headline.words.length < 28 && !short
              ? type.title
              : type.heading,
        ),
      span(rangeWords(week.monday, week.sunday, now), type.lead),
    ];
    final room = math.max(0.0, math.min(size.width - gutters.horizontal, 520));
    Size measure(InlineSpan text) {
      final painter = TextPainter(
        text: text,
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout(maxWidth: room.toDouble());
      final measured = painter.size;
      painter.dispose();
      return measured;
    }

    // The boat waits on the left until the week begins.
    final day = campusDay(now).difference(week.monday).inDays;
    return SliverPersistentHeader(
      pinned: true,
      delegate: _WeekDelegate(
        week: week,
        name: name,
        other: widget.isNext ? 'This week' : 'Next week',
        onOther: widget.onOther,
        onDay: widget.onDay,
        now: now,
        ink: sky.text,
        light: SceneLight(sky, MountainLight.at(hour, scope?.weather).city),
        lines: lines,
        sizes: [for (final line in lines) measure(line)],
        colors: context.rc,
        top: MediaQuery.paddingOf(context).top,
        width: size.width,
        gutters: gutters,
        room: room.toDouble(),
        scaler: scaler,
        short: short,
        strip: WeekStrip.heightIn(context, week),
        still: context.reduceMotion,
        back: !RidgePane.isRoot(context),
        today: day < 0 ? null : day.clamp(0, 6),
        sail: _sail,
      ),
    );
  }
}

class _WeekDelegate extends SliverPersistentHeaderDelegate {
  _WeekDelegate({
    required this.week,
    required this.name,
    required this.other,
    required this.onOther,
    required this.onDay,
    required this.now,
    required this.ink,
    required this.light,
    required this.lines,
    required this.sizes,
    required this.colors,
    required this.top,
    required this.width,
    required this.gutters,
    required this.room,
    required this.scaler,
    required this.short,
    required this.strip,
    required this.still,
    required this.back,
    required this.today,
    required this.sail,
  });

  static const _bar = 56.0;

  /// How far the days reach up into the water.
  static const _dip = 26.0;

  /// Under the days, for their shadow.
  static const _under = 16.0;

  final WeekAhead week;
  final String name, other;
  final VoidCallback onOther;
  final ValueChanged<DateTime> onDay;
  final DateTime now;
  final Color ink;
  final SceneLight light;
  final List<TextSpan> lines;
  final List<Size> sizes;
  final RidgeColors colors;
  final double top, width, room, strip;
  final EdgeInsets gutters;
  final TextScaler scaler;
  final bool short, still, back;

  /// The day that it is, counted from Monday. Null before the week begins.
  final int? today;
  final Animation<double> sail;

  double get _words => sizes.fold(0, (sum, size) => sum + size.height);

  /// The water, and the mountain between it and the words.
  double get _deep => short ? 84 : (width * .30).clamp(118, 170);
  double get _air => !short
      ? 78
      // Beside the words there is room for the mountain, but not in half of a
      // narrow screen.
      : width < 600
      ? 70
      : 34;

  /// The whole picture. The days begin in it and end under it.
  double get _picture => minExtent + _words + _air + _deep;

  @override
  double get minExtent => top + _bar;

  @override
  double get maxExtent =>
      strip == 0 ? _picture : _picture + strip - _dip + _under;

  @override
  OverScrollHeaderStretchConfiguration get stretchConfiguration =>
      OverScrollHeaderStretchConfiguration();

  late final _view = LandscapeView(
    center: .5,
    zoom: .80,
    wide: WideFraming(
      center: .5,
      anchor: .74,
      zoom: .82,
      reach: short ? .26 : .36,
      sink: 0,
    ),
  );

  late final _swell = WeekSwell(
    days: SwellDays(
      [for (var i = 0; i < 7; i++) _center(i)],
      [for (final day in week.days) day.fullness],
    ),
    light: light,
    width: width,
    deep: _deep,
  );

  /// Over the middle of its day in the row below.
  double _center(int day) {
    final inside = width - gutters.horizontal - 2 * WeekStrip.inset;
    return gutters.left + WeekStrip.inset + inside * (day + .5) / 7;
  }

  /// Where the boat ends up.
  double get _berth {
    final step = _center(1) - _center(0);
    return switch (today) {
      null => math.max(26, _center(0) - step * .5),
      final day => _center(day) + step * (now.hour / 24 - .5),
    };
  }

  @override
  Widget build(
    BuildContext context,
    double shrink,
    bool overlaps,
  ) => LayoutBuilder(
    builder: (context, box) {
      final stretch = math.max(0.0, box.maxHeight - maxExtent);
      final fold = (shrink / (_picture - minExtent)).clamp(0.0, 1.0);
      final closed = const Interval(.5, .95).transform(fold);
      final ink = Color.lerp(this.ink, colors.ink, closed)!;
      final stripTop = _picture - _dip + stretch - shrink;
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value:
            (ink.computeLuminance() > .5
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark)
                .copyWith(
                  statusBarColor: Colors.transparent,
                  systemNavigationBarColor: Colors.transparent,
                ),
        child: ColoredBox(
          color: colors.canvas,
          child: ClipRect(
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: stretch - shrink,
                  height: _picture,
                  // Clouds needn't drift where nobody sees them.
                  child: Visibility(
                    visible: closed < 1,
                    maintainState: true,
                    child: _bay(context, stretch),
                  ),
                ),
                if (closed > 0)
                  Positioned.fill(
                    child: ColoredBox(
                      color: colors.canvas.withValues(alpha: closed),
                    ),
                  ),
                Positioned(
                  left: gutters.left,
                  width: room,
                  top: minExtent + stretch - shrink,
                  child: Opacity(
                    opacity: 1 - const Interval(.1, .5).transform(fold),
                    child: Semantics(
                      header: true,
                      container: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final line in lines)
                            Text.rich(line, textScaler: scaler),
                        ],
                      ),
                    ),
                  ),
                ),
                if (strip > 0)
                  Positioned(
                    left: gutters.left,
                    right: gutters.right,
                    top: stripTop,
                    height: strip,
                    child: Opacity(
                      // It goes under the bar, and must not show through it.
                      opacity: ((stripTop - top - 8) / (_bar - 8)).clamp(
                        0.0,
                        1.0,
                      ),
                      child: WeekStrip(week: week, now: now, onDay: onDay),
                    ),
                  ),
                Positioned(
                  left: gutters.left - (back ? 4 : 0),
                  right: gutters.right - 4,
                  top: top,
                  height: _bar,
                  child: _toolbar(context, ink, closed),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _toolbar(BuildContext context, Color ink, double closed) => Row(
    children: [
      if (back) ...[
        RidgeRoundButton(
          icon: PhosphorIconsRegular.arrowLeft,
          label: 'Back',
          color: ink,
          background: Color.lerp(
            ink.withValues(alpha: .10),
            colors.surface,
            closed,
          ),
          onTap: () => Navigator.maybePop(context),
        ),
        const SizedBox(width: RidgeSpace.m),
      ],
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textScaler: scaler,
            style: context.type.lead.copyWith(color: ink),
          ),
        ),
      ),
      RidgePress(
        onTap: onOther,
        focusRadius: RidgeRadius.control,
        child: Container(
          height: 40,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: ShapeDecoration(
            color: Color.lerp(
              ink.withValues(alpha: .10),
              colors.surface,
              closed,
            ),
            shape: ridgeShape(RidgeRadius.control),
          ),
          child: Text(
            other,
            textScaler: scaler,
            style: context.type.label.copyWith(color: ink),
          ),
        ),
      ),
    ],
  );

  Widget _bay(BuildContext context, double stretch) {
    final horizon = _picture - _deep;
    final high = heightOver(horizon);
    final sky = RidgeSkyScope.maybeOf(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: high,
          child: CampusLandscape(
            date: now,
            height: high,
            weather: sky?.weather,
            campusLight: sky?.campusLight ?? true,
            stretch: stretch,
            pull: stretch.clamp(0, 100),
            view: _view,
            words: _rects,
            trees: false,
            child: const SizedBox.shrink(),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: horizon,
          height: _deep,
          // A swell is its day. For a screen reader the row below is.
          child: GestureDetector(
            excludeFromSemantics: true,
            onTapUp: (tap) => _tapped(tap.localPosition.dx),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _Bay(
                  _swell,
                  from: -30,
                  to: _berth,
                  scale: short ? .8 : 1.12,
                  sail: sail,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _tapped(double x) {
    final step = _center(1) - _center(0);
    final day = ((x - _center(0)) / step).round();
    if (day >= 0 && day < 7) onDay(week.days[day].day);
  }

  /// What stands in front of the sky. The sun and the stars keep clear of it.
  late final List<Rect> _rects = () {
    var y = minExtent;
    return [
      Rect.fromLTWH(gutters.left, top, width - gutters.horizontal, _bar),
      for (final size in sizes)
        Offset(gutters.left, (y += size.height) - size.height) & size,
    ];
  }();

  @override
  bool shouldRebuild(_WeekDelegate old) => true;
}

class _Bay extends CustomPainter {
  _Bay(
    this.swell, {
    required this.from,
    required this.to,
    required this.scale,
    required this.sail,
  }) : super(repaint: sail);

  final WeekSwell swell;
  final double from, to, scale;
  final Animation<double> sail;

  @override
  void paint(Canvas canvas, Size size) {
    final x = from + (to - from) * Curves.easeInOutSine.transform(sail.value);
    canvas.clipRect(Rect.fromLTRB(0, -size.height, size.width, size.height));
    swell.paintBehind(canvas);
    swell.paintBoat(canvas, x, scale: scale);
    swell.paintBefore(canvas);
  }

  @override
  bool shouldRepaint(_Bay old) =>
      old.swell != swell || old.to != to || old.scale != scale;
}
