import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../shuttles/shuttle_components.dart' show jammiePaint;
import 'pin_face.dart';

/// The colour of a course or a Jammie route, and what picks its stretch of the
/// ridge. A page has neither.
({RidgePaint paint, String seed})? pinPaint(
  BuildContext context,
  PinPicture picture,
) => switch (picture) {
  PinIcon() => null,
  PinCourse(:final seed) => (paint: context.rc.coursePaint(seed), seed: seed),
  PinRoute(:final number) => (
    paint: jammiePaint(context, number),
    seed: 'route $number',
  ),
};

/// A pin as a small square: a page's icon, or a cover in the colour of a course
/// or a Jammie route.
class PinPictureView extends StatelessWidget {
  const PinPictureView(this.picture, {super.key, this.size = 48});

  final PinPicture picture;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: switch (picture) {
        PinIcon(:final icon, :final hue) => RidgeGlyph(
          icon,
          size: size,
          color: hue == null ? context.rc.signal : context.rc.paint(hue).tone,
        ),
        PinCourse(:final seed) => _cover(
          context,
          _letters(seed),
          (paint) => context.type.label.copyWith(color: paint.onSolid),
        ),
        PinRoute(:final number) => _cover(
          context,
          number.replaceAll(' ', ''),
          (paint) => context.type.figure(21).copyWith(color: paint.onSolid),
        ),
      },
    ),
  );

  Widget _cover(
    BuildContext context,
    String words,
    TextStyle Function(RidgePaint paint) style,
  ) {
    final (:paint, :seed) = pinPaint(context, picture)!;
    return RidgeCover(
      paint: paint,
      seed: seed,
      radius: size * .3,
      padding: EdgeInsets.symmetric(horizontal: size * .1),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            words,
            textScaler: TextScaler.noScaling,
            style: style(paint),
          ),
        ),
      ),
    );
  }

  /// The department of a course code, or the first letter of a name.
  static String _letters(String seed) =>
      (RegExp(r'^[A-Za-z]{3}(?=\d)').stringMatch(seed) ??
              seed.characters.firstOrNull ??
              '')
          .toUpperCase();
}
