import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';

class MapOverlayMorph extends StatelessWidget {
  const MapOverlayMorph({
    super.key,
    required this.child,
    required this.alignment,
  });

  final Widget child;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;

    const duration = RidgeMotion.emphasized;
    return AnimatedSize(
      duration: duration,
      curve: RidgeMotion.enter,
      alignment: alignment,
      // Keep outgoing controls intact while the container contracts.
      clipBehavior: Clip.none,
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: RidgeMotion.enter,
        // Switcher runs outgoing animations backwards. Flip the entry curve
        // so fading out follows the same timing as the size contraction.
        switchOutCurve: RidgeMotion.enter.flipped,
        layoutBuilder: (current, previous) => Stack(
          alignment: alignment,
          clipBehavior: Clip.none,
          children: [
            for (final child in previous)
              Positioned(
                left: 0,
                right: 0,
                top: alignment.y < 0 ? 0 : null,
                bottom: alignment.y > 0 ? 0 : null,
                child: ExcludeSemantics(child: IgnorePointer(child: child)),
              ),
            ?current,
          ],
        ),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(0, context.reduceMotion ? 0 : .06 * alignment.y),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// The map moves stable geographic clusters smoothly during zoom and pan.
