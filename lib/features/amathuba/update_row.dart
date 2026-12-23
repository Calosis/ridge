import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/learning_api.dart';
import '../../core/campus_clock.dart';
import '../../data/amathuba/assignment_deadline.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'course_labels.dart';
import 'learning_course_components.dart';

/// Where the hairline of a group of [UpdateRow]s starts.
const updateRowInset = 74.0;

/// "Saturday 7 November". [local] is campus time.
String dayName(DateTime local, {bool short = false}) {
  final day = campusDays[local.weekday - 1];
  final month = campusMonths[local.month - 1];
  return short
      ? '${day.substring(0, 3)} ${local.day} ${month.substring(0, 3)}'
      : '$day ${local.day} $month';
}

/// A mark can be announced twice, when it is released and when it changes.
/// Keeps the first of each, so [updates] should start with the newest.
List<AmathubaUpdate> distinctUpdates(Iterable<AmathubaUpdate> updates) {
  final grades = <String>{};
  return [
    for (final update in updates)
      if (update.gradeId == null || grades.add(update.gradeId!)) update,
  ];
}

/// The mark in words, unless the ring beside it already says exactly that.
String? markDetail(AmathubaGrade grade) {
  final percentage = grade.percentage;
  return percentage != null &&
          percentage == percentage.roundToDouble() &&
          grade.value.trim().endsWith('%')
      ? null
      : grade.value;
}

/// One thing that happened in a course. A released mark shows itself as a ring;
/// everything else shows what kind of thing it is, in the course's pigment.
class UpdateRow extends StatelessWidget {
  const UpdateRow({
    super.key,
    required this.update,
    required this.now,
    this.grade,
    this.isNew = false,
    this.showCourse = true,
    this.timeOnly = false,
    this.selected = false,
    this.onTap,
  });

  final AmathubaUpdate update;

  /// Campus time, as ClockScope gives it.
  final DateTime now;

  /// The mark behind a grade alert, once it has loaded.
  final AmathubaGrade? grade;
  final bool isNew;
  final bool showCourse;

  /// Under a heading that already names the day.
  final bool timeOnly;

  /// Open beside the list.
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final course = courseLabel(update.course);
    final tone = c.course(course.code.isEmpty ? course.title : course.code);
    final date = update.date;
    final grade = this.grade;
    final where = course.code.isEmpty ? course.title : course.code;
    final meta = [
      if (grade != null) ?markDetail(grade),
      if (showCourse && where.isNotEmpty) where,
      if (date != null)
        timeOnly
            ? plainDeadline(date, now).split(', ').last
            : plainDeadline(date, now),
    ].join(' · ');
    return RidgeRow(
      leading: MarkBadge(
        percentage: grade?.percentage,
        color: tone,
        icon: update.gradeId != null
            ? PhosphorIconsDuotone.exam
            : update.announcementId != null
            ? PhosphorIconsDuotone.megaphoneSimple
            : PhosphorIconsDuotone.fileText,
      ),
      title: grade?.name ?? update.message,
      subtitle: meta,
      titleLines: largeText(context) ? 5 : 3,
      subtitleLines: 3,
      selected: selected,
      trailing: isNew || onTap != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              spacing: RidgeSpace.s,
              children: [
                if (isNew)
                  Semantics(
                    label: 'New',
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.link,
                      ),
                    ),
                  ),
                if (onTap != null)
                  Icon(
                    PhosphorIconsRegular.caretRight,
                    size: 16,
                    color: c.ink3,
                  ),
              ],
            )
          : null,
      onTap: onTap,
    );
  }
}

/// A mark as a small ring, or [icon] while there is no percentage to draw.
class MarkBadge extends StatelessWidget {
  const MarkBadge({
    super.key,
    required this.percentage,
    required this.color,
    this.icon = PhosphorIconsDuotone.exam,
  });

  final double? percentage;
  final Color color;
  final IconData icon;

  static const _size = 44.0;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
    child: percentage == null
        ? RidgeGlyph(icon, color: color, size: _size)
        : RidgeRing(
            key: const ValueKey('ring'),
            progress: percentage! / 100,
            color: color,
            size: _size,
            stroke: _size * .1,
            child: Padding(
              padding: const EdgeInsets.all(_size * .16),
              child: FittedBox(
                child: Text(
                  '${percentage!.round()}',
                  semanticsLabel: '${percentage!.round()}%',
                  style: context.type.figure(_size * .36),
                ),
              ),
            ),
          ),
  );
}
