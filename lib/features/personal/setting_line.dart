import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// Settings that belong together, on one panel of the sheet.
class SettingGroup extends StatelessWidget {
  const SettingGroup(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SettingPanel(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
    child: RidgeResize(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0)
              Divider(indent: 30, color: context.rc.line.withValues(alpha: .7)),
            child,
          ],
        ],
      ),
    ),
  );
}

/// The panel itself: the same paper as the card at the top of the sheet.
class SettingPanel extends StatelessWidget {
  const SettingPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(14, 12, 14, 12),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: context.rc.surface,
      shape: ridgeShape(
        RidgeRadius.card,
        side: BorderSide(color: context.rc.line, width: 1.2),
      ),
    ),
    child: Padding(padding: padding, child: child),
  );
}

/// A choice in a sheet, said as a fact: "Every Thursday until 12 January",
/// with the word that changes it.
class SettingLine extends StatelessWidget {
  const SettingLine({
    super.key,
    required this.icon,
    required this.text,
    this.action,
    this.onTap,
    this.trailing,
    this.set = false,
  });

  final IconData icon;
  final String text;

  /// "Add" or "Change".
  final String? action;
  final VoidCallback? onTap;

  /// A switch in place of [action].
  final Widget? trailing;

  /// Something is chosen, so it is part of the entry.
  final bool set;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final change = action == null
        ? null
        : Text(action!, style: context.type.label.copyWith(color: c.link));
    // Large words need the width that the action would take.
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final below = scale > 1.3 && context.window.compact;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: Row(
        children: [
          Icon(icon, size: 19, color: set ? c.link : c.ink2),
          const SizedBox(width: 11),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: context.type.body.copyWith(
                      color: set ? null : c.ink2,
                    ),
                  ),
                  if (below) ?change,
                ],
              ),
            ),
          ),
          if (change != null && !below) ...[
            const SizedBox(width: RidgeSpace.m),
            change,
          ],
          if (trailing case final trailing?) ...[
            const SizedBox(width: RidgeSpace.m),
            trailing,
          ],
        ],
      ),
    );
    if (onTap == null) return content;

    return RidgePress(depth: .985, onTap: onTap, child: content);
  }
}

/// A [SettingLine] with a switch. The whole line toggles it.
class SettingSwitch extends StatelessWidget {
  const SettingSwitch({
    super.key,
    required this.icon,
    required this.text,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String text;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: SettingLine(
      icon: icon,
      text: text,
      set: value,
      onTap: () => onChanged(!value),
      trailing: Switch(value: value, onChanged: onChanged),
    ),
  );
}

/// A part of a sheet that comes and goes without a jump.
class SettingReveal extends StatelessWidget {
  const SettingReveal({super.key, required this.show, required this.child});

  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      RidgeResize(child: show ? child : const SizedBox(width: double.infinity));
}
