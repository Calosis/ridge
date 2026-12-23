import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// One thing that can be done to the chosen messages.
typedef MailBarAction = ({IconData icon, String label, VoidCallback? onTap});

/// Replaces the bottom of the inbox while messages are being chosen. Every
/// action is named, because this is where a swipe can be done without swiping.
class MailSelectionBar extends StatelessWidget {
  const MailSelectionBar({super.key, required this.actions});

  final List<MailBarAction> actions;

  @override
  Widget build(BuildContext context) => RidgeActionBar(
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Row(
        children: [
          for (final action in actions)
            Expanded(child: _Action(action, onTap: action.onTap)),
        ],
      ),
    ),
  );
}

class _Action extends StatelessWidget {
  const _Action(this.action, {required this.onTap});

  final MailBarAction action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = onTap == null ? context.rc.ink3 : context.rc.ink;
    // A phone on its side has width to spare and no height.
    final short = context.window.short;
    return Semantics(
      container: true,
      enabled: onTap != null,
      child: RidgePress(
        onTap: onTap,
        haptic: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: short ? 44 : 52),
          child: Flex(
            direction: short ? Axis.horizontal : Axis.vertical,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: short ? MainAxisSize.max : MainAxisSize.min,
            spacing: short ? 8 : 5,
            children: [
              Icon(action.icon, size: 22, color: color),
              Flexible(
                child: Text(
                  action.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.micro.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
