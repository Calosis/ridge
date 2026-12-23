import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../data/amathuba/amathuba_activity.dart';
import '../../data/personal/personal_models.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../amathuba/course_labels.dart';
import 'personal_words.dart';

/// Some lines of the diary, under their date in the margin.
class DiaryDay extends StatelessWidget {
  const DiaryDay({
    super.key,
    required this.margin,
    required this.label,
    required this.children,
    this.first = false,
  });

  /// A date, such as [DiaryDate], or a word.
  final Widget margin;

  /// The whole date, for screen readers and for text too large for a margin.
  final String label;
  final List<Widget> children;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final lines = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: context.rc.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Semantics(
                      header: true,
                      child: Text(label, style: context.type.heading),
                    ),
                  ),
                  lines,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    label: label,
                    excludeSemantics: true,
                    child: Container(
                      width: 50,
                      constraints: const BoxConstraints(minHeight: 56),
                      alignment: Alignment.topLeft,
                      padding: const EdgeInsets.only(top: 7),
                      child: margin,
                    ),
                  ),
                  Expanded(child: lines),
                ],
              ),
      ),
    );
  }
}

/// The day of the month over its weekday, or over its month when it is further
/// off. The sun stands beside today.
class DiaryDate extends StatelessWidget {
  const DiaryDate(this.day, {super.key, required this.now});

  /// A campus date.
  final DateTime day;
  final DateTime now;

  static String labelOf(DateTime day, DateTime now) {
    final name = dueDayWords(day, now), date = dayWords(day, now);
    return name == 'Today' || name == 'Tomorrow' ? '$name, $date' : date;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final away = day.difference(campusDay(now)).inDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${day.day}', style: context.type.figure(28)),
            if (away == 0)
              Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.only(left: 5),
                decoration: BoxDecoration(shape: BoxShape.circle, color: c.sun),
              ),
          ],
        ),
        Text(
          away == 0
              ? 'Today'
              : (away < 7
                        ? campusDays[day.weekday - 1]
                        : campusMonths[day.month - 1])
                    .substring(0, 3),
          style: context.type.meta,
        ),
      ],
    );
  }
}

/// A task: tick it on the left, or open it to change it.
class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.now,
    required this.onDone,
    required this.onOpen,
  });

  final PersonalTask task;

  /// Campus time.
  final DateTime now;
  final ValueChanged<bool> onDone;
  final VoidCallback onOpen;

  /// The day is in the margin, so only a late or a finished task repeats it.
  String get _detail {
    final late = task.isLate(campusInstant(now));
    return [
      if (late) 'Due ${dayInSentence(task.dueDay!, now)}',
      if (task.isDone)
        'Done ${dayInSentence(campusDay(uctTime(task.done!)), now)}',
      if (task.courseCode.isNotEmpty) task.courseCode,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final late = task.isLate(campusInstant(now));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          checked: task.isDone,
          child: RidgePress(
            label: '${task.title}, done',
            haptic: true,
            onTap: () => onDone(!task.isDone),
            child: SizedBox(
              width: 44,
              height: 48,
              child: Align(
                alignment: const Alignment(-.4, 0),
                child: _Tick(done: task.isDone, late: late),
              ),
            ),
          ),
        ),
        Expanded(
          child: RidgePress(
            depth: .985,
            onTap: onOpen,
            child: _Line(
              title: task.title,
              detail: _detail,
              detailColor: late ? c.amber : null,
              time: task.dueTime == null ? null : clockOf(task.dueTime!),
              struck: task.isDone,
              mark: task.remind == null || task.isDone
                  ? null
                  : PhosphorIconsRegular.bell,
              markLabel: 'Reminder set',
            ),
          ),
        ),
      ],
    );
  }
}

/// Coursework: the mark of its course where a task has its circle, and a way
/// to Amathuba.
class CourseworkRow extends StatelessWidget {
  const CourseworkRow({super.key, required this.work, required this.onOpen});

  final AmathubaActivity work;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final label = courseLabel(work.course);
    final course = label.code.isEmpty ? label.title : label.code;
    final due = uctTime(work.due!);
    return RidgePress(
      depth: .985,
      onTap: onOpen,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            height: 48,
            child: Align(
              alignment: const Alignment(-.2, 0),
              child: RidgeCourseMark(course, size: 32),
            ),
          ),
          Expanded(
            child: _Line(
              title: work.title,
              detail: [if (course.isNotEmpty) course, 'Amathuba'].join(' · '),
              time: clockOf(due.hour * 60 + due.minute),
              mark: PhosphorIconsRegular.caretRight,
              markLabel: 'Opens Amathuba',
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.title,
    required this.detail,
    required this.time,
    this.detailColor,
    this.struck = false,
    this.mark,
    this.markLabel,
  });

  final String title;
  final String detail;
  final Color? detailColor;
  final String? time;
  final bool struck;
  final IconData? mark;
  final String? markLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final below = [
      // Beside large words there is no room for a time.
      if (large) ?time,
      if (detail.isNotEmpty) detail,
    ].join(' · ');
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: context.reduceMotion
                        ? Duration.zero
                        : RidgeMotion.standard,
                    style: context.type.lead.copyWith(
                      color: struck ? c.ink2 : null,
                      decoration: struck
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      decorationColor: c.ink2,
                    ),
                    child: Text(title),
                  ),
                  if (below.isNotEmpty)
                    Text(
                      below,
                      style: context.type.meta.copyWith(color: detailColor),
                    ),
                ],
              ),
            ),
            if (time != null || mark != null) ...[
              const SizedBox(width: RidgeSpace.m),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 3,
                children: [
                  if (time != null && !large)
                    Text(time!, style: context.type.figure(17, tabular: true)),
                  if (mark != null)
                    Icon(
                      mark,
                      size: 15,
                      color: c.ink3,
                      semanticLabel: markLabel,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Tick extends StatelessWidget {
  const _Tick({required this.done, required this.late});

  final bool done;
  final bool late;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return AnimatedSwitcher(
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
      switchInCurve: RidgeMotion.settle,
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: Tween(begin: .6, end: 1.0).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: Icon(
        done ? PhosphorIconsFill.checkCircle : PhosphorIconsRegular.circle,
        key: ValueKey(done),
        size: 24,
        color: done
            ? c.fynbos
            : late
            ? c.amber
            : c.ink2,
      ),
    );
  }
}
