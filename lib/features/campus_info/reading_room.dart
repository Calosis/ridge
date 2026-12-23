import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals, visibleForTesting;
import 'package:flutter/rendering.dart'
    show OverScrollHeaderStretchConfiguration;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/landscape/library_scene.dart';
import '../../ui/landscape/scene_light.dart';
import '../../ui/ridge_components.dart';
import '../amathuba/course_labels.dart';
import '../amathuba/known_courses.dart';

/// Inside the reading room of the Libraries tile: the answer stands on its
/// wall, the real sky in its windows, and the lamps are lit while a library is
/// open. It slides under the bar with the page.
class ReadingRoomHeader extends StatelessWidget {
  const ReadingRoomHeader({
    super.key,
    required this.name,
    required this.title,
    required this.detail,
    required this.open,
  });

  /// What the page is called.
  final String name;

  /// The answer, such as "Open until 22:00", and the line under it.
  final String title;
  final String detail;
  final bool open;

  static const _bar = 56.0;

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final light = SceneLight.at(
      now,
      Theme.of(context).brightness,
      weather: RidgeSkyScope.maybeOf(context)?.weather,
    );
    final own = {
      for (final course in {
        ...?KnownCourses.instance.all?.map(courseSeed),
      }.take(6))
        context.rc.coursePaint(course).solid,
    };
    final room = ReadingRoomPainter(light, [
      ...own,
      if (own.length < 3) ...context.rc.solids,
    ], open: open);
    final gutters = ridgeGutters(context);
    final width = math.max(
      0.0,
      MediaQuery.sizeOf(context).width - gutters.horizontal,
    );
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35);
    final short = context.window.short;
    double height(String text, TextStyle style, {int lines = 1}) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: lines,
      )..layout(maxWidth: lines == 1 ? double.infinity : width);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final titleStyle = short ? context.type.heading : context.type.hero;
    final titleHeight = height(title, titleStyle);
    final detailHeight = height(detail, context.type.lead, lines: 3);
    return SliverPersistentHeader(
      pinned: true,
      delegate: _RoomDelegate(
        name: name,
        title: title,
        detail: detail,
        room: room,
        ink: inkOn(room.wallTop, context.rc),
        top: MediaQuery.paddingOf(context).top,
        gutters: gutters,
        scaler: scaler,
        titleStyle: titleStyle,
        titleHeight: titleHeight,
        foot: titleHeight + 4 + detailHeight + (short ? 12 : 18),
        // Closer than on the tile, and never in the way on a low window.
        scale: short ? 0 : (width / 275).clamp(1.2, 1.7),
        back: !RidgePane.isRoot(context),
      ),
    );
  }

  /// The ink of the page or its opposite, whichever reads better on [wall].
  /// For a few minutes at dawn and dusk neither does, and it is black or white.
  @visibleForTesting
  static Color inkOn(Color wall, RidgeColors colors) {
    double contrast(Color ink) {
      final x = ink.computeLuminance() + .05, y = wall.computeLuminance() + .05;
      return x > y ? x / y : y / x;
    }

    Color best(List<Color> inks) =>
        inks.reduce((a, b) => contrast(a) >= contrast(b) ? a : b);
    final own = best([colors.ink, colors.onPrimary]);
    return contrast(own) >= 4.5 ? own : best([Colors.black, Colors.white]);
  }
}

class _RoomDelegate extends SliverPersistentHeaderDelegate {
  const _RoomDelegate({
    required this.name,
    required this.title,
    required this.detail,
    required this.room,
    required this.ink,
    required this.top,
    required this.gutters,
    required this.scaler,
    required this.titleStyle,
    required this.titleHeight,
    required this.foot,
    required this.scale,
    required this.back,
  });

  final String name, title, detail;
  final ReadingRoomPainter room;
  final Color ink;
  final double top;
  final EdgeInsets gutters;
  final TextScaler scaler;
  final TextStyle titleStyle;
  final double titleHeight;

  /// The words with the wall around them, under the bar.
  final double foot;
  final double scale;
  final bool back;

  double get _room => ReadingRoomPainter.height * scale;

  @override
  double get minExtent => top + ReadingRoomHeader._bar;

  @override
  double get maxExtent => minExtent + foot + _room;

  @override
  OverScrollHeaderStretchConfiguration get stretchConfiguration =>
      OverScrollHeaderStretchConfiguration();

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) {
    final wall = room.wallTop;
    // The words leave before the bar reaches them.
    final words = 1 - (shrink / (foot * .7)).clamp(0.0, 1.0);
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
        color: wall,
        child: ClipRect(
          child: Stack(
            children: [
              if (scale > 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: _room,
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _RoomCloser(room, scale)),
                  ),
                ),
              Positioned(
                left: gutters.left,
                right: gutters.right,
                top: minExtent - shrink,
                child: Opacity(
                  opacity: words,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: SizedBox(
                          height: titleHeight,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              title,
                              textScaler: scaler,
                              style: titleStyle.copyWith(color: ink),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        detail,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        textScaler: scaler,
                        style: context.type.lead.copyWith(color: ink),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: minExtent,
                child: ColoredBox(
                  color: wall,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: top,
                      left: gutters.left - (back ? 4 : 0),
                      right: gutters.right,
                    ),
                    child: Row(
                      children: [
                        if (back) ...[
                          RidgeRoundButton(
                            icon: PhosphorIconsRegular.arrowLeft,
                            label: 'Back',
                            color: ink,
                            background: ink.withValues(alpha: .10),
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
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_RoomDelegate old) =>
      old.name != name ||
      old.title != title ||
      old.detail != detail ||
      old.ink != ink ||
      old.room.light != room.light ||
      old.room.open != room.open ||
      !listEquals(old.room.books, room.books) ||
      old.top != top ||
      old.gutters != gutters ||
      old.scaler != scaler ||
      old.titleStyle != titleStyle ||
      old.titleHeight != titleHeight ||
      old.foot != foot ||
      old.scale != scale ||
      old.back != back;
}

/// The room of the tile, seen from closer by.
class _RoomCloser extends CustomPainter {
  const _RoomCloser(this.room, this.scale);

  final ReadingRoomPainter room;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(scale);
    room.paint(canvas, size / scale);
  }

  @override
  bool shouldRepaint(_RoomCloser old) =>
      old.scale != scale || room.shouldRepaint(old.room);
}
