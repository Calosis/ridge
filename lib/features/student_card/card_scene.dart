import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';

/// The top of the card in sheets of cut paper: a painted sky, two ridges
/// further off, and the card's own paper with Table Mountain as its upper edge. The
/// student's photo, or their initial, hangs in the sky like the sun, clear of
/// the mountain.
///
/// While the small card grows into it, [open] runs from 0 to 1: the sky opens
/// from the top edge, and the disc goes from its place at the left to the sky.
class CardScene extends StatelessWidget {
  const CardScene({
    super.key,
    required this.paint,
    required this.seed,
    required this.height,
    required this.disc,
    this.open = 1,
    this.from = Rect.zero,
    this.onDisc,
    this.discLabel,
  });

  final RidgePaint paint;
  final String seed;

  /// From the top of the card to the foot of the mountain.
  final double height;
  final Widget disc;

  final double open;

  /// Where the disc is on the small card.
  final Rect from;
  final VoidCallback? onDisc;
  final String? discLabel;

  static double _discOf(double height) => height * .46;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return LayoutBuilder(
      builder: (context, box) {
        final height = this.height * open;
        final size = _discOf(this.height);
        final place = Rect.lerp(
          from,
          Rect.fromLTWH(
            // Over the saddle between the table and Lion's Head.
            box.maxWidth * .76 - size / 2,
            this.height * .1,
            size,
            size,
          ),
          // Not before the words beside it are gone.
          const Interval(.12, 1).transform(open),
        )!;
        return Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _SkyPainter(
                paint.solid,
                RidgeCover.cropFor(seed),
                height,
              ),
            ),
            IgnorePointer(
              child: CustomPaint(
                painter: _PaperPainter(
                  c.surface,
                  height,
                  night: context.isNight,
                ),
              ),
            ),
            Positioned.fromRect(
              rect: place,
              child: onDisc == null
                  ? disc
                  : RidgePress(
                      onTap: onDisc,
                      label: discLabel,
                      focusRadius: size / 2,
                      child: disc,
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Table Mountain across [width], [rise] high, standing on [foot]. Closed
/// along [bottom].
Path _mountain(
  double width, {
  required double foot,
  required double rise,
  required double bottom,
  double shift = 0,
}) {
  final path = mountainContour().transform(
    (Matrix4.translationValues(
      -shift,
      foot - rise,
      0,
    )..scaleByDouble(width / 400, rise / 100, 1, 1)).storage,
  );
  return path
    ..lineTo(width - shift + 10, bottom)
    ..lineTo(-shift - 10, bottom)
    ..close();
}

class _SkyPainter extends CustomPainter {
  const _SkyPainter(this.color, this.crop, this.height);

  final Color color;
  final double crop;
  final double height;

  @override
  void paint(Canvas canvas, Size size) {
    // Ends behind the paper, or its colour would show around the lower corners.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, height + 4),
      Paint()..color = color,
    );
    // Another stretch of the range for every student.
    void ridge(double shade, double span, double rise, double along) {
      final width = size.width * span;
      canvas.drawPath(
        _mountain(
          width,
          foot: height,
          rise: height * rise,
          bottom: height + 4,
          shift: (width - size.width) * ((crop + along) % 1),
        ),
        Paint()..color = Color.lerp(color, Colors.black, shade)!,
      );
    }

    // Both stay under the disc.
    ridge(.09, 1.7, .56, .37);
    ridge(.2, 2.3, .44, 0);
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.color != color || old.crop != crop || old.height != height;
}

class _PaperPainter extends CustomPainter {
  const _PaperPainter(this.color, this.height, {required this.night});

  final Color color;
  final double height;
  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    final paper = _mountain(
      size.width,
      foot: height,
      rise: height * .46,
      bottom: size.height + 40,
    );
    canvas
      ..drawPath(
        paper.shift(const Offset(0, -2)),
        Paint()
          ..color = Colors.black.withValues(alpha: night ? .34 : .2)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      )
      ..drawPath(paper, Paint()..color = color);
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_PaperPainter old) =>
      old.color != color || old.height != height || old.night != night;
}
