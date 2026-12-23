import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/learning_api.dart';
import '../../../app/campus_store.dart';
import '../../../data/portal/student_models.dart' show hhmm, uctTime;
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';
import '../../study/study_entries.dart';
import '../course_labels.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import '../reading/learning_prose.dart';
import '../reading/lecturer_html.dart';
import '../update_row.dart';

bool _hasFeedback(AmathubaGrade grade) => switch (grade.feedback) {
  null || '' => false,
  final feedback => !lecturerHtmlIsEmpty(feedback),
};

/// The plain mean of the marks that have a percentage. Amathuba does not say
/// what each one counts, so this is never called a course mark.
({double value, int included})? unweightedAverage(List<AmathubaGrade> grades) {
  final marks = grades.map((grade) => grade.percentage).nonNulls.toList();
  return marks.isEmpty
      ? null
      : (
          value: marks.fold(0.0, (sum, mark) => sum + mark / marks.length),
          included: marks.length,
        );
}

String percentText(double value) =>
    '${value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}%';

/// A course's released marks.
class CourseMarks extends StatefulWidget {
  const CourseMarks({
    super.key,
    required this.grades,
    required this.enabled,
    this.course,
    this.store,
  });

  final List<AmathubaGrade> grades;
  final bool enabled;
  final AmathubaCourse? course;
  final CampusStore? store;

  @override
  State<CourseMarks> createState() => _CourseMarksState();
}

class _CourseMarksState extends State<CourseMarks> {
  String query = '';
  bool searching = false;
  bool feedbackOnly = false;

  /// The mark that is still needed. It also works with marks the student types,
  /// so before the first one and in a course that releases none.
  Widget? get _need => switch ((widget.store, widget.course)) {
    (final store?, final course?) => Padding(
      padding: const EdgeInsets.only(top: RidgeSpace.m),
      child: WhatDoINeedCard(
        store: store,
        course: course,
        grades: widget.grades,
      ),
    ),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final grades = widget.grades;
    if (grades.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RidgeEmpty(
            title: widget.enabled ? 'No marks yet' : 'No marks on Amathuba',
            message: widget.enabled
                ? 'They show up here when your lecturer releases them.'
                : 'This course doesn’t share marks there.',
            icon: PhosphorIconsDuotone.chartBar,
          ),
          ?_need,
        ],
      );
    }

    final course = widget.course;
    final paint = course == null
        ? context.rc.coursePaint('')
        : coursePaintOf(context, course);
    final average = unweightedAverage(grades);
    final withFeedback = grades.where(_hasFeedback).length;
    final visible = grades
        .where(
          (grade) =>
              (!feedbackOnly || _hasFeedback(grade)) &&
              learningMatches(query, [grade.name]),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CourseAnswer(
          '${grades.length} ${grades.length == 1 ? 'mark' : 'marks'} released',
          trailing: grades.length < 2
              ? null
              : RidgeRoundButton(
                  icon: searching
                      ? PhosphorIconsRegular.x
                      : PhosphorIconsRegular.magnifyingGlass,
                  label: searching ? 'Close search' : 'Search marks',
                  onTap: () => setState(() {
                    searching = !searching;
                    query = '';
                  }),
                ),
        ),
        if (average != null)
          _Average(
            average: average.value,
            included: average.included,
            published: grades.length,
            color: paint.tone,
          ),
        ?_need,
        if (searching)
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.l),
            child: RidgeSearchField(
              hint: 'Search marks',
              autofocus: true,
              onChanged: (value) => setState(() => query = value),
            ),
          ),
        if (withFeedback > 0 && withFeedback < grades.length || feedbackOnly)
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.l),
            child: Align(
              alignment: Alignment.centerLeft,
              child: RidgeChip(
                'With feedback',
                selected: feedbackOnly,
                count: withFeedback,
                onSelected: () => setState(() => feedbackOnly = !feedbackOnly),
              ),
            ),
          ),
        const SizedBox(height: RidgeSpace.l),
        if (visible.isEmpty)
          const RidgeEmpty(
            title: 'No marks match',
            message: 'Try another word, or turn off the feedback filter.',
            compact: true,
          )
        else
          RidgeGroup(
            inset: updateRowInset,
            children: [
              for (final grade in visible)
                RidgeRow(
                  key: ValueKey(grade.id),
                  leading: MarkBadge(
                    percentage: grade.percentage,
                    color: paint.tone,
                  ),
                  title: grade.name,
                  subtitle: [
                    ?markDetail(grade),
                    if (_hasFeedback(grade)) 'With feedback',
                  ].join(' · '),
                  titleLines: largeText(context) ? 5 : 3,
                  selected: RidgeListDetail.selected(context) == grade.id,
                  onTap: () => RidgeListDetail.open(
                    context,
                    _GradePage(grade: grade, course: course),
                    id: grade.id,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _Average extends StatelessWidget {
  const _Average({
    required this.average,
    required this.included,
    required this.published,
    required this.color,
  });

  final double average;
  final int included;
  final int published;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final whole = average == average.roundToDouble();
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Average', style: context.type.lead),
        const SizedBox(height: 3),
        Text(
          '$included of $published marks, all counted equally',
          style: context.type.meta,
        ),
        Text('This isn’t your course mark.', style: context.type.meta),
      ],
    );
    final ring = RidgeRing(
      progress: average / 100,
      size: 104,
      stroke: 10,
      color: color,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: RidgeCount(
          average,
          size: whole ? 27 : 23,
          decimals: whole ? 0 : 1,
          suffix: '%',
        ),
      ),
    );
    return RidgeCard(
      child: _BesideOrBelow(leading: ring, words: words),
    );
  }
}

/// [leading] beside [words], or above them when the text is large.
class _BesideOrBelow extends StatelessWidget {
  const _BesideOrBelow({required this.leading, required this.words});

  final Widget leading;
  final Widget words;

  @override
  Widget build(BuildContext context) => largeText(context)
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: RidgeSpace.l,
          children: [leading, words],
        )
      : Row(
          spacing: RidgeSpace.l + RidgeSpace.xs,
          children: [
            leading,
            Expanded(child: words),
          ],
        );
}

class CourseMarksLoading extends StatelessWidget {
  const CourseMarksLoading({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CourseAnswer('Marks'),
      RidgeSkeleton(
        child: SkeletonBlock(height: 136, radius: RidgeRadius.card),
      ),
      SizedBox(height: RidgeSpace.l),
      RowsSkeleton(),
    ],
  );
}

class _GradePage extends StatelessWidget {
  const _GradePage({required this.grade, required this.course});

  final AmathubaGrade grade;
  final AmathubaCourse? course;

  @override
  Widget build(BuildContext context) {
    final course = this.course;
    return RidgePage(
      title: _gradeTitle(grade),
      longTitle: true,
      paint: course == null ? null : coursePaintOf(context, course),
      seed: course == null ? null : courseSeed(course),
      header: course == null
          ? null
          : RidgeByline(
              name: learningCourseTitle(course),
              detail: learningCourseCode(course).isEmpty
                  ? null
                  : learningCourseCode(course),
              icon: PhosphorIconsFill.exam,
            ),
      children: gradeContent(
        context,
        grade,
        color: course == null ? null : coursePaintOf(context, course).tone,
      ),
    );
  }
}

String _gradeTitle(AmathubaGrade grade) =>
    grade.name.trim().isEmpty ? 'Assessment' : grade.name;

/// One mark, large, and what the lecturer said about it.
List<Widget> gradeContent(
  BuildContext context,
  AmathubaGrade grade, {
  Color? color,
  AmathubaClient? client,
}) {
  final percentage = grade.percentage;
  final value = grade.value.trim().isEmpty ? 'Not released' : grade.value;
  final points = percentage != null && value.contains('/');
  final feedback = _hasFeedback(grade);
  final words = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (percentage == null || points)
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: SelectableText(
            value.replaceAll(RegExp(r'\s*/\s*'), ' / '),
            style: context.type.figure(
              points
                  ? 28
                  : value.length <= 12
                  ? 40
                  : 26,
            ),
          ),
        ),
      Text(
        feedback
            ? 'Not an official result'
            : 'Not an official result. No feedback yet.',
        style: context.type.meta,
      ),
    ],
  );
  return [
    const SizedBox(height: RidgeSpace.l),
    RidgeCard(
      padding: const EdgeInsets.all(20),
      child: percentage == null
          ? words
          : _BesideOrBelow(
              leading: RidgeRing(
                progress: percentage / 100,
                size: 124,
                stroke: 12,
                color: color,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.2,
                  child: RidgeCount(
                    percentage,
                    size: percentage == percentage.roundToDouble() ? 34 : 28,
                    decimals: percentage == percentage.roundToDouble() ? 0 : 1,
                    suffix: '%',
                  ),
                ),
              ),
              words: words,
            ),
    ),
    if (feedback) ...[
      const SizedBox(height: RidgeSpace.l),
      RidgeReading(
        title: 'Lecturer feedback',
        folds: false,
        child: LearningProse(grade.feedback!, client: client),
      ),
    ],
  ];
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
      titleOf: _gradeTitle,
      longTitle: true,
      paint: look?.paint,
      seed: look?.seed,
      header: look?.byline(PhosphorIconsFill.exam),
      load: () => _api.grade(id),
      loadInitial: () => _api.grade(id, preferCached: true),
      content: (grade) =>
          gradeContent(context, grade, color: look?.paint.tone, client: _api),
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
