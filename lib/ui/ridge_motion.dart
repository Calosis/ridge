import 'package:material_ui/material_ui.dart';

import '../theme/ridge_theme.dart';
import 'ridge_arrival.dart';

/// Kept-alive tabs must not spend their entrance animation while offstage.
/// Increment [revision] to replay on navigation or when fresh data arrives.
class RidgeMotionScope extends InheritedWidget {
  const RidgeMotionScope({
    super.key,
    required this.active,
    this.revision = 0,
    this.immediate = false,
    required super.child,
  });

  final bool active;
  final bool immediate;
  final int revision;

  static RidgeMotionScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RidgeMotionScope>();

  @override
  bool updateShouldNotify(RidgeMotionScope old) =>
      active != old.active ||
      immediate != old.immediate ||
      revision != old.revision;
}

class _EntranceBoundary extends InheritedWidget {
  const _EntranceBoundary({required super.child});

  @override
  bool updateShouldNotify(_EntranceBoundary old) => false;
}

/// A 12 px rise + fade, staggered by 35 ms, with at most eight delay steps.
/// The first frame is actually hidden; hidden tabs wait until activated.
class RidgeEntrance extends StatefulWidget {
  const RidgeEntrance({
    super.key,
    required this.child,
    this.order = 0,
    this.replay = 0,
    this.settled = false,
  });

  final Widget child;
  final int order;
  final Object replay;

  /// Already there when it is first built, such as a row somebody scrolls to.
  final bool settled;

  @override
  State<RidgeEntrance> createState() => _RidgeEntranceState();
}

class _RidgeEntranceState extends State<RidgeEntrance>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(vsync: this);
  bool active = false;
  bool nested = false;
  bool reduced = false;
  bool immediate = false;
  int revision = -1;

  int get delay => reduced ? 0 : widget.order.clamp(0, 7) * 35;

  int get duration => reduced ? 200 : 400;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = RidgeMotionScope.of(context);
    nested =
        context.dependOnInheritedWidgetOfExactType<_EntranceBoundary>() != null;
    reduced = context.reduceMotion;
    immediate = scope?.immediate ?? false;
    final nextActive = (scope?.active ?? true) && !nested;
    final nextRevision = scope?.revision ?? 0;
    if (!nextActive) {
      controller.stop();
      controller.value = 0;
    } else if (immediate) {
      controller.stop();
      controller.value = 1;
    } else if (widget.settled && revision == -1) {
      controller.value = 1;
    } else if (!active || nextRevision != revision) {
      _play();
    }
    active = nextActive;
    revision = nextRevision;
  }

  void _play() {
    controller.duration = Duration(milliseconds: delay + duration);
    controller.forward(from: 0);
  }

  @override
  void didUpdateWidget(covariant RidgeEntrance old) {
    super.didUpdateWidget(old);
    if (active && !immediate && old.replay != widget.replay) _play();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (nested) return widget.child;

    return _EntranceBoundary(
      child: AnimatedBuilder(
        animation: controller,
        child: widget.child,
        builder: (context, child) {
          final linear =
              ((controller.value * (delay + duration) - delay) / duration)
                  .clamp(0.0, 1.0);
          final t = reduced ? linear : RidgeMotion.enter.transform(linear);
          return IgnorePointer(
            ignoring: linear == 0,
            child: Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, reduced ? 0 : 12 * (1 - t)),
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Reusable for eager columns and lazy slivers. Nested reveals don't double up.
/// A [RidgeStandIn] fades into what takes its place.
List<Widget> ridgeCascade(List<Widget> children) => [
  for (final (i, child) in children.indexed)
    RidgeEntrance(
      order: i,
      child: RidgeArrival(
        stamp: child is RidgeStandIn ? null : 'here',
        resize: false,
        child: child,
      ),
    ),
];

/// Grows and shrinks with its child. Without motion the child is laid out
/// plainly: an [AnimatedSize] of no duration changes during its own layout,
/// which Flutter does not allow.
class RidgeResize extends StatelessWidget {
  const RidgeResize({
    super.key,
    this.duration = RidgeMotion.standard,
    this.curve = RidgeMotion.curve,
    this.alignment = Alignment.topCenter,
    this.clipBehavior = Clip.hardEdge,
    required this.child,
  });

  final Duration duration;
  final Curve curve;
  final AlignmentGeometry alignment;
  final Clip clipBehavior;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      context.reduceMotion || duration == Duration.zero
      ? child
      : AnimatedSize(
          duration: duration,
          curve: curve,
          alignment: alignment,
          clipBehavior: clipBehavior,
          child: child,
        );
}
