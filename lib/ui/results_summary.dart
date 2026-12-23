import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../data/portal/student_models.dart';
import '../data/study/uct_marks.dart';
import '../theme/ridge_theme.dart';
import 'ridge_components.dart';

/// The class of a course mark, in short. The edges and their official source
/// are in [UctClass].
String resultBand(double grade) => switch (UctClass.of(grade)) {
  UctClass.first => 'First',
  UctClass.upperSecond => 'Upper second',
  UctClass.lowerSecond => 'Lower second',
  UctClass.third => 'Third',
  UctClass.fail => 'Fail',
};

double? numericGrade(String grade) =>
    double.tryParse(grade.replaceAll('%', '').trim());

/// One year at a glance: a ring filled to the average, in the courses' colours.
///
/// The average counts numeric marks only and gives each course the same
/// weight, so it says so. UCT classifies courses, not this average, so the
/// class it would fall in stays small and is called a range. Nothing is drawn
/// without a numeric mark.
class ResultsSummary extends StatelessWidget {
  const ResultsSummary({super.key, required this.results});

  final List<CourseResult> results;

  /// Where the average falls, worded so that it does not read as a result.
  static String _range(double average) => switch (resultBand(average)) {
    'First' => 'First-class range',
    'Third' => 'Third-class range',
    'Fail' => 'Below a pass',
    final band => '$band range',
  };

  @override
  Widget build(BuildContext context) {
    final marks = [for (final r in results) ?numericGrade(r.finalGrade)];
    if (marks.isEmpty) return const SizedBox.shrink();

    final average = marks.reduce((a, b) => a + b) / marks.length;
    // Cut, not rounded: 74.96 must not read as 75 beside "Upper second".
    final shown = (average * 10).floorToDouble() / 10;
    final decimals = shown == shown.roundToDouble() ? 0 : 1;
    final pending = results.where((r) => r.finalGrade.isEmpty).length;
    final basis = marks.length == 1
        ? 'Of 1 mark'
        : 'Of ${marks.length} marks, all counted equally';
    final waiting = pending == 0 ? null : '$pending not released yet';

    return MergeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final beside = box.maxWidth / scale >= 300;
          final dial = MarkDial(
            results: results,
            size: beside ? 150 : 172,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.2,
              child: RidgeCount(shown, size: 42, decimals: decimals),
            ),
          );
          final words = Column(
            crossAxisAlignment: beside
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              Text('Average', style: context.type.heading),
              const SizedBox(height: RidgeSpace.xs),
              for (final line in [basis, _range(average), ?waiting])
                Text(
                  line,
                  textAlign: beside ? TextAlign.start : TextAlign.center,
                  style: context.type.meta,
                ),
            ],
          );
          return beside
              ? Row(
                  children: [
                    dial,
                    const SizedBox(width: RidgeSpace.xl),
                    Expanded(child: words),
                  ],
                )
              : Column(
                  children: [
                    dial,
                    const SizedBox(height: RidgeSpace.l),
                    SizedBox(width: double.infinity, child: words),
                  ],
                );
        },
      ),
    );
  }
}

/// A ring filled as far as the average. Every mark is a stretch of it in the
/// course's pigment, as long as what it adds to the average, so the coloured
/// part always ends at the number in the middle. It fills once, clockwise from
/// the top, and then stays still.
class MarkDial extends StatelessWidget {
  const MarkDial({
    super.key,
    required this.results,
    required this.child,
    this.size = 150,
  });

  final List<CourseResult> results;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final parts = [
      for (final result in results)
        if (numericGrade(result.finalGrade) case final mark?)
          (mark: mark.clamp(0, 100).toDouble(), color: c.course(result.code)),
    ];
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          key: ValueKey(Object.hashAll(results)),
          tween: Tween(begin: 0, end: 1),
          duration: context.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 1200),
          builder: (context, t, child) => CustomPaint(
            painter: _DialPainter(t, parts, context.isNight ? c.line : c.sunk),
            child: child,
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}

typedef _Part = ({double mark, Color color});

class _DialPainter extends CustomPainter {
  const _DialPainter(this.t, this.parts, this.track);

  final double t;
  final List<_Part> parts;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * .085;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final radius = rect.width / 2;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawCircle(rect.center, radius, pen);

    final sum = parts.fold(0.0, (sum, part) => sum + part.mark);
    if (sum <= 0) return;
    // The two round ends belong to the filled part, so they come off its
    // length: the ring must not look fuller than the average is.
    final cap = stroke / 2 / radius;
    const top = -math.pi / 2;
    final filled = math.max(
      math.pi * 2 * sum / (parts.length * 100) - cap * 2,
      0.0,
    );
    final reached = filled * RidgeMotion.enter.transform(t);
    if (reached <= 0) return;

    void end(double angle, Color color) => canvas.drawCircle(
      rect.center + Offset.fromDirection(angle, radius),
      stroke / 2,
      Paint()..color = color,
    );

    final gap = 2.5 / radius;
    final begin = top + cap;
    var from = 0.0;
    final shown = parts.where((part) => part.mark > 0).toList();
    end(begin, shown.first.color);
    for (final (index, part) in shown.indexed) {
      final to = from + filled * part.mark / sum;
      final last = index == shown.length - 1;
      final until = math.min(reached, last ? to : to - gap);
      if (until > from) {
        canvas.drawArc(
          rect,
          begin + from,
          until - from,
          false,
          pen..color = part.color,
        );
      }
      if (reached <= to || last) {
        end(begin + math.max(until, from), part.color);
        break;
      }
      from = to;
    }
  }

  @override
  bool shouldRepaint(covariant _DialPainter old) =>
      old.t != t || old.track != track || !listEquals(old.parts, parts);
}
