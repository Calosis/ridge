import 'dart:math' as math;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../../../core/campus_clock.dart';
import '../../../data/campus/subjects.dart';
import '../../../data/portal/student_models.dart' show uctTime;
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/scene_light.dart';
import '../../../ui/landscape/work/work_desk.dart';

export '../../../ui/landscape/work/work_desk.dart' show WorkSheet;

/// The desk with a piece of work on it, in the pigment of its course and in the
/// light of the hour at which it is due. It fills the box it gets.
///
/// While somebody looks and Amathuba says that it has the work, the sheet goes
/// into the tray, once. For a screen reader it is decoration.
class WorkPicture extends StatefulWidget {
  const WorkPicture({
    super.key,
    this.course,
    required this.sheet,
    this.at,
    this.scale = 1,
    this.calm = Size.zero,
    this.clear = 0,
    this.framed = true,
  });

  /// "CSC2002S", or whatever `courseSeed` gives. Nobody's desk without it.
  final String? course;
  final WorkSheet sheet;

  /// The moment that the window shows. Now, without it.
  final DateTime? at;
  final double scale;

  /// The room of the words at the upper left, and how far down the wall has
  /// words all the way across.
  final Size calm;
  final double clear;

  /// Whether a picture of the course's subject stands on the desk.
  final bool framed;

  /// How high the desk itself is on something [width] wide, and how large
  /// everything on it is.
  static double scaleFor(double width) => (width / 392).clamp(.76, 1.5);
  static double deskFor(double width) => WorkDeskPainter.desk * scaleFor(width);

  @override
  State<WorkPicture> createState() => _WorkPictureState();
}

class _WorkPictureState extends State<WorkPicture>
    with SingleTickerProviderStateMixin {
  late final _way = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
    value: 1,
  );

  @override
  void didUpdateWidget(WorkPicture old) {
    super.didUpdateWidget(old);
    if (widget.sheet == old.sheet) return;
    // Only from "not handed in" to "handed in", with somebody looking.
    if (old.sheet == WorkSheet.open &&
        widget.sheet == WorkSheet.given &&
        old.course == widget.course &&
        !context.reduceMotion) {
      _way.forward(from: 0).whenComplete(() {
        if (mounted) HapticFeedback.lightImpact();
      });
    } else {
      _way.value = 1;
    }
  }

  @override
  void dispose() {
    _way.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final course = widget.course;
    final subject = course == null ? null : Subject.of(course);
    final time = switch (widget.at) {
      final at? => uctTime(at),
      null => ClockScope.now(context),
    };
    final paint = course == null
        ? context.rc.paint(RidgeHue.kelp)
        : context.rc.coursePaint(course);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _way,
          builder: (context, _) => CustomPaint(
            size: Size.infinite,
            painter: WorkDeskPainter(
              wall: paint.solid,
              // The same minute of an hour looks the same.
              outdoors: SceneLight.at(
                DateTime.utc(time.year, time.month, time.day, time.hour, 30),
                Theme.of(context).brightness,
              ),
              dark: context.isNight,
              sheet: widget.sheet,
              given: _way.value,
              scale: widget.scale,
              calm: widget.calm,
              clear: widget.clear,
              frame: !widget.framed || subject == null
                  ? null
                  : (subject: subject, variant: subject.variantOf(course!)),
            ),
          ),
        ),
      ),
    );
  }
}

/// How large [text] is at most [width] wide.
Size measureWords(
  BuildContext context,
  InlineSpan text, {
  required double width,
  TextScaler? scaler,
  int? maxLines,
}) {
  final painter = TextPainter(
    text: text,
    textDirection: Directionality.of(context),
    textScaler: scaler ?? MediaQuery.textScalerOf(context),
    maxLines: maxLines,
  )..layout(maxWidth: math.max(0, width));
  final size = painter.size;
  painter.dispose();
  return size;
}
