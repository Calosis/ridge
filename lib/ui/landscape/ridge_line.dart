import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';

Path mountainContour() => Path()
  ..moveTo(-10, 91)
  ..cubicTo(20, 84, 48, 79, 68, 66)
  ..cubicTo(82, 56, 91, 43, 100, 31)
  ..lineTo(108, 25)
  ..lineTo(112, 17)
  ..quadraticBezierTo(114, 16, 116, 11)
  ..quadraticBezierTo(117, 10, 119, 15)
  ..lineTo(122, 21)
  ..lineTo(126, 24)
  ..lineTo(130, 34)
  ..cubicTo(138, 44, 146, 49, 158, 52)
  ..cubicTo(170, 56, 183, 47, 194, 39)
  ..lineTo(207, 30)
  ..quadraticBezierTo(211, 26, 219, 26)
  ..cubicTo(234, 25, 239, 23, 251, 24)
  ..cubicTo(267, 24, 276, 22, 290, 23)
  ..cubicTo(301, 23, 308, 24, 317, 24)
  ..quadraticBezierTo(324, 24, 327, 29)
  ..lineTo(332, 41)
  ..lineTo(337, 45)
  ..lineTo(341, 53)
  ..cubicTo(348, 58, 355, 61, 364, 65)
  ..cubicTo(380, 73, 394, 76, 410, 79);

class RidgeLine extends StatelessWidget {
  const RidgeLine({super.key, this.color, this.progress = 1, this.start = 0});

  final Color? color;
  final double progress;
  final double start;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _RidgeLinePainter(color ?? context.rc.ink3, progress, start),
  );
}

class _RidgeLinePainter extends CustomPainter {
  const _RidgeLinePainter(this.color, this.progress, this.start);

  final Color color;
  final double progress;
  final double start;

  @override
  void paint(Canvas c, Size size) {
    final path = mountainContour().transform(
      Matrix4.diagonal3Values(size.width / 400, size.height / 100, 1).storage,
    );
    for (final metric in path.computeMetrics()) {
      c.drawPath(
        metric.extractPath(
          metric.length * start.clamp(0, 1),
          metric.length * progress.clamp(0, 1),
        ),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RidgeLinePainter old) =>
      old.color != color || old.progress != progress || old.start != start;
}
