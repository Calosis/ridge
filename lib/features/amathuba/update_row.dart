import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/learning_api.dart';
import '../../core/campus_clock.dart';
import '../../data/amathuba/assignment_deadline.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/landscape/subjects/subject_piece.dart';
import '../../ui/ridge_components.dart';
import 'course_labels.dart';
import 'learning_course_components.dart';
import 'marks/mark_book.dart' show percentText;
import 'news/news_plan.dart' show isBareNumber;
import 'news/whole_words.dart';

/// Where the hairline of a group of [UpdateRow]s starts.
const updateRowInset = 82.0;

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
  final value = grade.value.trim();
  if (isBareNumber(value)) return 'Mark: $value';
  return percentage != null &&
          percentText(percentage) == value.replaceAll(' ', '')
      ? null
      : value;
}

/// The picture of its course is as large as the one of a piece of work, so that
/// both stand in line on a page that has both.
const _picture = 52.0;

/// What kind of thing [update] is, in words. Null when Amathuba only sent a
/// message, which then says it itself.
String? updateKind(AmathubaUpdate update) => update.gradeId != null
    ? 'New mark'
    : update.announcementId != null
    ? 'Announcement'
    : null;

IconData updateIcon(AmathubaUpdate update) => update.gradeId != null
    ? PhosphorIconsDuotone.exam
    : update.announcementId != null
    ? PhosphorIconsDuotone.megaphoneSimple
    : PhosphorIconsDuotone.fileText;

/// One thing that happened in a course: the picture of the course, what it is
/// about, and what kind of thing it is. What is new stands out by its weight
/// and one dot. A mark that has loaded shows itself as a ring.
class UpdateRow extends StatelessWidget {
  const UpdateRow({
    super.key,
    required this.update,
    required this.now,
    this.grade,
    this.isNew = false,
    this.showCourse = true,
    this.onTap,
  });

  final AmathubaUpdate update;

  /// Campus time, as ClockScope gives it.
  final DateTime now;

  /// The mark behind a grade alert, once it has loaded.
  final AmathubaGrade? grade;
  final bool isNew;

  /// Off inside a course, where the picture of the course would be the same in
  /// each row. The kind of thing has one then.
  final bool showCourse;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc, type = context.type;
    final course = courseLabel(update.course);
    final seed = course.code.isEmpty ? course.title : course.code;
    final date = update.date;
    final grade = this.grade;
    final large = largeText(context);
    // "23 / 37", or a day and its time, stay together. Large text has no room
    // for that, and then breaks between them and never inside "23:37".
    String together(String text) =>
        large ? text : text.replaceAll(' ', '\u00A0');
    final detail = grade == null ? null : markDetail(grade);
    final meta = [
      if (detail != null) detail.contains('/') ? together(detail) : detail,
      if (showCourse && seed.isNotEmpty) seed,
      if (grade == null) ?updateKind(update),
      if (date != null) together(plainDeadline(date, now)),
    ].join(' · ');
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (grade != null || !showCourse) ...[
            MarkBadge(
              percentage: grade?.percentage,
              color: c.course(seed),
              icon: updateIcon(update),
            ),
            const SizedBox(width: 14),
          ] else if (SubjectPiece.fits(context)) ...[
            SubjectPiece(seed, size: _picture),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WholeWords(
                  grade?.name ?? update.message,
                  style: type.body.copyWith(
                    height: type.lead.height,
                    fontWeight: isNew || grade != null
                        ? type.lead.fontWeight
                        : null,
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  WholeWords(meta, style: type.meta),
                ],
              ],
            ),
          ),
          if (isNew) ...[const SizedBox(width: 10), const NewDot()],
          if (onTap != null) ...[
            const SizedBox(width: 8),
            Icon(PhosphorIconsRegular.caretRight, size: 16, color: c.ink3),
          ],
        ],
      ),
    );
    // One stop for a screen reader.
    if (onTap == null) return Semantics(container: true, child: content);
    return Semantics(
      container: true,
      child: RidgePress(onTap: onTap, depth: .985, child: content),
    );
  }
}

/// On what came since the last visit and wasn't opened yet.
class NewDot extends StatelessWidget {
  const NewDot({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'New',
    child: Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(shape: BoxShape.circle, color: context.rc.link),
    ),
  );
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

  static const _size = _picture;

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
                  // Never rounded: 52.5% is not 53.
                  percentText(percentage!),
                  style: context.type.figure(_size * .36),
                ),
              ),
            ),
          ),
  );
}
