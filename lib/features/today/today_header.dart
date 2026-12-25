import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart'
    show OverScrollHeaderStretchConfiguration;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:transition_lab/transition_lab.dart';

import '../../core/campus_clock.dart';
import '../../data/campus/campus_weather.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/campus_weather.dart';
import '../../ui/ridge_components.dart';

/// The mountain with the day, the weather and a greeting in its sky.
///
/// It scrolls away with the page and leaves a bar behind, so the notices,
/// Campus Protection and the student's own page stay one tap away.
class TodayHeader extends StatelessWidget {
  const TodayHeader({
    super.key,
    required this.name,
    required this.weather,
    required this.kind,
    required this.campusLight,
    required this.bell,
    required this.onSafety,
    required this.onProfile,
  });

  final String? name;
  final CampusWeatherController? weather;
  final CampusWeatherKind? kind;
  final bool campusLight;

  /// The way to the notices, in the ink the sky needs.
  final Widget Function(Color color) bell;
  final VoidCallback onSafety;
  final VoidCallback onProfile;

  static const _row = 44.0;

  /// The round buttons on the right, which the text keeps clear of.
  static const _buttons = 3;
  static const _controls = _buttons * (_row + RidgeSpace.s) + RidgeSpace.s;

  static Size _measure(
    BuildContext context,
    InlineSpan text,
    TextScaler scale,
  ) {
    final painter = TextPainter(
      text: text,
      textDirection: Directionality.of(context),
      textScaler: scale,
    )..layout();
    final size = painter.size;
    painter.dispose();
    return size;
  }

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final size = MediaQuery.sizeOf(context);
    final gutters = ridgeGutters(context, max: RidgeSpace.maxWide);
    final width = size.width - gutters.horizontal;
    final sky = (campusLight ? CampusSky.at(now) : CampusSky.brand)
        .forAppearance(Theme.of(context).brightness)
        .forWeather(kind);

    // A phone gets the greeting on two lines under the controls. With more
    // width it shares their line, and with little height the weather does too,
    // so the page starts as high up as it can.
    final wide = !context.window.compact;
    final short = context.window.short;
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35);
    final style = (short ? context.type.heading : context.type.hero).copyWith(
      color: sky.text,
    );
    final text = name == null
        ? '${campusGreeting(now)}.'
        : '${campusGreeting(now)},${wide || short ? ' ' : '\n'}$name.';
    final natural = _measure(
      context,
      TextSpan(text: text, style: style),
      scaler,
    );
    final beside = width - _controls;
    final room = !short && !wide
        ? width
        // On its side the mountain stands between the words and the buttons.
        : short && wide
        ? math.min(beside, width * .42)
        : beside;
    final shrink = math.min(1.0, room / natural.width);
    final greetingWidth = natural.width * shrink;
    final greetingHeight = natural.height * shrink;

    final greeting = Semantics(
      header: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(text, style: style, textScaler: scaler),
      ),
    );
    // Beside three buttons there is no room to write the date out.
    final brief = !wide || short;
    final date = brief
        ? '${campusDays[now.weekday - 1].substring(0, 3)} ${now.day} '
              '${campusMonths[now.month - 1].substring(0, 3)}'
        : campusDate(now);
    final conditions = _Conditions(
      date: date,
      spoken: campusDate(now),
      weather: weather,
      color: sky.text,
    );
    final conditionsHeight = scaler.scale(30);
    final conditionsWidth = math.min(
      _measure(
            context,
            TextSpan(text: date, style: context.type.label),
            scaler,
          ).width +
          // The temperature, which may only arrive later.
          (weather == null
              ? 0
              : 12 +
                    _measure(
                      context,
                      TextSpan(text: '28°C', style: RidgeType.figure(24)),
                      scaler,
                    ).width),
      math.min(room, beside),
    );
    // The line the buttons are on. In a low window it holds all of the words.
    final line = math.max(
      _row,
      greetingHeight + (short ? conditionsHeight : 0),
    );
    final pixels = MediaQuery.devicePixelRatioOf(context);
    final foot =
        6 +
        (short
            ? line
            : wide
            ? line + 2 + conditionsHeight
            : _row + 6 + greetingHeight);

    // Where all of this is while the page is at the top. The sun and the stars
    // keep clear of it.
    final top = MediaQuery.paddingOf(context).top;
    final textTop = top + 6;
    Rect greetingAt(double y) =>
        Rect.fromLTWH(gutters.left, textTop + y, greetingWidth, greetingHeight);
    Rect conditionsAt(double y, double height) =>
        Rect.fromLTWH(gutters.left, textTop + y, conditionsWidth, height);
    final words = [
      if (short) ...[
        greetingAt((line - greetingHeight - conditionsHeight) / 2),
        conditionsAt(
          (line + greetingHeight - conditionsHeight) / 2,
          conditionsHeight,
        ),
      ] else if (wide) ...[
        greetingAt((line - greetingHeight) / 2),
        conditionsAt(line + 2, conditionsHeight),
      ] else ...[
        conditionsAt(0, _row),
        greetingAt(_row + 6),
      ],
      Rect.fromLTWH(
        size.width - gutters.right + 4 - (_controls - RidgeSpace.l),
        top,
        _controls - RidgeSpace.l,
        _TodayHeaderDelegate._bar,
      ),
    ];

    // Only as wide as the space left of the buttons.
    Widget besideControls(double height, Widget child) => Container(
      height: height,
      // Not a width: the header stretches whatever it is given.
      padding: EdgeInsets.only(right: width - math.min(room, beside)),
      alignment: Alignment.centerLeft,
      child: child,
    );

    return SliverPersistentHeader(
      pinned: true,
      delegate: _TodayHeaderDelegate(
        now: now,
        kind: kind,
        campusLight: campusLight,
        sky: sky,
        colors: context.rc,
        top: top,
        gutters: gutters,
        words: words,
        // Whole pixels, or the sky shows through as a line under the hills.
        sceneHeight:
            (_sceneHeight(top + foot, size, window: context.window) * pixels)
                .ceilToDouble() /
            pixels,
        // A greeting on two lines has pushed the page down far enough.
        tail: name == null || wide || short ? 0 : 8,
        initial: name?.characters.first.toUpperCase(),
        bell: bell,
        onSafety: onSafety,
        onProfile: onProfile,
        reduced: context.reduceMotion,
        greeting: short
            ? besideControls(
                line,
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: greetingHeight, child: greeting),
                    SizedBox(height: conditionsHeight, child: conditions),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: wide
                    ? [
                        besideControls(line, greeting),
                        const SizedBox(height: 2),
                        SizedBox(height: conditionsHeight, child: conditions),
                      ]
                    : [
                        besideControls(_row, conditions),
                        const SizedBox(height: 6),
                        SizedBox(height: greetingHeight, child: greeting),
                      ],
              ),
      ),
    );
  }

  /// The shortest sky in which the whole mountain stands clear of the text.
  ///
  /// The mountain grows with the width of the screen and stops growing on
  /// short headers, so whichever of the two needs less room decides.
  static double _sceneHeight(
    double foot,
    Size size, {
    required RidgeWindow window,
  }) {
    // No hero here: enough for the mountain's outline, then the page.
    if (window.short) return foot + (window.compact ? 72 : 48);

    final byWidth = (foot + 10 + size.width * .223) / .865;
    final byHeight = (foot + 36) / .58;
    // A tall tablet has room to spare, and the mountain is the best use of it.
    final spare = window.compact ? 0.0 : size.height * .3;
    return math
        .max(math.min(byWidth, byHeight), spare)
        .clamp(foot + 60, math.max(foot + 60, size.height * .62));
  }
}

/// The date and what it feels like outside, in one line.
class _Conditions extends StatelessWidget {
  const _Conditions({
    required this.date,
    required this.spoken,
    required this.weather,
    required this.color,
  });

  final String date;

  /// [date] written out.
  final String spoken;
  final CampusWeatherController? weather;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      date,
      semanticsLabel: spoken,
      maxLines: 1,
      style: context.type.label.copyWith(color: color),
    );
    final weather = this.weather;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.35,
      // On the narrowest screens it gives way a little, and stays whole.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (weather != null)
              ListenableBuilder(
                listenable: weather,
                builder: (context, _) {
                  final reading = weather.reading == null && !weather.failed
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: CampusWeather(
                            controller: weather,
                            color: color,
                          ),
                        );
                  return context.reduceMotion
                      ? reading
                      : RidgeResize(
                          curve: RidgeMotion.enter,
                          alignment: Alignment.centerLeft,
                          child: reading,
                        );
                },
              ),
            label,
          ],
        ),
      ),
    );
  }
}

class _TodayHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _TodayHeaderDelegate({
    required this.now,
    required this.kind,
    required this.campusLight,
    required this.sky,
    required this.colors,
    required this.top,
    required this.gutters,
    required this.words,
    required this.sceneHeight,
    required this.tail,
    required this.greeting,
    required this.initial,
    required this.bell,
    required this.onSafety,
    required this.onProfile,
    required this.reduced,
  });

  static const _bar = 56.0;

  final DateTime now;
  final CampusWeatherKind? kind;
  final bool campusLight;
  final CampusSky sky;
  final RidgeColors colors;
  final double top;
  final EdgeInsets gutters;
  final List<Rect> words;
  final double sceneHeight;

  /// How much of the strip in the page's own colour, where the scene ends, the
  /// page takes for itself.
  final double tail;

  /// Built once per minute. Scrolling only moves and fades it.
  final Widget greeting;
  final String? initial;
  final Widget Function(Color color) bell;
  final VoidCallback onSafety;
  final VoidCallback onProfile;
  final bool reduced;

  @override
  double get minExtent => top + _bar;

  @override
  double get maxExtent => math.max(minExtent, sceneHeight - tail);

  @override
  OverScrollHeaderStretchConfiguration? get stretchConfiguration =>
      OverScrollHeaderStretchConfiguration();

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) =>
      LayoutBuilder(
        builder: (context, box) => _scene(
          context,
          shrink,
          math.max(0, box.maxHeight - maxExtent).toDouble(),
        ),
      );

  Widget _scene(BuildContext context, double shrink, double stretch) {
    final travel = math.max(1.0, maxExtent - minExtent);
    final fold = (shrink / travel).clamp(0.0, 1.0);
    // The sky stays until the mountain has nearly gone, then clears into the
    // page in one move.
    final closed = const Interval(.5, .92).transform(fold);
    final ink = Color.lerp(sky.text, colors.ink, closed)!;
    final light = ink.computeLuminance() > .5;
    final gone = const Interval(.08, .55).transform(fold);
    final bar = const Interval(.72, 1, curve: Curves.easeOut).transform(fold);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (light ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
          ),
      child: ColoredBox(
        color: colors.canvas,
        child: ClipRect(
          child: Stack(
            // Keyed, because the veil and the small title come and go while
            // scrolling. Without keys everything after them would be made anew,
            // and arrive once more.
            children: [
              // The foot of the mountain stays on the edge of the page, so the
              // two never come apart while scrolling.
              Positioned(
                key: const ValueKey('scene'),
                left: 0,
                right: 0,
                top: stretch - shrink,
                height: sceneHeight,
                child: TickerMode(
                  enabled: closed < 1,
                  // Nothing of it is seen through a closed veil.
                  child: Visibility.maintain(
                    visible: closed < 1,
                    child: CampusLandscape(
                      date: now,
                      weather: kind,
                      height: sceneHeight,
                      campusLight: campusLight,
                      parallax: shrink.clamp(0, 200),
                      stretch: stretch,
                      pull: stretch.clamp(0, 100),
                      words: words,
                      child: const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
              if (closed > 0)
                Positioned.fill(
                  key: const ValueKey('veil'),
                  child: ColoredBox(
                    color: colors.canvas.withValues(alpha: closed),
                  ),
                ),
              Positioned(
                key: const ValueKey('greeting'),
                left: gutters.left,
                right: gutters.right,
                top: top + 6 + stretch - (reduced ? shrink : shrink * .7),
                child: IgnorePointer(
                  ignoring: gone > .5,
                  child: Opacity(
                    opacity: 1 - gone,
                    child: RidgeEntrance(child: greeting),
                  ),
                ),
              ),
              if (bar > 0)
                Positioned(
                  key: const ValueKey('title'),
                  left: gutters.left,
                  top: top,
                  height: _bar,
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: bar,
                      child: Transform.translate(
                        offset: Offset(0, reduced ? 0 : 10 * (1 - bar)),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          // The size every tab title folds down to.
                          child: Transform.scale(
                            scale: .66,
                            alignment: Alignment.centerLeft,
                            child: Text('Home', style: context.type.title),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                key: const ValueKey('actions'),
                right: gutters.right - 4,
                top: top + stretch,
                height: _bar,
                child: Row(
                  children: [
                    bell(ink),
                    const SizedBox(width: RidgeSpace.s),
                    RidgeRoundButton(
                      icon: PhosphorIconsRegular.shieldCheck,
                      label: 'Campus Protection',
                      glass: true,
                      color: ink,
                      onTap: onSafety,
                    ),
                    const SizedBox(width: RidgeSpace.s),
                    _You(initial: initial, onTap: onProfile),
                  ],
                ),
              ),
              Positioned(
                key: const ValueKey('line'),
                left: 0,
                right: 0,
                bottom: 0,
                height: 1,
                child: ColoredBox(
                  color: Color.lerp(
                    colors.canvas,
                    colors.line,
                    const Interval(.9, 1).transform(fold),
                  )!,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_TodayHeaderDelegate old) =>
      old.now != now ||
      old.kind != kind ||
      old.campusLight != campusLight ||
      old.sky != sky ||
      old.colors != colors ||
      old.top != top ||
      old.gutters != gutters ||
      old.sceneHeight != sceneHeight ||
      old.tail != tail ||
      !listEquals(old.words, words) ||
      old.initial != initial ||
      old.reduced != reduced ||
      !identical(old.greeting, greeting);
}

/// The student's own page. It opens out of this circle.
class _You extends StatelessWidget {
  const _You({required this.initial, required this.onTap});

  final String? initial;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return ZoomSource(
      tag: 'ridge-profile',
      borderRadius: 22,
      child: MergeSemantics(
        child: Tooltip(
          message: 'You',
          child: RidgePress(
            label: 'You',
            onTap: onTap,
            depth: .92,
            focusRadius: 22,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.primary,
                border: Border.all(
                  color: Colors.white.withValues(alpha: .4),
                  width: 1.5,
                ),
              ),
              child: SizedBox.square(
                dimension: 44,
                child: Center(
                  child: initial == null
                      ? Icon(
                          PhosphorIconsFill.user,
                          size: 20,
                          color: c.onPrimary,
                        )
                      : MediaQuery.withNoTextScaling(
                          child: Text(
                            initial!,
                            style: context.type.lead.copyWith(
                              color: c.onPrimary,
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
