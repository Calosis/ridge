import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../ridge_motion.dart';
import 'ridge_press.dart';

class RidgeCard extends StatelessWidget {
  const RidgeCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => RidgePress(
    onTap: onTap,
    child: Container(
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: color ?? context.rc.surface,
        shape: ridgeShape(
          22,
          side: BorderSide(color: context.rc.line.withValues(alpha: .55)),
        ),
        shadows: Theme.of(context).brightness == Brightness.dark
            ? const []
            : [
                BoxShadow(
                  color: context.rc.ink.withValues(alpha: .035),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      padding: padding,
      child: child,
    ),
  );
}

class RidgeGlyph extends StatelessWidget {
  const RidgeGlyph(this.icon, {super.key, required this.color, this.size = 36});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: ShapeDecoration(
      color: color.withValues(alpha: .14),
      shape: ridgeShape(size * .34),
    ),
    child: Icon(icon, size: size * .52, color: color),
  );
}

class RidgeRow extends StatelessWidget {
  const RidgeRow({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.external = false,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool external;

  @override
  Widget build(BuildContext context) => RidgePress(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          RidgeGlyph(icon, color: color),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.rc.ink2,
                      height: 1.4,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          trailing ??
              Icon(
                external
                    ? PhosphorIconsRegular.arrowUpRight
                    : PhosphorIconsRegular.caretRight,
                size: 16,
                color: context.rc.ink3,
              ),
        ],
      ),
    ),
  );
}

class RidgeGroup extends StatelessWidget {
  const RidgeGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(indent: 66),
          RidgeEntrance(order: i, child: children[i]),
        ],
      ],
    ),
  );
}

class RidgeSection extends StatelessWidget {
  const RidgeSection(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 26, 4, 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              letterSpacing: -.25,
            ),
          ),
        ),
        if (action != null)
          RidgePress(
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                action!,
                style: TextStyle(fontSize: 12.5, color: context.rc.ink2),
              ),
            ),
          ),
      ],
    ),
  );
}
