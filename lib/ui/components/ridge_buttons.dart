import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../campus_landscape.dart';
import 'ridge_press.dart';

enum RidgeButtonStyle { primary, tonal, outline }

class RidgeButton extends StatelessWidget {
  const RidgeButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = RidgeButtonStyle.primary,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final RidgeButtonStyle variant;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final color = variant == RidgeButtonStyle.primary ? c.onPrimary : c.ink;
    return RidgePress(
      onTap: loading ? null : onPressed,
      child: Opacity(
        opacity: onPressed == null && !loading ? .35 : 1,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          decoration: ShapeDecoration(
            shape: ridgeShape(
              16,
              side: variant == RidgeButtonStyle.outline
                  ? BorderSide(color: c.line)
                  : BorderSide.none,
            ),
            color: switch (variant) {
              RidgeButtonStyle.primary => c.primary,
              RidgeButtonStyle.tonal => c.sunk,
              RidgeButtonStyle.outline => Colors.transparent,
            },
          ),
          child: loading
              ? Center(child: RidgeLoader(color: color))
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 19, color: color),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: color,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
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

class RidgeRoundButton extends StatelessWidget {
  const RidgeRoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.background,
    this.glass = false,
    this.size = 48,
  });

  final double size;
  final bool glass;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: RidgePress(
      label: label,
      onTap: onTap,
      child: ClipOval(
        child: BackdropFilter(
          enabled: glass,
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: background ?? context.rc.sunk,
              border: glass
                  ? Border.all(
                      color: Colors.white.withValues(
                        alpha: Theme.of(context).brightness == Brightness.dark
                            ? .2
                            : .45,
                      ),
                    )
                  : null,
            ),
            child: Icon(icon, size: 21, color: color ?? context.rc.ink),
          ),
        ),
      ),
    ),
  );
}
