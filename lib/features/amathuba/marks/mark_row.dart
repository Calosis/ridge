import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../core/campus_clock.dart';
import '../../../data/amathuba/amathuba_learning.dart';
import '../../../data/personal/personal_models.dart' show campusDay;
import '../../../data/portal/student_models.dart' show uctTime;
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../course_labels.dart' show discussionPreview;
import '../learning_course_components.dart' show largeText;
import '../reading/lecturer_html.dart';
import 'mark_book.dart';
import 'mark_scene.dart' show EvenText;

bool hasFeedback(AmathubaGrade grade) => switch (grade.feedback) {
  null || '' => false,
  final feedback => !lecturerHtmlIsEmpty(feedback),
};

String titleOf(AmathubaGrade grade) =>
    grade.name.trim().isEmpty ? 'Assessment' : grade.name.trim();

/// "27 / 45", for a mark that Amathuba gives in points.
String? pointsOf(AmathubaGrade grade) {
  final value = grade.value.trim();
  return grade.percentage != null && value.contains('/')
      ? value.replaceAll(RegExp(r'\s*/\s*'), ' / ')
      : null;
}

/// "Today", "Yesterday" or "Mon 19 Oct". [now] is campus time.
String releasedOn(DateTime date, DateTime now) {
  final day = campusDay(uctTime(date));
  return switch (campusDay(now).difference(day).inDays) {
    0 => 'Today',
    1 => 'Yesterday',
    _ =>
      '${campusDays[day.weekday - 1].substring(0, 3)} ${day.day} '
          '${campusMonths[day.month - 1].substring(0, 3)}'
          '${day.year == now.year ? '' : ' ${day.year}'}',
  };
}

/// What kind of work a mark is for, where its own name says so. Everything
/// else is an answer sheet.
IconData markIcon(String name) {
  final words = name.toLowerCase();
  bool any(List<String> stems) =>
      stems.any((stem) => RegExp('\\b$stem').hasMatch(words));
  if (any(['attend', 'particip'])) return PhosphorIconsDuotone.calendarCheck;
  if (any(['test', 'exam', 'quiz'])) return PhosphorIconsDuotone.exam;
  if (any(['present', 'oral', 'group', 'discuss'])) {
    return PhosphorIconsDuotone.usersThree;
  }
  if (any(['essay', 'journal', 'report', 'case stud', 'review'])) {
    return PhosphorIconsDuotone.article;
  }
  if (any(['assign', 'homework', 'project', 'problem', 'worksheet'])) {
    return PhosphorIconsDuotone.notePencil;
  }
  if (any(['prac', 'lab', 'tut'])) return PhosphorIconsDuotone.clipboardText;
  return PhosphorIconsDuotone.exam;
}

/// One released mark: what for, when, and how much. The numbers stand in one
/// column down the whole list, exactly as Amathuba gives them.
class MarkRow extends StatelessWidget {
  const MarkRow({
    super.key,
    required this.mark,
    required this.color,
    required this.now,
    this.fresh = false,
    this.selected = false,
    this.within = false,
    required this.onTap,
  });

  final BookMark mark;

  /// The tone of the course's paint.
  final Color color;

  /// Campus time.
  final DateTime now;
  final bool fresh;

  /// Open beside the list.
  final bool selected;

  /// It stands under the part of the course that it counts in.
  final bool within;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final grade = mark.grade;
    final large = largeText(context);
    final facts = [
      if (mark.date case final date?) releasedOn(date, now),
      if (mark.weight case final weight?) 'Counts ${percentText(weight)}',
    ].join(' · ');
    return MarkRowFrame(
      icon: within ? null : markIcon(grade.name),
      color: color,
      selected: selected,
      onTap: onTap,
      figure: MarkFigure(grade, large: large, size: within ? 20 : 22),
      children: [
        EvenText(titleOf(grade), style: within ? type.body : type.lead),
        if (fresh || facts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Wrap(
              spacing: RidgeSpace.s,
              runSpacing: RidgeSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (fresh) RidgeTag('New', color: color),
                if (facts.isNotEmpty) Text(facts, style: type.meta),
              ],
            ),
          ),
        if (hasFeedback(grade))
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: _Said(discussionPreview(grade.feedback!)),
          ),
      ],
    );
  }
}

/// The first words of the feedback, so that nobody has to look for it.
class _Said extends StatelessWidget {
  const _Said(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Icon(
          PhosphorIconsFill.envelopeSimple,
          size: 14,
          color: context.rc.ink2,
          semanticLabel: 'With feedback',
        ),
      ),
      Expanded(
        child: Text(
          words.isEmpty ? 'With feedback' : words,
          maxLines: largeText(context) ? 3 : 1,
          overflow: TextOverflow.ellipsis,
          style: context.type.meta.copyWith(color: context.rc.ink),
        ),
      ),
    ],
  );
}

/// The mark itself: "60%" with "27 / 45" under it, or the word it was given.
class MarkFigure extends StatelessWidget {
  const MarkFigure(this.grade, {super.key, this.large = false, this.size = 24});

  final AmathubaGrade grade;

  /// It has a line of its own.
  final bool large;
  final double size;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final percentage = grade.percentage;
    final value = grade.value.trim();
    if (percentage == null) {
      final open = value.isEmpty || value == 'Not released';
      final short = value.length <= 4;
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: large ? double.infinity : 104),
        child: Text(
          value.isEmpty ? 'Not released' : value,
          textAlign: large ? TextAlign.start : TextAlign.end,
          style: open
              ? type.meta
              : short
              ? type.figure(size)
              : type.label,
        ),
      );
    }
    final points = pointsOf(grade);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: large
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(percentText(percentage), style: type.figure(size, tabular: true)),
        if (points != null) Text(points, style: type.meta),
      ],
    );
  }
}

/// A row with a picture, words and a figure on the right. Under large text the
/// figure stands below the words.
class MarkRowFrame extends StatelessWidget {
  const MarkRowFrame({
    super.key,
    required this.icon,
    required this.color,
    required this.children,
    required this.onTap,
    this.figure,
    this.selected = false,
  });

  /// Where the hairline of a group of these begins.
  static const inset = 70.0;

  /// Null for a row that belongs to the one above it.
  final IconData? icon;
  final Color color;
  final List<Widget> children;
  final Widget? figure;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final large = largeText(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ...children,
        if (large && figure != null)
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.xs),
            child: figure,
          ),
      ],
    );
    return Semantics(
      container: true,
      selected: selected ? true : null,
      child: RidgePress(
        onTap: onTap,
        depth: .985,
        child: AnimatedContainer(
          duration: context.motion(RidgeMotion.quick),
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          decoration: ShapeDecoration(
            color: c.neutralFill.withValues(
              alpha: selected ? c.neutralFill.a : 0,
            ),
            shape: ridgeShape(RidgeRadius.control),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              // A small phone, or the list beside an open mark. The names need
              // the room more than the arrow does.
              final narrow = box.maxWidth < 270 && !large;
              return Row(
                children: [
                  if (icon case final icon?) ...[
                    RidgeGlyph(icon, color: color, size: narrow ? 40 : 44),
                    const SizedBox(width: 12),
                  ] else if (!large)
                    SizedBox(width: narrow ? 52 : inset - 14),
                  Expanded(child: words),
                  if (!large && figure != null) ...[
                    SizedBox(width: narrow ? RidgeSpace.s : 10),
                    figure!,
                  ],
                  if (!narrow) ...[
                    const SizedBox(width: 6),
                    Icon(
                      PhosphorIconsRegular.caretRight,
                      size: 16,
                      color: c.ink3,
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
