import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../core/week/week_ahead.dart';
import '../../data/personal/personal_models.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../personal/personal_words.dart' show dayInSentence;
import '../personal/task_row.dart';
import '../schedule/schedule_agenda.dart';
import 'week_rows.dart';

/// What comes first in a week, a deadline, a task, a test or an exam, and when
/// there is time for it. The others stand under their days.
class WeekFirst extends StatelessWidget {
  const WeekFirst({
    super.key,
    required this.week,
    required this.now,
    required this.onDue,
    required this.onEvent,
    required this.onDone,
    required this.onPlan,
    required this.onAmathuba,
  });

  final WeekAhead week;

  /// Campus time.
  final DateTime now;
  final OpenDue onDue;
  final OpenEvent onEvent;
  final void Function(PersonalTask task, bool done) onDone;

  /// Keeps the free time for it.
  final void Function(FreeTime free, String title) onPlan;
  final VoidCallback onAmathuba;

  /// Whether there is anything to show at the campus time [now].
  static bool has(WeekAhead week, DateTime now) =>
      week.work == WeekPart.missing || _first(week, now) != null;

  /// The nearest of them that is still ahead.
  static ({DateTime at, Object item})? _first(WeekAhead week, DateTime now) =>
      ([
        for (final item in week.due) (at: uctTime(item.due!), item: item),
        for (final event
            in week.of(AgendaKind.test).followedBy(week.of(AgendaKind.exam)))
          if (uctTime(event.end ?? event.start!).isAfter(now))
            (at: uctTime(event.start!), item: event),
      ]..sort((a, b) => a.at.compareTo(b.at))).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final first = _first(week, now);
    final free = first == null ? null : week.freeBetween(now, first.at);
    return RidgeCard(
      padding: const EdgeInsets.fromLTRB(10, 4, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (first case (:final item, :final at))
            WeekDated(
              day: item is TaskItem ? item.day! : dateOnly(at),
              now: now,
              first: true,
              children: [_line(item)],
            ),
          if (free != null)
            _Free(
              free,
              now: now,
              onPlan: () => onPlan(free, switch (first!.item) {
                TaskItem(:final task?) => task.title,
                TaskItem(:final work?) => work.title,
                final StudentEvent event => eventTitle(event),
                _ => '',
              }),
            ),
          if (week.work == WeekPart.missing)
            _Missing(first: first == null, onAmathuba: onAmathuba),
        ],
      ),
    );
  }

  Widget _line(Object item) => switch (item) {
    TaskItem(:final work?) => CourseworkRow(
      work: work,
      onOpen: () => onDue(item),
    ),
    TaskItem(:final task?) => TaskRow(
      task: task,
      now: now,
      onDone: (done) => onDone(task, done),
      onOpen: () => onDue(item),
    ),
    final StudentEvent event => WeekSitting(
      event,
      onOpen: () => onEvent(event),
    ),
    _ => const SizedBox.shrink(),
  };
}

/// How far Amathuba's list reaches into [week]. Null when it is all there.
String? workReach(WeekAhead week) {
  final until = week.workUntil;
  if (week.work != WeekPart.partly || until == null) return null;

  final day = campusDays[uctTime(until).weekday - 1];
  return 'Amathuba may list more for $day${day == 'Sunday' ? '' : ' and after'}';
}

/// Deadlines that nobody could read are missing, and not nothing.
class _Missing extends StatelessWidget {
  const _Missing({required this.first, required this.onAmathuba});

  final bool first;
  final VoidCallback onAmathuba;

  @override
  Widget build(BuildContext context) => _Foot(
    first: first,
    icon: PhosphorIconsRegular.cloudSlash,
    words: 'Your deadlines from Amathuba aren’t here yet.',
    action: 'Open Amathuba',
    onTap: onAmathuba,
  );
}

class _Free extends StatelessWidget {
  const _Free(this.free, {required this.now, required this.onPlan});

  final FreeTime free;
  final DateTime now;
  final VoidCallback onPlan;

  @override
  Widget build(BuildContext context) => _Foot(
    icon: PhosphorIconsRegular.hourglassMedium,
    words:
        'You’re free ${dayInSentence(dateOnly(free.start), now)} from '
        '${clockTime(free.start)} to ${clockTime(free.end)}.',
    action: 'Plan time for it',
    onTap: onPlan,
  );
}

/// A line under the list that offers one thing to do.
class _Foot extends StatelessWidget {
  const _Foot({
    required this.icon,
    required this.words,
    required this.action,
    required this.onTap,
    this.first = false,
  });

  final IconData icon;
  final String words, action;
  final VoidCallback onTap;
  final bool first;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: first ? null : Border(top: BorderSide(color: context.rc.line)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 46,
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 22, color: context.rc.ink2),
            ),
          ),
          const SizedBox(width: RidgeSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(words, style: context.type.body),
                RidgeButton(
                  label: action,
                  variant: RidgeButtonStyle.quiet,
                  small: true,
                  onPressed: onTap,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
