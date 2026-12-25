import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../campus_landscape.dart';
import 'ridge_press.dart';

enum RidgeButtonStyle {
  /// The one thing to do here. At most one per view.
  primary,

  /// Everything else worth a button.
  tonal,

  /// On a busy or tinted background.
  outline,

  /// A text action, aligned with surrounding text.
  quiet,

  /// Irreversible actions.
  danger,

  /// On a painted card.
  onPaint,
}

class RidgeButton extends StatelessWidget {
  const RidgeButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = RidgeButtonStyle.primary,
    this.loading = false,
    this.small = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final RidgeButtonStyle variant;
  final bool loading;

  /// A 40 px button for use inside cards and rows.
  final bool small;

  /// Fill the available width.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final (background, color) = switch (variant) {
      RidgeButtonStyle.primary => (c.primary, c.onPrimary),
      RidgeButtonStyle.tonal => (c.neutralFill, c.ink),
      RidgeButtonStyle.outline => (Colors.transparent, c.ink),
      RidgeButtonStyle.quiet => (Colors.transparent, c.link),
      RidgeButtonStyle.danger => (RidgeColors.safetyRed, Colors.white),
      RidgeButtonStyle.onPaint => (
        // The deeper paint of the night keeps white words at 4.5:1 with this.
        Colors.white.withValues(alpha: context.isNight ? .11 : .18),
        Colors.white,
      ),
    };
    final quiet = variant == RidgeButtonStyle.quiet;
    return RidgePress(
      onTap: loading ? null : onPressed,
      child: AnimatedOpacity(
        opacity: onPressed == null && !loading ? .4 : 1,
        duration: RidgeMotion.quick,
        child: Container(
          width: expand ? double.infinity : null,
          constraints: BoxConstraints(minHeight: small ? 40 : 50),
          padding: EdgeInsets.symmetric(
            horizontal: quiet ? 0 : (small ? 14 : 20),
            vertical: small ? 9 : 13,
          ),
          decoration: ShapeDecoration(
            shape: ridgeShape(
              RidgeRadius.control,
              side: variant == RidgeButtonStyle.outline
                  ? BorderSide(color: c.line, width: 1.5)
                  : BorderSide.none,
            ),
            color: background,
          ),
          child: loading
              ? Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: RidgeLoader(width: 58, height: 20, color: color),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: small ? 17 : 19, color: color),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        // Wrapped text stays beside its icon.
                        textAlign: icon == null
                            ? TextAlign.center
                            : TextAlign.start,
                        style: context.type.label.copyWith(
                          color: color,
                          fontSize: small ? 13.5 : 15,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Every icon-only control: page actions, close buttons, map controls.
class RidgeRoundButton extends StatelessWidget {
  const RidgeRoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.background,
    this.glass = false,
    this.floating = false,
    this.badge = false,
    this.size = 44,
  });

  final double size;

  /// Blurs what is behind it. For controls over the landscape or a photo.
  final bool glass;

  /// Lifts off the page with a soft shadow. For controls over the map.
  final bool floating;

  /// A small marker that something is active or unread.
  final bool badge;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final fill =
        background ??
        (glass
            ? Colors.white.withValues(alpha: context.isNight ? .10 : .34)
            : floating
            ? c.raised
            : c.surface);
    Widget face = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        boxShadow: floating
            ? [
                BoxShadow(
                  color: c.shadow,
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
        border: glass
            ? Border.all(
                color: Colors.white.withValues(
                  alpha: context.isNight ? .16 : .45,
                ),
              )
            : null,
      ),
      child: Icon(
        icon,
        size: size * .48,
        color: (color ?? c.ink).withValues(alpha: onTap == null ? .4 : 1),
      ),
    );
    if (glass) {
      face = ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: face,
        ),
      );
    }
    if (badge) {
      face = Stack(
        clipBehavior: Clip.none,
        children: [
          face,
          Positioned(
            top: 1,
            right: 1,
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: c.primary,
                shape: BoxShape.circle,
                border: Border.all(color: c.canvas, width: 2),
              ),
            ),
          ),
        ],
      );
    }
    return MergeSemantics(
      child: Tooltip(
        message: label,
        child: RidgePress(
          label: label,
          onTap: onTap,
          depth: .92,
          focusRadius: size / 2,
          child: face,
        ),
      ),
    );
  }
}
