import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../data/exams/exam_day.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/exam/exam_desk_painter.dart';
import '../../../ui/landscape/exam/exam_sky_painter.dart';
import '../../../ui/landscape/scene_light.dart';

/// The hall in which an exam is written, with the student's own desk, in the
/// light of the hour at which it begins. For any other room it is the mountain
/// at that hour.
///
/// Words stand at its upper left.
class ExamDayScene extends StatelessWidget {
  const ExamDayScene({
    super.key,
    required this.paper,
    required this.ground,
    this.scale = 1,
    this.calm = Size.zero,
    this.arch = 3.35,
  });

  final ExamPaper paper;

  /// What the picture stands on.
  final Color ground;
  final double scale;

  /// The room that the words need.
  final Size calm;

  /// See [ExamDeskPainter.arch].
  final double arch;

  /// The colour of words on it.
  static Color ink(BuildContext context, ExamPaper paper) => paper.isInHall
      ? ExamDeskPainter.ink(dark: context.isNight)
      : ExamSkyPainter.ink(paper.start, Theme.of(context).brightness);

  /// How high the hall is at [scale], from the floor to over the windows.
  static double heightOf(double scale) =>
      (ExamDeskPainter.windows + _horizon) * scale;

  /// How high the floor with its desks is.
  static double desksOf(double scale) => _horizon * scale;

  static const _horizon = 84.0;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: paper.isInHall
              ? ExamDeskPainter(
                  outdoors: SceneLight.at(paper.start, brightness),
                  dark: context.isNight,
                  seat: paper.info.seat ?? '',
                  scale: scale,
                  horizon: _horizon * scale,
                  calm: calm.width,
                  arch: arch,
                )
              : ExamSkyPainter(
                  time: paper.start,
                  brightness: brightness,
                  paper: ground,
                  words: Offset.zero & calm,
                ),
        ),
      ),
    );
  }

  /// How large the hall is painted on something [width] wide.
  static double scaleFor(double width) =>
      math.max(.8, math.min(width / 356, 1.6));
}
