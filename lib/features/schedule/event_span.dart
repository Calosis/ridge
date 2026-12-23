import 'package:material_ui/material_ui.dart';

import '../../data/portal/student_models.dart' show clockTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// When something starts and ends, as the rail of a class card laid on its
/// side. The sun travels along it while the event is on. Takes campus times.
class EventSpan extends StatelessWidget {
  const EventSpan({
    super.key,
    required this.start,
    required this.end,
    required this.now,
    required this.paint,
  });

  final DateTime start;
  final DateTime? end;
  final DateTime now;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) {
    final end = this.end;
    final phase = ridgeClassPhase(start, end, now);
    final past = phase == RidgeClassPhase.past;
    final style = context.type
        .figure(34)
        .copyWith(color: past ? context.rc.ink2 : null);
    if (end == null || !end.isAfter(start)) {
      return Text(clockTime(start), style: style);
    }

    final progress = switch (phase) {
      RidgeClassPhase.upcoming => 0.0,
      RidgeClassPhase.past => 1.0,
      RidgeClassPhase.now =>
        now.difference(start).inSeconds / end.difference(start).inSeconds,
    };
    return Semantics(
      label: '${clockTime(start)} to ${clockTime(end)}',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          // Both times shrink together when large text needs the room.
          final scaler = MediaQuery.textScalerOf(context);
          double width(DateTime at) {
            final painter = TextPainter(
              text: TextSpan(text: clockTime(at), style: style),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
            )..layout();
            final width = painter.width;
            painter.dispose();
            return width;
          }

          final words = width(start) + width(end) + 2;
          final fit = ((box.maxWidth - 60) / words).clamp(.3, 1.0);
          Widget time(DateTime at) => Text(
            clockTime(at),
            maxLines: 1,
            softWrap: false,
            textScaler: TextScaler.linear(scaler.scale(34) / 34 * fit),
            style: style,
          );
          return Row(
            children: [
              time(start),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress),
                    duration: context.reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 900),
                    curve: RidgeMotion.enter,
                    builder: (context, t, _) => CustomPaint(
                      size: const Size(double.infinity, 22),
                      painter: _SpanPainter(
                        progress: t,
                        color: past ? context.rc.ink3 : paint.tone,
                        sun: phase == RidgeClassPhase.now
                            ? context.rc.sun
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
              time(end),
            ],
          );
        },
      ),
    );
  }
}

class _SpanPainter extends CustomPainter {
  const _SpanPainter({
    required this.progress,
    required this.color,
    required this.sun,
  });

  final double progress;
  final Color color;
  final Color? sun;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final x = size.width * progress.clamp(0, 1);
    final line = Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      line..color = color.withValues(alpha: .3),
    );
    if (progress > 0) {
      canvas.drawLine(Offset(0, y), Offset(x, y), line..color = color);
    }
    if (sun case final sun?) {
      final at = Offset(x.clamp(7, size.width - 7), y);
      canvas
        ..drawCircle(at, 11, Paint()..color = sun.withValues(alpha: .28))
        ..drawCircle(at, 6.5, Paint()..color = sun);
    }
  }

  @override
  bool shouldRepaint(covariant _SpanPainter old) =>
      old.progress != progress || old.color != color || old.sun != sun;
}
