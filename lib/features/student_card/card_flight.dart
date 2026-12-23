import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import 'card_faces.dart';
import 'card_scene.dart';
import 'student_card_small.dart';

/// Lets the small card grow into the full one when its page opens, and shrink
/// back when it closes: one piece of paper whose mountain rises. Without
/// motion, or without a [tag], the page opens like any other.
class CardFlight extends StatelessWidget {
  const CardFlight({super.key, required this.tag, required this.child});

  final Object? tag;
  final Widget child;

  @override
  Widget build(BuildContext context) => switch (tag) {
    final tag? when !context.reduceMotion => Hero(
      tag: tag,
      createRectTween: (begin, end) => RectTween(begin: begin, end: end),
      flightShuttleBuilder: _flying,
      child: child,
    ),
    _ => child,
  };

  static Widget _flying(
    BuildContext context,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext from,
    BuildContext to,
  ) {
    final (small, full) = direction == HeroFlightDirection.push
        ? (from, to)
        : (to, from);
    final front = (full.widget as Hero).child;
    if (front is! CardFront) return (to.widget as Hero).child;

    return _Flying(
      front: front,
      small: (small.findRenderObject()! as RenderBox).size,
      full: (full.findRenderObject()! as RenderBox).size,
    );
  }
}

class _Flying extends StatelessWidget {
  const _Flying({required this.front, required this.small, required this.full});

  final CardFront front;
  final Size small;
  final Size full;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final t = full.height == small.height
          ? 1.0
          : ((box.maxHeight - small.height) / (full.height - small.height))
                .clamp(0.0, 1.0);
      final fullScene = front.sceneHeight(context);
      final paint = context.rc.paint(RidgeColors.hueFor(front.card.seed));
      final disc = SmallCardWords.discSize(context);

      /// [child] as large as it is on its own card, cut off by this one.
      Widget words(
        double opacity,
        Size size,
        Widget child, {
        double lift = 0,
      }) => Positioned.fill(
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: size.width,
            maxWidth: size.width,
            minHeight: size.height,
            // Numbers can arrive on the way and need more room.
            maxHeight: double.infinity,
            child: Transform.translate(offset: Offset(0, -lift), child: child),
          ),
        ),
      );

      return IgnorePointer(
        child: ExcludeSemantics(
          child: Material(
            type: MaterialType.transparency,
            child: CardPaper(
              radius: lerpDouble(RidgeRadius.card, RidgeRadius.sheet, t)!,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CardScene(
                      paint: paint,
                      seed: front.card.seed,
                      height: fullScene,
                      open: t,
                      from: Rect.fromLTWH(
                        SmallCardWords.margin,
                        (small.height - disc) / 2,
                        disc,
                        disc,
                      ),
                      // Its colours change places with those of the sky.
                      disc: Stack(
                        fit: StackFit.expand,
                        children: [
                          SmallCardDisc(front.card),
                          Opacity(
                            opacity: t,
                            child: CardDisc(card: front.card, paint: paint),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (t < .12)
                    words(
                      1 - t / .12,
                      small,
                      SmallCardWords(front.card, disc: false),
                    ),
                  if (t > .3)
                    words(
                      (t - .3) / .7,
                      full,
                      front.words(context),
                      lift: fullScene * (1 - t),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
