import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../landscape/ridge_line.dart';
import 'ridge_press.dart';

/// A painted cover for a course, route or book: layers of cut paper in one
/// pigment, showing a stretch of the ridge that is always the same for [seed].
///
/// Compose the whole face. Anchor something at the top and something at the
/// bottom; do not stack text in one corner.
class RidgeCover extends StatelessWidget {
  const RidgeCover({
    super.key,
    required this.paint,
    required this.seed,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(RidgeSpace.l),
    this.radius = RidgeRadius.card,
    this.semanticLabel,
  });

  final RidgePaint paint;
  final String seed;
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final double radius;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final shape = ridgeShape(radius);
    final face = DefaultTextStyle.merge(
      style: TextStyle(color: paint.onSolid),
      child: IconTheme.merge(
        data: IconThemeData(color: paint.onSolid),
        child: RepaintBoundary(
          child: ClipPath(
            clipper: ShapeBorderClipper(shape: shape),
            child: CustomPaint(
              painter: RidgeCutPaper(paint.solid, RidgeCover.cropFor(seed)),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
    if (onTap == null && onLongPress == null) return face;
    return RidgePress(
      onTap: onTap,
      onLongPress: onLongPress,
      label: semanticLabel,
      focusRadius: radius,
      child: face,
    );
  }

  /// 0 to 1 across the ridge.
  static double cropFor(String seed) =>
      (seed.codeUnits.fold(7, (h, c) => (h * 33 + c) & 0x7fffffff) % 97) / 96;
}

/// The layers behind a [RidgeCover] and a painted page header.
class RidgeCutPaper extends CustomPainter {
  const RidgeCutPaper(this.color, this.crop);

  final Color color;
  final double crop;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    void layer(double shade, double span, double top, double shift) {
      final width = size.width * span;
      final x = -(width - size.width) * ((crop + shift) % 1);
      final height = size.height * .62;
      final path = mountainContour()
        ..lineTo(410, 220)
        ..lineTo(-10, 220)
        ..close();
      canvas
        ..save()
        ..translate(x, size.height * top)
        ..scale(width / 400, height / 100)
        ..drawPath(
          path,
          Paint()..color = Color.lerp(color, Colors.black, shade)!,
        )
        ..restore();
    }

    layer(.08, 1.7, .30, .37);
    layer(.17, 2.1, .52, 0);
  }

  @override
  bool shouldRepaint(covariant RidgeCutPaper old) =>
      old.color != color || old.crop != crop;
}
