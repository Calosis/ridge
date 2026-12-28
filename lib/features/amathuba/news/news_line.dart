import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/learning_api.dart';
import '../../../data/portal/student_models.dart' show hhmm;
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/post/post_paper.dart';
import '../../../ui/ridge_components.dart';
import '../course_labels.dart';
import '../learning_course_components.dart' show largeText;
import '../marks/mark_book.dart' show percentText;
import '../marks/mark_row.dart' show titleOf;
import 'news_plan.dart';
import 'whole_words.dart';

/// One piece of news on a sheet with others. What it is can be seen at its
/// beginning: an envelope, the mark itself, or a folder. The envelope is sealed
/// until somebody opens it.
class NewsLine extends StatelessWidget {
  const NewsLine({
    super.key,
    required this.update,
    required this.now,
    required this.isNew,
    required this.onOpen,
    this.grade,
    this.showCourse = true,
    this.underDay = false,
    this.arrow = false,
    this.selected = false,
  });

  final AmathubaUpdate update;

  /// Campus time.
  final DateTime now;
  final bool isNew;

  /// Null when there is nothing more to read.
  final VoidCallback? onOpen;

  /// The mark, if it has loaded.
  final AmathubaGrade? grade;

  /// Off where the page already says which course all of this is from.
  final bool showCourse;

  /// Under a heading that names the day, so this only adds the time.
  final bool underDay;

  /// Among lines that don't all open.
  final bool arrow;

  /// Open beside the list.
  final bool selected;

  /// Of what stands in front of the words. A mark is the widest.
  static const _front = 58.0;

  /// Where the words begin, for a hairline between two lines.
  static double inset(BuildContext context) =>
      largeText(context) ? 20 : 20 + _front + RidgeSpace.m;

  @override
  Widget build(BuildContext context) {
    final c = context.rc, type = context.type;
    final course = courseLabel(update.course);
    final seed = course.code.isEmpty ? course.title : course.code;
    final kind = NewsKind.of(update);
    final grade = this.grade;
    final percentage = grade?.percentage;
    final title = grade == null ? newsTitle(update) : titleOf(grade);
    // A mark that is no percentage stands in words.
    final value = percentage == null ? givenMark(grade) : '';
    final facts = [
      if (isBareNumber(value)) 'Mark: $value' else if (value.isNotEmpty) value,
      if (showCourse && seed.isNotEmpty) seed,
      if (update.date case final date?)
        underDay ? hhmm(date) : newsDay(date, now),
    ].join(' · ');

    final front = percentage != null
        ? Text(percentText(percentage), style: type.figure(26))
        : PostPiece(
            kind: kind == NewsKind.letter ? PostKind.letter : PostKind.folder,
            pigment: c.coursePaint(seed).solid,
            sealed: isNew,
            marked: kind == NewsKind.mark,
          );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WholeWords(
          title,
          style: isNew || percentage != null
              ? type.lead
              : type.body.copyWith(height: type.lead.height),
        ),
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 2),
          WholeWords(facts, style: type.meta),
        ],
      ],
    );
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: largeText(context)
          // Large words get the full width.
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FittedBox(fit: BoxFit.scaleDown, child: front),
                ),
                const SizedBox(height: RidgeSpace.s),
                words,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _front,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: front,
                  ),
                ),
                const SizedBox(width: RidgeSpace.m),
                Expanded(child: words),
                if (arrow && onOpen != null) ...[
                  const SizedBox(width: RidgeSpace.s),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      PhosphorIconsRegular.caretRight,
                      size: 16,
                      color: c.ink3,
                    ),
                  ),
                ],
              ],
            ),
    );
    final heard = [
      if (isNew) 'New',
      if (kind != NewsKind.page) kind.word,
      title,
      if (percentage != null) grade!.value.trim(),
      if (facts.isNotEmpty) facts,
    ].join('. ');
    if (onOpen == null) {
      return Semantics(
        container: true,
        label: heard,
        excludeSemantics: true,
        child: content,
      );
    }
    return Semantics(
      container: true,
      selected: selected ? true : null,
      child: RidgePress(
        onTap: onOpen,
        depth: .985,
        label: heard,
        child: AnimatedContainer(
          duration: context.motion(RidgeMotion.quick),
          color: c.neutralFill.withValues(
            alpha: selected ? c.neutralFill.a : 0,
          ),
          child: content,
        ),
      ),
    );
  }
}
