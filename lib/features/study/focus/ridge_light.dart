import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_landscape.dart';

/// The mountain in one pigment, with a light that crosses the ridge while the
/// time runs: from Devil's Peak to Lion's Head, and back during a break.
///
/// The mountain is painted once. Only the light is painted again, and only when
/// the time on the screen changes.
class RidgeLight extends StatelessWidget {
  const RidgeLight({
    super.key,
    required this.paint,
    required this.progress,
    this.resting = false,
    this.dimmed = false,
  });

  final RidgePaint paint;

  /// Through the current stretch, from 0 to 1.
  final double progress;
  final bool resting;

  /// While the time stands still.
  final bool dimmed;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(painter: _RidgePainter(paint.solid)),
        ),
        RepaintBoundary(
          child: CustomPaint(
            painter: _LightPainter(
              progress: resting ? 1 - progress : progress,
              trail: !resting,
              light: dimmed || resting
                  ? paint.onSolid.withValues(alpha: .75)
                  : context.rc.sun,
              glow: dimmed ? 0 : 1,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Where the ridge is on a canvas of [size]. It spans the width with a margin,
/// so that the light never leaves the screen.
Path _ridge(Size size) {
  final height = math.min(size.width * .3, size.height * .34);
  return mountainContour().transform(
    (Matrix4.translationValues(
      24,
      size.height * .74 - height,
      0,
    )..scaleByDouble((size.width - 48) / 400, height / 100, 1, 1)).storage,
  );
}

class _RidgePainter extends CustomPainter {
  const _RidgePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    Color shade(double by) => Color.lerp(color, Colors.black, by)!;
    canvas.drawRect(Offset.zero & size, Paint()..color = color);

    final ridge = _ridge(size), box = ridge.getBounds();
    final metric = ridge.computeMetrics().first;
    final first = metric.getTangentForOffset(0)!.position;
    final last = metric.getTangentForOffset(metric.length)!.position;
    final body = Path.from(ridge)
      ..lineTo(size.width + 4, last.dy + 10)
      ..lineTo(size.width + 4, size.height + 4)
      ..lineTo(-4, size.height + 4)
      ..lineTo(-4, first.dy + 10)
      ..close();
    canvas.drawPath(body, Paint()..color = shade(.14));

    // The slopes in front, cut from the same outline.
    void slope(double top, double span, double shift, double by) {
      final width = size.width * span;
      final path = mountainContour()
        ..lineTo(400, 400)
        ..lineTo(0, 400)
        ..close();
      canvas
        ..save()
        ..translate(-(width - size.width) * shift, top)
        ..scale(width / 400, box.height * .8 / 100)
        ..drawPath(path, Paint()..color = shade(by))
        ..restore();
    }

    slope(box.bottom - box.height * .12, 1.9, .82, .22);
    slope(box.bottom + box.height * .3, 2.4, .12, .31);
    canvas.drawRect(
      Rect.fromLTRB(0, box.bottom + box.height * 1.2, size.width, size.height),
      Paint()..color = shade(.31),
    );
  }

  @override
  bool shouldRepaint(covariant _RidgePainter old) => old.color != color;
}

class _LightPainter extends CustomPainter {
  const _LightPainter({
    required this.progress,
    required this.trail,
    required this.light,
    required this.glow,
  });

  final double progress;
  final bool trail;
  final Color light;
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final metric = _ridge(size).computeMetrics().first;
    final at = metric.length * progress.clamp(0, 1);
    final spot = metric.getTangentForOffset(at)!.position;

    if (glow > 0) {
      final reach = size.shortestSide * .3;
      canvas.drawCircle(
        spot,
        reach,
        // Added to the sky like real light. Mixed into it, it turns to mud.
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(
            spot,
            reach,
            [
              light.withValues(alpha: .42),
              light.withValues(alpha: .11),
              light.withValues(alpha: 0),
            ],
            const [0, .45, 1],
          ),
      );
    }
    if (trail) {
      canvas.drawPath(
        metric.extractPath(0, at),
        Paint()
          ..color = light.withValues(alpha: .85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.drawCircle(spot, 8, Paint()..color = light);
  }

  @override
  bool shouldRepaint(covariant _LightPainter old) =>
      old.progress != progress ||
      old.trail != trail ||
      old.light != light ||
      old.glow != glow;
}
