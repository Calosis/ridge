import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/learning_api.dart';
import '../../data/amathuba/assignment_deadline.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'course_labels.dart';
import 'learning_course_components.dart';

/// Where the hairline of a group of [WorkRow]s starts.
const workRowInset = 82.0;

/// One activity: how long is left, what it is, and the exact deadline.
class WorkRow extends StatelessWidget {
  const WorkRow({
    super.key,
    required this.item,
    required this.now,
    required this.onTap,
    this.course,
  });

  final AmathubaActivity item;

  /// Campus time, as ClockScope gives it.
  final DateTime now;
  final AmathubaCourse? course;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = courseLabel(item.course);
    final code = course == null ? label.code : learningCourseCode(course!);
    final due = item.due;
    final late = !item.completed && due != null && uctTime(due).isBefore(now);
    return RidgeRow(
      leading: DueTile(
        due: due,
        now: now,
        done: item.completed,
        paint: course == null
            ? context.rc.coursePaint(code.isEmpty ? label.title : code)
            : coursePaintOf(context, course!),
      ),
      title: item.title,
      subtitle: [
        code.isEmpty
            ? course == null
                  ? label.title
                  : learningCourseTitle(course!)
            : code,
        if (due == null)
          'No due date'
        else if (late)
          'Was due ${inSentence(plainDeadline(due, now))}'
        else
          plainDeadline(due, now),
      ].where((part) => part.isNotEmpty).join(' · '),
      titleLines: largeText(context) ? 6 : 4,
      subtitleLines: 3,
      onTap: onTap,
    );
  }
}

/// The time left as a small painted leaf in the course's pigment. It is solid
/// when the work is due within a day, so urgency shows before it is read.
class DueTile extends StatelessWidget {
  const DueTile({
    super.key,
    required this.due,
    required this.now,
    required this.paint,
    this.done = false,
  });

  final DateTime? due;
  final DateTime now;
  final RidgePaint paint;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    if (done || due == null) {
      return _DueLeaf(
        color: done ? c.washOf(c.fynbos) : paint.wash,
        child: Icon(
          done
              ? PhosphorIconsFill.checkCircle
              : PhosphorIconsDuotone.notePencil,
          size: 25,
          color: done ? c.fynbos : paint.tone,
        ),
      );
    }

    final local = uctTime(due!);
    final late = local.isBefore(now);
    final soon = !late && local.difference(now) < const Duration(hours: 24);
    // Past work counts up from the deadline instead of down to it.
    final left = late
        ? timeLeft(now.subtract(const Duration(hours: 2)), local)
        : timeLeft(due!, now);
    return DueFigure(
      value: '${left.value}',
      // "2 d overdue" cannot be taken for two days that are left.
      short: late ? (left.unit == 'min' ? 'min' : left.unit[0]) : null,
      unit: late ? 'overdue' : left.unit,
      label: '${left.value} ${left.unit}${late ? ' overdue' : ' left'}',
      color: late
          ? c.washOf(c.signal)
          : soon
          ? paint.solid
          : paint.wash,
      ink: late
          ? c.signal
          : soon
          ? paint.onSolid
          : paint.tone,
    );
  }
}

/// A count and its unit on a painted leaf.
class DueFigure extends StatelessWidget {
  const DueFigure({
    super.key,
    required this.value,
    required this.unit,
    required this.color,
    required this.ink,
    this.short,
    this.label,
  });

  final String value;

  /// Set small beside [value] when the line under it says something else.
  final String? short;
  final String unit;

  /// For screen readers, which cannot see that the colour means overdue.
  final String? label;
  final Color color;
  final Color ink;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label ?? '$value $unit',
    excludeSemantics: true,
    child: _DueLeaf(
      color: color,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              TextSpan(
                text: value,
                children: [
                  if (short case final short?)
                    TextSpan(
                      text: '\u2009$short',
                      style: context.type.micro.copyWith(color: ink),
                    ),
                ],
              ),
              style: RidgeType.figure(23, color: ink, tabular: true),
            ),
            Text(unit, style: context.type.micro.copyWith(color: ink)),
          ],
        ),
      ),
    ),
  );
}

class _DueLeaf extends StatelessWidget {
  const _DueLeaf({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: 52,
    height: 52,
    alignment: Alignment.center,
    padding: const EdgeInsets.all(3),
    decoration: ShapeDecoration(
      color: color,
      shape: ridgeShape(RidgeRadius.control),
    ),
    child: child,
  );
}
