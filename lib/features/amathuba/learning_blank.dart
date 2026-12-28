import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/landscape/places/place_scene.dart';
import '../../ui/ridge_components.dart';

export '../../ui/landscape/places/place_scene.dart' show LearningPlace;

/// Nothing here, or nothing came. One surface with a picture of the place that
/// is empty, a line that says why, and the way on.
class LearningBlank extends StatelessWidget {
  const LearningBlank({
    super.key,
    required this.title,
    required this.message,
    this.place,
    this.icon,
    this.action,
    this.onAction,
    this.doors = const [],
  }) : trouble = null;

  /// Amathuba gave no answer, and there is nothing from before to show.
  const LearningBlank.failed(
    this.message, {
    super.key,
    this.title = 'Couldn’t load this',
    this.action = 'Try again',
    required VoidCallback? onRetry,
    this.doors = const [],
    this.trouble,
  }) : icon = null,
       place = LearningPlace.failed,
       onAction = onRetry;

  final String title;
  final String message;

  /// What is empty. Without it, the [icon] says so.
  final LearningPlace? place;
  final IconData? icon;
  final String? action;
  final VoidCallback? onAction;

  /// What was thrown, for what UCT has posted about it.
  final Object? trouble;

  /// Rows that lead to the same thing elsewhere, such as Amathuba's own page.
  final List<Widget> doors;

  LearningPlace? get _place =>
      place ??
      switch (icon) {
        PhosphorIconsRegular.magnifyingGlass => LearningPlace.search,
        PhosphorIconsRegular.hourglass => LearningPlace.waiting,
        PhosphorIconsDuotone.books => LearningPlace.courses,
        PhosphorIconsDuotone.megaphoneSimple => LearningPlace.news,
        PhosphorIconsDuotone.linkBreak => LearningPlace.failed,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_place case final place?)
            PlaceScene(
              place,
              // A phone on its side keeps its room for the words.
              height: MediaQuery.sizeOf(context).height < 480 ? 88 : 132,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 17, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: type.heading),
                const SizedBox(height: 5),
                Text(
                  message,
                  style: type.body.copyWith(color: context.rc.ink2),
                ),
                if (trouble case final trouble?) ...[
                  const SizedBox(height: 4),
                  RidgePosted(trouble, who: 'Amathuba'),
                ],
                if (action case final action?) ...[
                  const SizedBox(height: 16),
                  RidgeButton(
                    label: action,
                    variant: RidgeButtonStyle.tonal,
                    small: true,
                    onPressed: onAction,
                  ),
                ],
              ],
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
}
