import 'dart:math' as math;

import 'package:flutter/rendering.dart'
    show OverScrollHeaderStretchConfiguration;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/landscape/landscape_look.dart';
import '../../ui/landscape/posters/date_posters.dart' show ExamHallPainter;
import '../../ui/landscape/posters/poster_painter.dart';
import '../../ui/landscape/scene_light.dart';
import '../../ui/landscape/year/year_ground.dart';
import '../../ui/ridge_components.dart';

/// Something that stands in front of the mountain in place of the ground of the
/// season, [air] above the horizon and lower. The sun and the stars keep clear of
/// what it `covers`, from the horizon at 0 and in its own units.
typedef HeaderStage = ({
  double air,
  Rect Function(double width) covers,
  Widget Function(SceneLight light, double scale, double land) build,
});

/// Where the year is at this minute: the campus or the Cape in its season,
/// under the real sky, and in the sky how long it is until the next big date.
/// While exams are written it is the exam hall, with the words on its wall.
class YearHeader extends StatelessWidget {
  const YearHeader({
    super.key,
    required this.name,
    required this.place,
    this.exams = false,
    this.count = '',
    this.unit = '',
    this.words = '',
    this.detail = '',
    this.stage,
  });

  /// What the page is called.
  final String name;
  final YearPlace place;
  final bool exams;

  /// "45", "days", "until lectures start", "Monday 8 February". Without a
  /// [count] the words stand alone.
  final String count, unit, words, detail;
  final HeaderStage? stage;

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final scope = RidgeSkyScope.maybeOf(context);
    final brightness = Theme.of(context).brightness;
    final free = scope?.campusLight ?? true;
    final sky = (free ? CampusSky.at(now) : CampusSky.brand)
        .forAppearance(brightness)
        .forWeather(scope?.weather);
    final hour = free ? now : DateTime.utc(now.year, now.month, now.day, 13);
    final gutters = ridgeGutters(context);
    final size = MediaQuery.sizeOf(context);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35);
    final short = context.window.short;
    Size measure(InlineSpan text) {
      final painter = TextPainter(
        text: text,
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout(maxWidth: math.max(0, size.width - gutters.horizontal));
      final measured = painter.size;
      painter.dispose();
      return measured;
    }

    final ink = exams
        ? PosterPainter.ink(
            Poster(PosterKind.exam, at: now),
            dark: context.isNight,
          )
        : sky.text;
    final type = context.type;
    TextSpan span(String text, TextStyle style) => TextSpan(
      text: text,
      style: style.copyWith(color: ink),
    );
    final lines = [
      if (count.isNotEmpty)
        TextSpan(
          children: [
            span(count, type.figure(short ? 46 : 72)),
            // On its side a phone has more room beside than below.
            span(short ? ' $unit $words' : ' $unit', type.heading),
          ],
        ),
      if (words.isNotEmpty && !(short && count.isNotEmpty))
        span(words, count.isEmpty ? type.title : type.heading),
      if (detail.isNotEmpty)
        span(
          detail,
          stage == null ? type.lead : type.lead.copyWith(height: 1.9),
        ),
    ];
    return SliverPersistentHeader(
      pinned: true,
      delegate: _YearDelegate(
        name: name,
        place: place,
        now: now,
        exams: exams,
        ink: ink,
        light: SceneLight(sky, MountainLight.at(hour, scope?.weather).city),
        lines: lines,
        sizes: [for (final line in lines) measure(line)],
        colors: context.rc,
        top: MediaQuery.paddingOf(context).top,
        width: size.width,
        gutters: gutters,
        scaler: scaler,
        short: short,
        still: context.reduceMotion,
        back: !RidgePane.isRoot(context),
        stage: stage,
      ),
    );
  }
}

class _YearDelegate extends SliverPersistentHeaderDelegate {
  _YearDelegate({
    required this.name,
    required this.place,
    required this.now,
    required this.exams,
    required this.ink,
    required this.light,
    required this.lines,
    required this.sizes,
    required this.colors,
    required this.top,
    required this.width,
    required this.gutters,
    required this.scaler,
    required this.short,
    required this.still,
    required this.back,
    required this.stage,
  });

  static const _bar = 56.0;

  final String name;
  final YearPlace place;
  final DateTime now;
  final bool exams;
  final Color ink;
  final SceneLight light;
  final List<TextSpan> lines;
  final List<Size> sizes;
  final RidgeColors colors;
  final double top, width;
  final EdgeInsets gutters;
  final TextScaler scaler;
  final bool short, still, back;
  final HeaderStage? stage;

  double get _words => sizes.fold(0, (sum, size) => sum + size.height);

  /// How large the things on the ground are, and how much ground there is.
  double get _scale => short ? 1.05 : (width / 262).clamp(1.3, 1.7);
  double get _land => short ? 46 : 58 * _scale;

  /// The mountain between the words and the ground.
  double get _air => switch (stage) {
    null => short ? 42 : 76,
    // On its side a phone has room for it beside the words, not under them.
    final stage when short => width > 600 ? 56 : stage.air * .66,
    final stage => stage.air,
  };

  double get _horizon => maxExtent - _land;

  @override
  double get minExtent => top + _bar;

  @override
  double get maxExtent => minExtent + _words + _air + _land;

  @override
  OverScrollHeaderStretchConfiguration get stretchConfiguration =>
      OverScrollHeaderStretchConfiguration();

  late final _view = LandscapeView(
    // Beside what stands there, and not behind it.
    center: stage == null ? .5 : .55,
    zoom: .80,
    wide: WideFraming(
      center: .5,
      anchor: stage == null ? .74 : .46,
      zoom: .82,
      reach: _reach,
      sink: 0,
    ),
  );

  /// How high the mountain may be on a wide screen. The long first line of a
  /// phone on its side runs over it, not into it.
  double get _reach {
    if (!short || sizes.isEmpty) return .36;
    final under = stage == null
        ? _words - sizes.first.height + _air - 10
        : _air - 4;
    return math.min(.36, under / heightOver(_horizon));
  }

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) =>
      LayoutBuilder(
        builder: (context, box) {
          final stretch = math.max(0.0, box.maxHeight - maxExtent);
          final fold = (shrink / (maxExtent - minExtent)).clamp(0.0, 1.0);
          final closed = const Interval(.45, .95).transform(fold);
          final ink = Color.lerp(this.ink, colors.ink, closed)!;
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
                      top: stretch - shrink * (still ? 1 : .5),
                      height: maxExtent,
                      // Clouds needn't drift where nobody sees them.
                      child: Visibility(
                        visible: closed < 1,
                        maintainState: true,
                        child: exams
                            ? _hall(context, stretch)
                            : _outside(context, stretch),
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
                      right: gutters.right,
                      top: minExtent + stretch - shrink * (still ? 1 : .72),
                      child: Opacity(
                        opacity: 1 - const Interval(.1, .55).transform(fold),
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
                    Positioned(
                      left: gutters.left - (back ? 4 : 0),
                      right: gutters.right,
                      top: top,
                      height: _bar,
                      child: Row(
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
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );

  Widget _outside(BuildContext context, double stretch) {
    final high = heightOver(_horizon);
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
            weather: RidgeSkyScope.maybeOf(context)?.weather,
            campusLight: RidgeSkyScope.maybeOf(context)?.campusLight ?? true,
            stretch: stretch,
            pull: stretch.clamp(0, 100),
            view: _view,
            words: _rects,
            trees: false,
            child: const SizedBox.shrink(),
          ),
        ),
        Positioned.fill(
          child:
              stage?.build(light, _scale, _land) ??
              RepaintBoundary(
                child: CustomPaint(
                  painter: _Ground(place, light, _scale, _land),
                ),
              ),
        ),
      ],
    );
  }

  Widget _hall(BuildContext context, double stretch) => OverflowBox(
    alignment: Alignment.bottomCenter,
    maxHeight: maxExtent + stretch,
    minHeight: maxExtent + stretch,
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: ExamHallPainter(
          now: now,
          outdoors: light,
          dark: context.isNight,
          scale: _scale,
          clock: Offset(
            gutters.right + 34,
            minExtent + stretch + (short ? 24 : 44),
          ),
        ),
      ),
    ),
  );

  /// What stands in front of the sky. The sun and the stars keep clear of it.
  late final List<Rect> _rects = () {
    var y = minExtent;
    return [
      Rect.fromLTWH(gutters.left, top, 190, _bar),
      for (final size in sizes)
        // Beside a stage the sun has little room, and comes close to them.
        (Offset(gutters.left, (y += size.height) - size.height) & size).inflate(
          stage == null ? 0 : 7,
        ),
      if (stage?.covers(width / _scale) case final box?)
        Rect.fromLTRB(
          box.left * _scale,
          _horizon + box.top * _scale,
          box.right * _scale,
          _horizon,
        ),
    ];
  }();

  @override
  bool shouldRebuild(_YearDelegate old) => true;
}

/// The ground along the lower edge of the header.
class _Ground extends CustomPainter {
  const _Ground(this.place, this.light, this.scale, this.land);

  final YearPlace place;
  final SceneLight light;
  final double scale, land;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / scale;
    canvas
      ..translate(0, size.height - land)
      ..clipRect(Rect.fromLTRB(0, -size.height, size.width, land))
      ..scale(scale);
    YearGround.of(place, light).paint(
      canvas,
      w,
      land / scale,
      w > 400 ? w - 170 : w * (place.away ? .56 : .66),
    );
  }

  @override
  bool shouldRepaint(_Ground old) =>
      old.place != place ||
      old.light != light ||
      old.scale != scale ||
      old.land != land;
}
