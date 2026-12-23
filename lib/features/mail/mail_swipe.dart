import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';

/// What a swipe does, and how it looks while the finger is still down.
class MailSwipeAction {
  const MailSwipeAction({
    required this.label,
    required this.icon,
    required this.paint,
    required this.onTrigger,
  });

  final String label;
  final IconData icon;
  final RidgePaint paint;
  final VoidCallback onTrigger;
}

/// Drag a row sideways to act on it. The space it leaves fills with the action:
/// tinted while it can still be let go, solid with a tap of the haptics once
/// letting go will do it.
class MailSwipe extends StatefulWidget {
  const MailSwipe({super.key, required this.child, this.right, this.left});

  final Widget child;

  /// Dragging to the right.
  final MailSwipeAction? right;

  /// Dragging to the left.
  final MailSwipeAction? left;

  @override
  State<MailSwipe> createState() => _MailSwipeState();
}

class _MailSwipeState extends State<MailSwipe>
    with SingleTickerProviderStateMixin {
  late final offset = AnimationController.unbounded(vsync: this);
  double pulled = 0;
  bool armed = false;

  /// Held while the row slides back, so the tile does not change its mind when
  /// the action removes itself from the row.
  MailSwipeAction? shown;

  double get threshold =>
      math.min(104, (context.size?.width ?? 360) * .28).toDouble();

  MailSwipeAction? actionFor(double value) => value > 0
      ? widget.right
      : value < 0
      ? widget.left
      : null;

  void drag(DragUpdateDetails details) {
    var next = pulled + details.primaryDelta!;
    final action = actionFor(next);
    if (action == null) next = 0;
    pulled = next;
    final limit = threshold;
    final past = math.max(0.0, next.abs() - limit);
    final nextArmed = next.abs() >= limit;
    if (nextArmed != armed || !identical(action, shown)) {
      if (nextArmed && !armed) HapticFeedback.mediumImpact();
      if (!nextArmed && armed) HapticFeedback.selectionClick();
      setState(() {
        armed = nextArmed;
        shown = action;
      });
    }
    // Past the threshold the row gets heavier: there is nothing further to do.
    offset.value = next.sign * (math.min(next.abs(), limit) + past * .35);
  }

  void release([DragEndDetails? details]) {
    final action = armed ? shown : null;
    pulled = 0;
    if (context.reduceMotion) {
      offset.value = 0;
      setState(() => armed = false);
    } else {
      offset.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: RidgeMotion.enter,
      );
    }
    action?.onTrigger();
  }

  @override
  void dispose() {
    offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onHorizontalDragStart: (_) => setState(() => armed = false),
    onHorizontalDragUpdate: drag,
    onHorizontalDragEnd: release,
    onHorizontalDragCancel: () {
      if (pulled != 0) release();
    },
    child: AnimatedBuilder(
      animation: offset,
      child: widget.child,
      builder: (context, child) {
        final dx = offset.value;
        final action = shown;
        return ClipRect(
          // A row stays on its surface while it moves.
          clipBehavior: dx == 0 ? Clip.none : Clip.hardEdge,
          child: Stack(
            children: [
              if (action != null && dx.abs() > RidgeSpace.s)
                Positioned(
                  top: 5,
                  bottom: 5,
                  left: dx > 0 ? RidgeSpace.s : null,
                  right: dx < 0 ? RidgeSpace.s : null,
                  width: dx.abs() - RidgeSpace.s,
                  child: _Reveal(action: action, armed: armed, start: dx > 0),
                ),
              Transform.translate(offset: Offset(dx, 0), child: child),
            ],
          ),
        );
      },
    ),
  );
}

class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.action,
    required this.armed,
    required this.start,
  });

  static const _width = 92.0;

  final MailSwipeAction action;
  final bool armed;
  final bool start;

  @override
  Widget build(BuildContext context) {
    final color = armed ? action.paint.onSolid : action.paint.tone;
    final duration = context.reduceMotion ? Duration.zero : RidgeMotion.quick;
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: duration,
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          color: armed ? action.paint.solid : action.paint.wash,
          shape: ridgeShape(RidgeRadius.control),
        ),
        // Centred while the tile is narrow, then it keeps its place at the edge.
        child: Align(
          alignment: start ? Alignment.centerLeft : Alignment.centerRight,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _width),
            child: OverflowBox(
              minWidth: _width,
              maxWidth: _width,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedScale(
                    scale: armed ? 1.12 : .9,
                    duration: duration,
                    curve: RidgeMotion.settle,
                    child: Icon(action.icon, size: 24, color: color),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    action.label,
                    maxLines: 1,
                    softWrap: false,
                    style: context.type.micro.copyWith(color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
