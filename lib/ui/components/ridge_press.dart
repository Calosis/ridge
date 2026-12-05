import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../theme/ridge_theme.dart';

/// One press treatment for cards, buttons, rows and dock destinations.
class RidgePress extends StatefulWidget {
  const RidgePress({
    super.key,
    required this.child,
    this.onTap,
    this.label,
    this.haptic = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final bool haptic;

  @override
  State<RidgePress> createState() => _RidgePressState();
}

class _RidgePressState extends State<RidgePress> {
  bool down = false;

  void setDown(bool value) {
    if (down != value) setState(() => down = value);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: widget.onTap != null,
    excludeSemantics: widget.label != null,
    label: widget.label,
    child: MouseRegion(
      cursor: widget.onTap == null
          ? MouseCursor.defer
          : SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null ? null : (_) => setDown(true),
        onTapCancel: () => setDown(false),
        onTapUp: (_) => setDown(false),
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.haptic) HapticFeedback.selectionClick();
                widget.onTap!();
              },
        child: AnimatedScale(
          scale: down && !context.reduceMotion ? .97 : 1,
          duration: RidgeMotion.quick,
          curve: RidgeMotion.curve,
          child: widget.child,
        ),
      ),
    ),
  );
}
