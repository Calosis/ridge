import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/landscape/posters/poster_glimpse.dart';
import '../../ui/landscape/posters/poster_painter.dart';

/// At the end of a line about a date: a piece of the poster that the same date
/// has on Home.
class PosterPiece extends StatelessWidget {
  const PosterPiece(this.poster, {super.key, this.isOver = false});

  final Poster poster;
  final bool isOver;

  /// Beside very large words there is no room for a picture.
  static bool fits(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) < 1.4;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: RidgeSpace.m),
    child: ClipPath(
      clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.tile)),
      child: SizedBox(
        width: 68,
        height: 54,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: PosterGlimpsePainter(
              poster,
              dark: context.isNight,
              veil: isOver ? context.rc.surface.withValues(alpha: .5) : null,
            ),
          ),
        ),
      ),
    ),
  );
}
