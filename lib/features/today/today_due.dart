import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/personal/personal_calendar.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../amathuba/course_labels.dart';
import '../amathuba/open_activity.dart';
import '../campus_info/date_leaf.dart';
import '../personal/personal_sheets.dart';
import 'tiles/tile_frame.dart';
import 'today_plan.dart';

/// Coursework and the student's own tasks for the next few days.
///
/// Amathuba only knows about a week, and only once its work has loaded, so
/// with nothing to show there is no tile rather than a promise that nothing is
/// due.
class DueTile extends StatelessWidget {
  const DueTile({
    super.key,
    required this.store,
    required this.due,
    required this.now,
    this.checked,
  });

  final CampusStore store;

  /// Not empty.
  final List<DueItem> due;
  final DateTime now;

  /// When Amathuba last answered.
  final DateTime? checked;

  static const _most = 3;

  @override
  Widget build(BuildContext context) {
    final checked = switch (this.checked) {
      final at? => uctTime(at),
      null => null,
    };
    final old =
        checked != null &&
        now.difference(checked).inMinutes >= 60 &&
        due.any((item) => item.work != null);
    final more = due.length - _most;
    return RidgeCard(
      padding: EdgeInsets.only(top: 13, bottom: more > 0 ? 3 : 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TileLabel(
              'Due soon',
              aside: !old
                  ? null
                  : Text(
                      campusDaysBetween(checked, now) == 0
                          ? 'Updated ${clockTime(checked)}'
                          : 'Updated ${campusDate(checked)}',
                      style: context.type.meta,
                    ),
            ),
          ),
          for (final item in due.take(_most))
            _DueRow(
              item,
              key: ValueKey(item.id),
              now: now,
              onTap: () => switch (item.work) {
                final work? => openActivity(context, work),
                null => openPersonalItem(context, store, item.id),
              },
              onDone: item.task == null ? null : () => _done(context, item),
            ),
          if (more > 0)
            Padding(
              padding: const EdgeInsets.only(left: 16 + DateLeaf.width + 14),
              child: Align(
                alignment: Alignment.centerLeft,
                child: RidgeButton(
                  label: '$more more',
                  variant: RidgeButtonStyle.quiet,
                  small: true,
                  // Its list has the coursework too.
                  onPressed: () => openTasks(context, store),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _done(BuildContext context, DueItem item) async {
    try {
      final change = await store.personal.setTaskDone(item.id, true);
      if (!context.mounted) return;
      showRidgeToast(
        context,
        '${item.title} is done',
        action: 'Undo',
        onAction: () => undoPersonalChange(context, change),
      );
    } on PersonalSaveException {
      if (!context.mounted) return;
      showRidgeToast(
        context,
        'Not saved. Check that your phone has space left, then try again.',
      );
    }
  }
}

class _DueRow extends StatelessWidget {
  const _DueRow(
    this.item, {
    super.key,
    required this.now,
    required this.onTap,
    required this.onDone,
  });

  final DueItem item;
  final DateTime now;
  final VoidCallback onTap;

  /// Null for coursework: only Amathuba can take that.
  final VoidCallback? onDone;

  String get _day {
    final days = campusDaysBetween(now, item.at);
    final weekday = campusDays[item.at.weekday - 1];
    if (item.late) {
      return switch (days) {
        0 => 'Overdue',
        -1 => 'Since yesterday',
        > -7 => 'Since $weekday',
        _ =>
          'Since ${item.at.day} '
              '${campusMonths[item.at.month - 1].substring(0, 3)}',
      };
    }
    final left = item.at.difference(now).inMinutes;
    return switch (days) {
      0 when item.timed && left < 60 => 'in $left min',
      0 => 'Today',
      1 => 'Tomorrow',
      _ => weekday,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final label = courseLabel(item.course);
    final course = label.code.isEmpty ? label.title : label.code;
    final time = item.timed && !item.late ? ' ${clockTime(item.at)}' : '';
    final pressing = item.late || campusDaysBetween(now, item.at) == 0;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final row = RidgePress(
      onTap: onTap,
      depth: .985,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            // Only the student can say that a task of theirs is done, and only
            // Amathuba can take coursework.
            if (onDone == null)
              DateLeaf(item.at, isToday: campusDaysBetween(now, item.at) == 0)
            else
              SizedBox(
                width: DateLeaf.width,
                height: 44,
                child: _Tick(
                  label: 'Mark ${item.title} as done',
                  color: item.late ? c.amber : c.ink2,
                  onTap: onDone!,
                ),
              ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: large ? 8 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.lead,
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$_day$time',
                          style: pressing ? TextStyle(color: c.amber) : null,
                        ),
                        if (course.isNotEmpty) TextSpan(text: ' · $course'),
                      ],
                    ),
                    maxLines: large ? 4 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.meta,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    // The tick is a control of its own, so only coursework reads as one line.
    return onDone == null ? MergeSemantics(child: row) : row;
  }
}

/// A full-size target around a small circle.
class _Tick extends StatelessWidget {
  const _Tick({required this.label, required this.color, required this.onTap});

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OverflowBox(
    maxWidth: 48,
    maxHeight: 48,
    child: RidgePress(
      label: label,
      onTap: onTap,
      child: SizedBox.square(
        dimension: 48,
        child: Icon(PhosphorIconsRegular.circle, size: 24, color: color),
      ),
    ),
  );
}
