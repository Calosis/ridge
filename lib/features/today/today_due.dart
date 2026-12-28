import 'package:flutter/services.dart';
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
class DueTile extends StatefulWidget {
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

  @override
  State<DueTile> createState() => _DueTileState();
}

class _DueTileState extends State<DueTile> {
  static const _most = 3;

  /// Just ticked off, by their place in the list. They stay until the tick is
  /// drawn, so that one sees what one did.
  final _done = <int, DueItem>{};

  CampusStore get store => widget.store;
  DateTime get now => widget.now;

  /// What is due, with those that are on their way out.
  List<DueItem> get _rows {
    final rows = widget.due.take(_most).toList();
    for (final MapEntry(key: at, value: item) in _done.entries) {
      // Until it is saved, and after "Undo", it is still among them.
      if (widget.due.any((due) => due.id == item.id)) continue;
      rows.insert(at.clamp(0, rows.length), item);
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final due = widget.due;
    final checked = switch (widget.checked) {
      final at? => uctTime(at),
      null => null,
    };
    final old =
        checked != null &&
        now.difference(checked).inMinutes >= 60 &&
        due.any((item) => item.work != null);
    final more = due.length - _most;
    final rows = _rows;
    return RidgeCard(
      padding: EdgeInsets.only(
        top: TileFrame.padding.top,
        bottom: more > 0 ? RidgeSpace.s : TileFrame.inside - _DueRow.above,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: TileFrame.inside),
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
          RidgeResize(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, item) in rows.indexed)
                  _DueRow(
                    item,
                    key: ValueKey(item.id),
                    now: now,
                    onTap: () => switch (item.work) {
                      final work? => openActivity(context, work),
                      null => openPersonalItem(context, store, item.id),
                    },
                    onDone: item.task == null
                        ? null
                        : () => _finish(context, item, i),
                    done: _isDone(item),
                    onGone: () => _forget(item),
                  ),
              ],
            ),
          ),
          if (more > 0)
            Padding(
              padding: EdgeInsets.only(left: _DueRow.wordsAt(context)),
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

  bool _isDone(DueItem item) => _done.values.any((done) => done.id == item.id);

  void _forget(DueItem item) {
    if (mounted) {
      setState(() => _done.removeWhere((_, done) => done.id == item.id));
    }
  }

  Future<void> _finish(BuildContext context, DueItem item, int at) async {
    if (_isDone(item)) return;
    HapticFeedback.lightImpact();
    if (!context.reduceMotion) setState(() => _done[at] = item);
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
      _forget(item);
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
    required this.done,
    required this.onGone,
  });

  final DueItem item;
  final DateTime now;
  final VoidCallback onTap;

  /// Null for coursework: only Amathuba can take that.
  final VoidCallback? onDone;

  /// Whether it was just ticked off. Then [onGone] follows, once that is drawn.
  final bool done;
  final VoidCallback onGone;

  /// Over and under every row, and where its words begin.
  static const above = 10.0;
  static double wordsAt(BuildContext context) =>
      TileFrame.inside + DateLeaf.widthIn(context) + RidgeSpace.l;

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
        padding: const EdgeInsets.symmetric(
          horizontal: TileFrame.inside,
          vertical: above,
        ),
        child: Row(
          children: [
            // Only the student can say that a task of theirs is done, and only
            // Amathuba can take coursework.
            if (onDone == null)
              DateLeaf(item.at, isToday: campusDaysBetween(now, item.at) == 0)
            else
              SizedBox(
                width: DateLeaf.widthIn(context),
                height: 44,
                child: _Tick(
                  label: 'Mark ${item.title} as done',
                  color: item.late ? c.amber : c.ink2,
                  onTap: onDone!,
                  done: done,
                  onDrawn: onGone,
                ),
              ),
            const SizedBox(width: RidgeSpace.l),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: large ? 8 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: done
                        ? context.type.lead.copyWith(
                            color: c.ink3,
                            decoration: TextDecoration.lineThrough,
                          )
                        : context.type.lead,
                  ),
                  const SizedBox(height: 2),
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

/// A full-size target around a small circle. A tick lands in it when it is
/// [done].
class _Tick extends StatelessWidget {
  const _Tick({
    required this.label,
    required this.color,
    required this.onTap,
    required this.done,
    required this.onDrawn,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool done;
  final VoidCallback onDrawn;

  static const _size = 24.0;

  @override
  Widget build(BuildContext context) => OverflowBox(
    minWidth: 0,
    maxWidth: 48,
    maxHeight: 48,
    child: RidgePress(
      label: label,
      onTap: onTap,
      depth: .85,
      child: SizedBox.square(
        dimension: 48,
        child: !done
            ? Icon(PhosphorIconsRegular.circle, size: _size, color: color)
            : TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 700),
                onEnd: onDrawn,
                builder: (context, t, child) => Transform.scale(
                  scale: RidgeMotion.settle.transform((t * 2.4).clamp(0, 1)),
                  child: child,
                ),
                child: Icon(
                  PhosphorIconsFill.checkCircle,
                  size: _size,
                  color: context.rc.link,
                ),
              ),
      ),
    ),
  );
}
