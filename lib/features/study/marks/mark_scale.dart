import 'package:material_ui/material_ui.dart';

import '../../../data/study/mark_outlook.dart';
import '../../../data/study/uct_marks.dart';
import '../../../theme/ridge_theme.dart';

/// Where the course ends up, on a line from 0 to 100 that is cut at UCT's
/// classes. Painted is what is earned, tinted what is still open, and empty
/// what is gone. The marker glides to [mark].
class MarkScale extends StatelessWidget {
  const MarkScale({
    super.key,
    required this.outlook,
    required this.mark,
    required this.target,
    required this.paint,
  });

  final MarkOutlook outlook;
  final double mark;
  final int target;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: mark),
        duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
        curve: RidgeMotion.enter,
        builder: (context, mark, _) => CustomPaint(
          size: const Size(double.infinity, 26),
          painter: _ScalePainter(
            earned: outlook.earned,
            best: outlook.best,
            mark: mark,
            target: target,
            color: paint.tone,
            wash: paint.tone.withValues(alpha: context.isNight ? .34 : .26),
            empty: c.line,
            ink: c.ink,
            canvas: c.canvas,
          ),
        ),
      ),
    );
  }
}

class _ScalePainter extends CustomPainter {
  const _ScalePainter({
    required this.earned,
    required this.best,
    required this.mark,
    required this.target,
    required this.color,
    required this.wash,
    required this.empty,
    required this.ink,
    required this.canvas,
  });

  final double earned;
  final double best;
  final double mark;
  final int target;
  final Color color;
  final Color wash;
  final Color empty;
  final Color ink;
  final Color canvas;

  static const _bar = 10.0;

  @override
  void paint(Canvas c, Size size) {
    final y = size.height / 2;
    double x(double percent) => size.width * percent.clamp(0, 100) / 100;
    final edges = [0, ...uctTargets, 100];
    for (var i = 0; i < edges.length - 1; i++) {
      final left = x(edges[i].toDouble()) + (i == 0 ? 0 : 1.5);
      final right =
          x(edges[i + 1].toDouble()) - (i == edges.length - 2 ? 0 : 1.5);
      final part = RRect.fromLTRBAndCorners(
        left,
        y - _bar / 2,
        right,
        y + _bar / 2,
        topLeft: Radius.circular(i == 0 ? _bar / 2 : 2),
        bottomLeft: Radius.circular(i == 0 ? _bar / 2 : 2),
        topRight: Radius.circular(i == edges.length - 2 ? _bar / 2 : 2),
        bottomRight: Radius.circular(i == edges.length - 2 ? _bar / 2 : 2),
      );
      void fill(double from, double to, Color color) {
        if (to <= part.left || from >= part.right) return;
        c
          ..save()
          ..clipRect(Rect.fromLTRB(from, 0, to, size.height))
          ..drawRRect(part, Paint()..color = color)
          ..restore();
      }

      fill(0, x(earned), color);
      fill(x(earned), x(best), wash);
      fill(x(best), size.width, empty);
    }

    // The target is a gate above and below the line.
    final gate = Paint()
      ..color = ink
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final at = x(target.toDouble());
    c
      ..drawLine(Offset(at, 1), Offset(at, 5), gate)
      ..drawLine(
        Offset(at, size.height - 5),
        Offset(at, size.height - 1),
        gate,
      );

    final marker = Offset(x(mark).clamp(9, size.width - 9), y);
    c
      ..drawCircle(marker, 10, Paint()..color = canvas)
      ..drawCircle(marker, 8, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(covariant _ScalePainter old) =>
      old.mark != mark ||
      old.earned != earned ||
      old.best != best ||
      old.target != target ||
      old.color != color ||
      old.ink != ink;
}
