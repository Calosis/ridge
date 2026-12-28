import 'dart:math' as math;

import 'package:flutter/rendering.dart'
    show OverScrollHeaderStretchConfiguration;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/campus_info/campus_words.dart' show dayName;
import '../../../data/exams/exam_day.dart';
import '../../../data/portal/student_models.dart' show clockTime;
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import 'exam_day_scene.dart';

/// The hall from edge to edge, with the hour of the exam on its wall. It folds
/// into the bar of the page.
class ExamDayHeader extends StatelessWidget {
  const ExamDayHeader({super.key, required this.day, required this.paper});

  final ExamDay day;
  final ExamPaper paper;

  @override
  Widget build(BuildContext context) {
    final gutters = ridgeGutters(context, max: RidgeSpace.maxWide);
    final size = MediaQuery.sizeOf(context);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    final short = context.window.short;
    // Over the mountain there is less room for words than on the wall.
    final flat = short || !paper.isInHall;
    final ink = ExamDayScene.ink(context, paper);
    final type = context.type;
    TextSpan span(String text, TextStyle style) => TextSpan(
      text: text,
      style: style.copyWith(color: ink),
    );
    final until = switch (paper.end) {
      final end? => 'to ${clockTime(end)}',
      null => null,
    };
    final date = dayName(day.day, day.now);
    final lines = [
      span(switch (day.daysAway) {
        0 => 'Today, $date',
        1 => 'Tomorrow, $date',
        _ => date,
      }, type.lead),
      TextSpan(
        children: [
          span(
            clockTime(paper.start),
            type.figure(
              short
                  ? 50
                  : flat
                  ? 64
                  : 76,
            ),
          ),
          if (flat && until != null) span('  $until', type.heading),
        ],
      ),
      if (until != null && !flat) span(until, type.heading),
    ];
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

    return SliverPersistentHeader(
      pinned: true,
      delegate: _HeaderDelegate(
        paper: paper,
        lines: lines,
        sizes: [for (final line in lines) measure(line)],
        ink: ink,
        colors: context.rc,
        top: MediaQuery.paddingOf(context).top,
        width: size.width,
        gutters: gutters,
        scaler: scaler,
        short: short,
        still: context.reduceMotion,
      ),
    );
  }
}

class _HeaderDelegate extends SliverPersistentHeaderDelegate {
  _HeaderDelegate({
    required this.paper,
    required this.lines,
    required this.sizes,
    required this.ink,
    required this.colors,
    required this.top,
    required this.width,
    required this.gutters,
    required this.scaler,
    required this.short,
    required this.still,
  });

  static const _bar = 56.0;

  final ExamPaper paper;
  final List<TextSpan> lines;
  final List<Size> sizes;
  final Color ink;
  final RidgeColors colors;
  final double top, width;
  final EdgeInsets gutters;
  final TextScaler scaler;
  final bool short, still;

  double get _scale => short ? .82 : ExamDayScene.scaleFor(width) * 1.06;

  double get _words => sizes.fold(0, (sum, size) => sum + size.height);

  /// What stands under the words: the desks, as the windows may be beside them,
  /// or the mountain with the hills at its foot.
  double get _under => paper.isInHall
      ? 98 * _scale
      : short
      ? 96
      : math.min(width, 440) * .21 + 60;

  @override
  double get minExtent => top + _bar;

  @override
  double get maxExtent => math.max(
    minExtent + _words + _under,
    minExtent + ExamDayScene.heightOf(_scale),
  );

  @override
  OverScrollHeaderStretchConfiguration get stretchConfiguration =>
      OverScrollHeaderStretchConfiguration();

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
                      top: -shrink * (still ? 1 : .5),
                      height: maxExtent,
                      // One picture, that comes nearer when it is pulled.
                      child: Transform.scale(
                        scale: 1 + stretch / maxExtent,
                        alignment: Alignment.topCenter,
                        child: ExamDayScene(
                          paper: paper,
                          ground: colors.canvas,
                          scale: _scale,
                          // Higher windows where there is wall for them.
                          arch: short ? 3.35 : 4.3,
                          calm: Size(
                            gutters.left +
                                sizes.fold(
                                  0.0,
                                  (wide, size) => math.max(wide, size.width),
                                ) +
                                RidgeSpace.m,
                            minExtent + _words,
                          ),
                        ),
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
                        child: MergeSemantics(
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
                      left: gutters.left - 4,
                      right: gutters.right,
                      top: top,
                      height: _bar,
                      child: Row(
                        children: [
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
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                'Exam day',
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

  @override
  bool shouldRebuild(_HeaderDelegate old) => true;
}
