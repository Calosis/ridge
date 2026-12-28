import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/learning_api.dart';
import '../../../core/campus_clock.dart';
import '../../../data/portal/student_models.dart' show hhmm, uctTime;
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../course_labels.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import '../reading/learning_prose.dart';
import '../update_row.dart';
import 'feedback_stamp.dart';
import 'mark_book.dart';
import 'mark_row.dart';
import 'marks_range.dart';

/// One mark, opened from the marks of its course.
class MarkPage extends StatelessWidget {
  const MarkPage({super.key, required this.mark, required this.course});

  final BookMark mark;
  final AmathubaCourse? course;

  @override
  Widget build(BuildContext context) {
    final course = this.course;
    final code = course == null ? '' : learningCourseCode(course);
    return RidgePage(
      title: titleOf(mark.grade),
      longTitle: true,
      paint: course == null ? null : coursePaintOf(context, course),
      seed: course == null ? null : courseSeed(course),
      header: course == null
          ? null
          : RidgeByline(
              name: learningCourseTitle(course),
              detail: code.isEmpty ? null : code,
              icon: PhosphorIconsFill.exam,
            ),
      children: gradeContent(
        context,
        mark,
        seed: course == null ? null : courseSeed(course),
      ),
    );
  }
}

/// One mark, large, and what the lecturer said about it.
List<Widget> gradeContent(
  BuildContext context,
  BookMark mark, {
  String? seed,
  AmathubaClient? client,
}) {
  final grade = mark.grade;
  final type = context.type;
  final value = grade.value.trim().isEmpty ? 'Not released' : grade.value;
  final feedback = hasFeedback(grade);
  final weight = mark.weight;
  final facts = [
    if (mark.date case final date?)
      ('Released', releasedOn(date, ClockScope.now(context))),
    if (weight != null)
      ('Counts', '${percentText(weight)} of the course')
    else if (mark.part case final part? when part.part.counts)
      ('Part of', part.part.name),
  ];
  final paper = Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (facts.isNotEmpty) ...[
        Wrap(
          spacing: 28,
          runSpacing: RidgeSpace.m,
          children: [
            for (final (label, value) in facts)
              MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: type.meta),
                    Text(value, style: type.lead),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: RidgeSpace.m),
      ],
      Text(
        feedback
            ? 'Not an official result'
            : 'Not an official result. No feedback yet.',
        style: type.meta,
      ),
    ],
  );
  return [
    const SizedBox(height: RidgeSpace.l),
    if (grade.percentage != null)
      MarksRange(
        book: MarkBook([grade]),
        pigment: context.rc.coursePaint(seed ?? '').solid,
        paper: paper,
      )
    else
      RidgeCard(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              value,
              style: value.length <= 8
                  ? type.figure(56)
                  : value.length <= 14
                  ? type.figure(40)
                  : type.title,
            ),
            const SizedBox(height: RidgeSpace.m),
            paper,
          ],
        ),
      ),
    if (feedback)
      Padding(
        padding: const EdgeInsets.only(top: RidgeSpace.l),
        child: FeedbackLetter(
          html: grade.feedback!,
          seed: seed,
          client: client,
        ),
      ),
  ];
}

/// What the lecturer wrote about a mark, as the letter that it is: on paper of
/// its own, with room around it and the course's subject on the stamp.
class FeedbackLetter extends StatelessWidget {
  const FeedbackLetter({super.key, required this.html, this.seed, this.client});

  final String html;
  final String? seed;
  final AmathubaClient? client;

  @override
  Widget build(BuildContext context) {
    final seed = this.seed;
    return RidgeCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Lecturer feedback',
                      style: context.type.heading,
                    ),
                  ),
                ),
              ),
              if (seed != null && !largeText(context)) FeedbackStamp(seed),
            ],
          ),
          const SizedBox(height: RidgeSpace.l),
          LearningProse(html, client: client),
        ],
      ),
    );
  }
}

/// A mark opened from an update. The update says which course it belongs to
/// and when it was released.
class AmathubaGradeLoadPage extends StatelessWidget {
  const AmathubaGradeLoadPage({
    super.key,
    required this.id,
    this.update,
    this.client,
  });

  final String id;
  final AmathubaUpdate? update;
  final AmathubaClient? client;

  AmathubaClient get _api => client ?? AmathubaClient.instance;

  @override
  Widget build(BuildContext context) {
    final look = UpdateLook.of(context, update);
    return LearningLoad<AmathubaGrade>(
      title: 'Assessment',
      titleOf: titleOf,
      longTitle: true,
      paint: look?.paint,
      seed: look?.seed,
      header: look?.byline(PhosphorIconsFill.exam),
      load: () => _api.grade(id),
      loadInitial: () => _api.grade(id, preferCached: true),
      content: (grade) => gradeContent(
        context,
        BookMark(grade),
        seed: look?.seed,
        client: _api,
      ),
    );
  }
}

/// How a page about one update is painted: in its course's pigment.
class UpdateLook {
  const UpdateLook._(this.paint, this.seed, this.name, this.date, this.short);

  static UpdateLook? of(BuildContext context, AmathubaUpdate? update) {
    if (update == null || update.course.trim().isEmpty) return null;
    final label = courseLabel(update.course);
    final seed = label.code.isEmpty ? label.title : label.code;
    return UpdateLook._(
      context.rc.coursePaint(seed),
      seed,
      label.title,
      update.date,
      largeText(context),
    );
  }

  final RidgePaint paint;
  final String seed;
  final String name;
  final DateTime? date;

  /// Shortens the date, which has one line.
  final bool short;

  RidgeByline byline(IconData icon) => RidgeByline(
    name: name,
    detail: date == null
        ? null
        : '${dayName(uctTime(date!), short: short)}, ${hhmm(date!)}',
    icon: icon,
  );
}
