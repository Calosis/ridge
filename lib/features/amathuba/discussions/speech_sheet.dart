import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';

/// Which way the corner of a [SpeechSheet] points.
enum SpeechFrom { above, below }

/// What somebody says: a sheet with one corner drawn out towards them. Only for
/// the one voice that leads a page. Everybody else stands on plain cards.
class SpeechSheet extends StatelessWidget {
  const SpeechSheet({
    super.key,
    required this.child,
    required this.from,
    this.at = RidgeAvatar.regular / 2,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;

  /// Where the person is.
  final SpeechFrom from;

  /// How far in from the left they stand.
  final double at;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    // The surface of a RidgeCard, in another shape.
    decoration: ShapeDecoration(
      color: context.rc.surface,
      shape: _SpeechShape(
        from: from,
        at: at,
        side: BorderSide(color: context.rc.line.withValues(alpha: .6)),
      ),
      shadows: context.isNight
          ? const []
          : [
              BoxShadow(
                color: context.rc.shadow.withValues(alpha: .05),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
    ),
    child: Padding(
      padding:
          padding +
          (from == SpeechFrom.above
              ? const EdgeInsets.only(top: _SpeechShape.tail)
              : const EdgeInsets.only(bottom: _SpeechShape.tail)),
      child: child,
    ),
  );
}

class _SpeechShape extends ShapeBorder {
  const _SpeechShape({
    required this.from,
    required this.at,
    required this.side,
  });

  static const tail = 13.0;

  final SpeechFrom from;
  final double at;
  final BorderSide side;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final above = from == SpeechFrom.above;
    final body = above
        ? Rect.fromLTRB(rect.left, rect.top + tail, rect.right, rect.bottom)
        : Rect.fromLTRB(rect.left, rect.top, rect.right, rect.bottom - tail);
    // Down is towards the person.
    final edge = above ? body.top : body.bottom;
    final y = above ? -1.0 : 1.0;
    final x = rect.left + at;
    final corner = Path()
      ..moveTo(x + 24, edge - y * 3)
      ..lineTo(x + 24, edge)
      ..cubicTo(x + 13, edge, x + 5, edge + y * 5, x, edge + y * tail)
      ..cubicTo(x + 1.5, edge + y * 6, x + 1, edge, x - 4, edge - y * 6)
      ..close();
    return Path.combine(
      PathOperation.union,
      ridgeShape(RidgeRadius.card).getOuterPath(body),
      corner,
    );
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) =>
      canvas.drawPath(getOuterPath(rect), side.toPaint());

  @override
  ShapeBorder scale(double t) => this;

  @override
  bool operator ==(Object other) =>
      other is _SpeechShape &&
      other.from == from &&
      other.at == at &&
      other.side == side;

  @override
  int get hashCode => Object.hash(from, at, side);
}
