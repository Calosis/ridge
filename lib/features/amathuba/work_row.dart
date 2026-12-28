import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/learning_api.dart';
import '../../core/campus_clock.dart' show campusDays;
import '../../data/amathuba/assignment_deadline.dart';
import '../../data/portal/student_models.dart' show hhmm, uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/landscape/subjects/subject_piece.dart';
import '../../ui/ridge_components.dart';
import '../campus_info/date_leaf.dart';
import 'assignments/work_picture.dart' show measureWords;
import 'course_labels.dart';
import 'learning_course_components.dart';

/// Where the hairline of a group of [WorkRow]s starts, and of one by days.
const workRowInset = 82.0, workDayInset = 76.0;

/// One activity: when it is due, what it is, and which course it is for.
class WorkRow extends StatelessWidget {
  const WorkRow({
    super.key,
    required this.item,
    required this.now,
    required this.onTap,
    this.course,
    this.dated,
  });

  final AmathubaActivity item;

  /// Campus time, as ClockScope gives it.
  final DateTime now;
  final AmathubaCourse? course;
  final VoidCallback? onTap;

  /// True for the day before it, in a list by days. Several on one day share
  /// the leaf of the first, and are false. Null for the time that is left.
  final bool? dated;

  /// What a course is recognised by: its code, or its name without one.
  static String seedOf(AmathubaActivity item, [AmathubaCourse? course]) {
    if (course != null) return courseSeed(course);
    final label = courseLabel(item.course);
    return label.code.isEmpty ? label.title : label.code;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final due = item.due;
    final late = !item.completed && due != null && uctTime(due).isBefore(now);
    final quiet = item.completed || late;
    final large = largeText(context);
    final seed = seedOf(item, course);
    final when = due == null
        ? 'No due date'
        : late
        ? 'Was due ${inSentence(plainDeadline(due, now))}'
        : _when(due);
    final pictured = seed.isNotEmpty && SubjectPiece.fits(context);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: LayoutBuilder(
        builder: (context, box) {
          // In a narrow column the words need the room of the picture.
          final picture = pictured && box.maxWidth >= 284;
          final leaf = dated == null ? 52.0 : DateLeaf.widthIn(context);
          final room = box.maxWidth - leaf - 14 - (picture ? 58 : 0);
          // Course and time break as they are, not anywhere.
          final broken =
              late ||
              measureWords(
                    context,
                    TextSpan(text: '$seed · $when', style: context.type.meta),
                    width: double.infinity,
                  ).width >
                  room;
          return Row(
            children: [
              if (dated case final shown?)
                WorkLeaf(due, now: now, over: quiet, shown: shown)
              else
                DueTile(
                  due: due,
                  now: now,
                  done: item.completed,
                  paint: context.rc.coursePaint(seed),
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: large ? 8 : 4,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.lead.copyWith(
                        color: item.completed ? c.ink2 : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          if (seed.isNotEmpty)
                            TextSpan(text: broken ? '$seed\n' : '$seed · '),
                          // The leaf with the time left says so itself.
                          if (late && dated != null)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 5),
                                child: Icon(
                                  PhosphorIconsFill.warning,
                                  size: 14,
                                  color: c.amber,
                                ),
                              ),
                            ),
                          TextSpan(
                            text: when,
                            style: quiet || due == null
                                ? null
                                : TextStyle(color: c.ink),
                          ),
                        ],
                      ),
                      maxLines: large ? 5 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.meta,
                    ),
                  ],
                ),
              ),
              if (picture) ...[
                const SizedBox(width: RidgeSpace.m),
                SubjectPiece(seed, size: 46),
              ],
            ],
          );
        },
      ),
    );
    return Semantics(
      container: true,
      child: onTap == null
          ? content
          : RidgePress(onTap: onTap, depth: .985, child: content),
    );
  }

  String _when(DateTime due) {
    final plain = plainDeadline(due, now);
    // The leaf has the day of the month already.
    return RegExp(r'^\d').hasMatch(plain) && dated != null
        ? '${campusDays[uctTime(due).weekday - 1]}, ${hhmm(due)}'
        : plain;
  }
}

/// The day on which something is due, as a leaf of the calendar, with the sun
/// on today's. Without a date it is an empty leaf.
class WorkLeaf extends StatelessWidget {
  const WorkLeaf(
    this.due, {
    super.key,
    required this.now,
    this.over = false,
    this.shown = true,
  });

  final DateTime? due;
  final DateTime now;

  /// Past, handed in or completed.
  final bool over;

  /// Its place is kept when the row before it has the same day.
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final wide = DateLeaf.widthIn(context);
    final due = this.due;
    if (due == null) {
      return SizedBox(
        width: wide,
        child: Center(
          child: Icon(
            PhosphorIconsDuotone.calendarBlank,
            size: 27,
            color: context.rc.ink3,
          ),
        ),
      );
    }
    final day = uctTime(due);
    return Semantics(
      label: plainDay(due, now),
      excludeSemantics: true,
      child: !shown
          ? SizedBox(width: wide, height: 44)
          : DateLeaf(
              day,
              isOver: over,
              isToday: !over && DateUtils.isSameDay(day, now),
            ),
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
