import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';

/// One press treatment for cards, buttons, rows and dock destinations.
///
/// Sinks quickly under the finger and springs back. Reachable by keyboard and
/// switch access, with a visible focus ring.
///
/// A screen reader stops here once, and reads nothing from beside it. To say
/// more about it, such as `selected`, put a `Semantics(container: true)` right
/// around it: the two are then one stop. Around anything in between, such as a
/// `Tooltip`, put `MergeSemantics`.
class RidgePress extends StatefulWidget {
  const RidgePress({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.label,
    this.haptic = false,
    this.depth = .97,
    this.focusRadius = RidgeRadius.control,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Replaces the child's own semantics when set.
  final String? label;
  final bool haptic;

  /// Scale while held. Use a value closer to 1 for full-width surfaces.
  final double depth;
  final double focusRadius;

  @override
  State<RidgePress> createState() => _RidgePressState();
}

class _RidgePressState extends State<RidgePress> {
  bool down = false;
  bool focused = false;

  bool get enabled => widget.onTap != null || widget.onLongPress != null;

  void setDown(bool value) {
    if (down != value && mounted) setState(() => down = value);
  }

  /// Whether a [Semantics] right around this one makes the stop.
  bool get _described {
    var described = false;
    context.visitAncestorElements((parent) {
      described = parent.widget is Semantics;
      return false;
    });
    return described;
  }

  void trigger() {
    if (widget.haptic) HapticFeedback.selectionClick();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final pressed = down && !context.reduceMotion;
    Widget child = AnimatedScale(
      scale: pressed ? widget.depth : 1,
      duration: pressed
          ? const Duration(milliseconds: 90)
          : const Duration(milliseconds: 260),
      curve: pressed ? Curves.easeOut : RidgeMotion.settle,
      child: widget.child,
    );
    if (focused) {
      child = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          shape: ridgeShape(
            widget.focusRadius,
            side: BorderSide(color: context.rc.link, width: 2.5),
          ),
        ),
        child: child,
      );
    }
    return Semantics(
      container: !_described,
      button: widget.onTap != null,
      excludeSemantics: widget.label != null,
      label: widget.label,
      onTap: widget.label == null ? null : widget.onTap,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (value) => setState(() => focused = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              trigger();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => setDown(true) : null,
          onTapCancel: enabled ? () => setDown(false) : null,
          onTapUp: enabled ? (_) => setDown(false) : null,
          onTap: widget.onTap == null ? null : trigger,
          onLongPress: widget.onLongPress == null
              ? null
              : () {
                  setDown(false);
                  HapticFeedback.mediumImpact();
                  widget.onLongPress!();
                },
          child: child,
        ),
      ),
    );
  }
}
