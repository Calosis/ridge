import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// Nothing here, or nothing came. One surface that says which and holds the way
/// on, instead of a sentence on the page with a link somewhere under it.
class LearningBlank extends StatelessWidget {
  const LearningBlank({
    super.key,
    required this.title,
    required this.message,
    this.icon,
    this.action,
    this.onAction,
    this.doors = const [],
  });

  /// Amathuba gave no answer, and there is nothing from before to show.
  const LearningBlank.failed(
    this.message, {
    super.key,
    this.title = 'Couldn’t load this',
    this.action = 'Try again',
    required VoidCallback? onRetry,
    this.doors = const [],
  }) : icon = PhosphorIconsDuotone.cloudSlash,
       onAction = onRetry;

  final String title;
  final String message;
  final IconData? icon;
  final String? action;
  final VoidCallback? onAction;

  /// Rows that lead to the same thing elsewhere, such as Amathuba's own page.
  final List<Widget> doors;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeEmpty(
          compact: true,
          title: title,
          message: message,
          icon: icon,
          action: action == null
              ? null
              : RidgeButton(
                  label: action!,
                  variant: RidgeButtonStyle.tonal,
                  small: true,
                  onPressed: onAction,
                ),
        ),
        for (final door in doors) ...[
          Divider(color: context.rc.line.withValues(alpha: .7)),
          door,
        ],
      ],
    ),
  );
}
