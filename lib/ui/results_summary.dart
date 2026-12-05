import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/portal/student_models.dart';
import '../theme/ridge_theme.dart';
import 'ridge_components.dart';

String resultBand(double grade) => grade >= 75
    ? 'First'
    : grade >= 70
    ? 'Upper second'
    : grade >= 60
    ? 'Lower second'
    : grade >= 50
    ? 'Third'
    : 'Fail';

double? numericGrade(String grade) =>
    double.tryParse(grade.replaceAll('%', '').trim());

class ResultsSummary extends StatelessWidget {
  const ResultsSummary({super.key, required this.results});

  final List<CourseResult> results;

  @override
  Widget build(BuildContext context) {
    final grades = results
        .map((r) => numericGrade(r.finalGrade))
        .whereType<double>()
        .toList();
    if (grades.isEmpty) return const SizedBox.shrink();

    final average = grades.reduce((a, b) => a + b) / grades.length;
    final c = context.rc;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: RidgeEntrance(
        child: ResultsAverageCard(
          label: 'Average so far',
          value: '${average.round()}',
          qualifier: '${resultBand(average)} average',
          caption:
              '${grades.length} of ${results.length} courses released · unweighted',
          indicators: [
            for (final result in results)
              numericGrade(result.finalGrade) == null
                  ? c.onPrimary.withValues(alpha: .2)
                  : c.course(result.code),
          ],
        ),
      ),
    );
  }
}

class ResultsAverageCard extends StatelessWidget {
  const ResultsAverageCard({
    super.key,
    required this.label,
    required this.value,
    required this.caption,
    this.qualifier,
    this.indicators = const [],
    this.valueSize = 72,
  });

  final String label;
  final String value;
  final String caption;
  final String? qualifier;
  final List<Color> indicators;
  final double valueSize;

  @override
  Widget build(BuildContext context) {
    final colors = context.rc;
    final secondaryInk = colors.onPrimary.withValues(alpha: .75);
    return RidgeCard(
      color: colors.primary,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: secondaryInk)),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 14,
            children: [
              Text(
                value,
                style: RidgeType.display(valueSize, color: colors.onPrimary),
              ),
              if (qualifier != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(
                    qualifier!,
                    style: TextStyle(color: colors.onPrimary, fontSize: 14),
                  ),
                ),
            ],
          ),
          if (indicators.isNotEmpty) ...[
            const SizedBox(height: 16),
            ExcludeSemantics(
              child: Row(
                children: [
                  for (final color in indicators)
                    Expanded(
                      child: Container(
                        height: 6,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          color: color,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(caption, style: TextStyle(fontSize: 12, color: secondaryInk)),
        ],
      ),
    );
  }
}

class GradeRing extends StatelessWidget {
  const GradeRing({super.key, required this.result});

  final CourseResult result;

  @override
  Widget build(BuildContext context) {
    final grade = numericGrade(result.finalGrade);
    return PercentageRing(
      percentage: grade,
      label: grade == null ? '–' : '${grade.round()}',
      color: context.rc.course(result.code),
    );
  }
}

class PercentageRing extends StatelessWidget {
  const PercentageRing({
    super.key,
    required this.percentage,
    required this.label,
    required this.color,
    this.size = 48,
  });

  final double? percentage;
  final String label;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: (percentage ?? 0) / 100),
    duration: context.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 650),
    curve: RidgeMotion.enter,
    builder: (context, value, _) => SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(
          value,
          color,
          context.rc.line,
          percentage == null,
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: RidgeType.display(17)),
          ),
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.value, this.color, this.track, this.pending);

  final double value;
  final Color color;
  final Color track;
  final bool pending;

  @override
  void paint(Canvas c, Size size) {
    final rect = (Offset.zero & size).deflate(4);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = track;
    if (pending) {
      for (var i = 0; i < 20; i++) {
        c.drawArc(rect, i * math.pi / 10, .07, false, p);
      }
    } else {
      c.drawOval(rect, p);
      c.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * value.clamp(0, 1),
        false,
        p..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.value != value ||
      old.color != color ||
      old.track != track ||
      old.pending != pending;
}
