import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../theme/ridge_theme.dart';

class ScheduleDateAction extends StatefulWidget {
  const ScheduleDateAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.emphasized = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool emphasized;

  @override
  State<ScheduleDateAction> createState() => _DateActionState();
}

class _DateActionState extends State<ScheduleDateAction> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final duration = context.reduceMotion ? Duration.zero : RidgeMotion.quick;
    final highlighted = _pressed || _hovered || _focused;
    final foreground = c.primary;
    return AnimatedScale(
      scale: _pressed && !context.reduceMotion ? .96 : 1,
      duration: duration,
      curve: RidgeMotion.curve,
      child: AnimatedContainer(
        duration: duration,
        curve: RidgeMotion.curve,
        decoration: BoxDecoration(
          color: c.primary.withValues(
            alpha: highlighted
                ? .10
                : widget.emphasized
                ? .065
                : .025,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: c.primary.withValues(alpha: highlighted ? .20 : .09),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onHighlightChanged: (value) => setState(() => _pressed = value),
            onHover: (value) => setState(() => _hovered = value),
            onFocusChange: (value) => setState(() => _focused = value),
            splashColor: foreground.withValues(alpha: .12),
            highlightColor: foreground.withValues(alpha: .05),
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onPressed();
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedRotation(
                      turns: highlighted && !context.reduceMotion ? -.035 : 0,
                      duration: duration,
                      curve: RidgeMotion.curve,
                      child: Icon(widget.icon, size: 15, color: foreground),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.label,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        letterSpacing: .1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reduced motion uses a static layout rather than a zero-duration size ticker.
class CalendarActionLayout extends StatelessWidget {
  const CalendarActionLayout({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => context.reduceMotion
      ? child
      : AnimatedSize(
          duration: RidgeMotion.standard,
          curve: RidgeMotion.curve,
          alignment: Alignment.centerLeft,
          child: child,
        );
}
