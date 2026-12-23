import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// How the lower edge of a banner is cut.
enum BannerCut { swallowtail, point, straight, round }

/// What is sewn onto it. [ridge] is the mountain, as on Ridge's own covers.
enum BannerCloth { ridge, band, chevron, stripes, slant }

/// A cloth banner in the pigment of its kind, as clubs hang them over their
/// tables on the plaza. The same [seed] always gives the same banner.
///
/// Purely a picture: whoever shows it says next to it what it stands for.
class ClubBanner extends StatelessWidget {
  const ClubBanner({
    super.key,
    required this.paint,
    required this.seed,
    this.glyph,
    this.letter = '',
    this.width = 52,
    this.length,
    this.faded = false,
  });

  final RidgePaint paint;
  final String seed;

  /// Drawn on the cloth. Without one, [letter] is.
  final IconData? glyph;
  final String letter;
  final double width;

  /// Defaults to a third more than it is wide.
  final double? length;

  /// Taken back behind the others: a wash of the same colour.
  final bool faded;

  static int _number(String seed) =>
      seed.codeUnits.fold(11, (h, c) => (h * 31 + c) & 0x3fffffff);

  static BannerCut cutFor(String seed) =>
      BannerCut.values[_number(seed) % BannerCut.values.length];

  static BannerCloth clothFor(String seed) =>
      BannerCloth.values[(_number(seed) ~/ 7) % BannerCloth.values.length];

  @override
  Widget build(BuildContext context) {
    final height = length ?? width * 1.36;
    final ink = faded ? paint.tone : paint.onSolid;
    final cut = cutFor(seed);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: width,
          height: height,
          child: CustomPaint(
            painter: _BannerPainter(
              color: faded ? paint.wash : paint.solid,
              cut: cut,
              cloth: clothFor(seed),
              crop: RidgeCover.cropFor(seed),
              shade: faded ? .04 : 1,
            ),
            child: Padding(
              // Clear of whatever the edge cuts away.
              padding: EdgeInsets.only(
                bottom: width * (cut == BannerCut.straight ? .12 : .2),
              ),
              child: Center(
                child: glyph == null
                    ? SizedBox(
                        height: width * .66,
                        child: FittedBox(
                          child: Text(
                            letter,
                            style: context.type.title.copyWith(color: ink),
                          ),
                        ),
                      )
                    : Icon(glyph, size: width * .52, color: ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BannerPainter extends CustomPainter {
  const _BannerPainter({
    required this.color,
    required this.cut,
    required this.cloth,
    required this.crop,
    required this.shade,
  });

  final Color color;
  final BannerCut cut;
  final BannerCloth cloth;
  final double crop;
  final double shade;

  Path _outline(Size size) {
    final Size(width: w, height: h) = size;
    final bite = w * .24;
    final path = Path()..lineTo(w, 0);
    switch (cut) {
      case BannerCut.swallowtail:
        path
          ..lineTo(w, h)
          ..lineTo(w / 2, h - bite)
          ..lineTo(0, h);
      case BannerCut.point:
        path
          ..lineTo(w, h - bite)
          ..lineTo(w / 2, h)
          ..lineTo(0, h - bite);
      case BannerCut.straight:
        path
          ..lineTo(w, h - bite / 3)
          ..lineTo(0, h - bite / 3);
      case BannerCut.round:
        path
          ..lineTo(w, h - bite * 1.4)
          ..cubicTo(w, h - bite * .4, w * .78, h, w / 2, h)
          ..cubicTo(w * .22, h, 0, h - bite * .4, 0, h - bite * 1.4);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final outline = _outline(size);
    canvas
      ..save()
      ..clipPath(outline);
    final Size(width: w, height: h) = size;
    final dark = Paint()..color = Color.lerp(color, Colors.black, .15 * shade)!;
    if (cloth == BannerCloth.ridge) {
      RidgeCutPaper(color, crop).paint(canvas, size);
    } else {
      canvas.drawRect(Offset.zero & size, Paint()..color = color);
    }
    switch (cloth) {
      case BannerCloth.ridge:
        break;
      case BannerCloth.band:
        canvas
          ..drawRect(Rect.fromLTWH(0, 0, w * .15, h), dark)
          ..drawRect(Rect.fromLTWH(w * .85, 0, w * .15, h), dark);
      case BannerCloth.chevron:
        canvas.drawPath(
          Path()
            ..moveTo(0, h * .5)
            ..lineTo(w / 2, h * .76)
            ..lineTo(w, h * .5)
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close(),
          dark,
        );
      case BannerCloth.stripes:
        for (final top in const [.68, .84]) {
          canvas.drawRect(Rect.fromLTWH(0, h * top, w, h * .08), dark);
        }
      case BannerCloth.slant:
        canvas.drawPath(
          Path()
            ..moveTo(0, h * .72)
            ..lineTo(w, h * .3)
            ..lineTo(w, h * .62)
            ..lineTo(0, h * 1.04)
            ..close(),
          dark,
        );
    }
    canvas
      // The hem it hangs by.
      ..drawRect(
        Rect.fromLTWH(0, 0, w, math.max(2, h * .035)),
        Paint()..color = Color.lerp(color, Colors.black, .26 * shade)!,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_BannerPainter old) =>
      old.color != color ||
      old.cut != cut ||
      old.cloth != cloth ||
      old.crop != crop;
}

/// The line banners hang from, slack between its ends.
class BannerLine extends CustomPainter {
  const BannerLine(this.color, {this.sag = 7});

  final Color color;
  final double sag;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(size.width / 2, sag * 2, size.width, 0),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  /// How far down the line is at [x] of a [width].
  static double dip(double x, double width, {double sag = 7}) {
    if (width <= 0) return 0;
    final t = (x / width).clamp(0.0, 1.0);
    return 4 * sag * t * (1 - t);
  }

  @override
  bool shouldRepaint(BannerLine old) => old.color != color || old.sag != sag;
}
