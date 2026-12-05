import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/learning_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_navigation.dart';
import '../../../ui/ridge_skeleton.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';

bool _hasFeedback(AmathubaGrade grade) =>
    grade.feedback?.trim().isNotEmpty == true;

class CourseMarks extends StatefulWidget {
  const CourseMarks({super.key, required this.grades, required this.enabled});

  final List<AmathubaGrade> grades;
  final bool enabled;

  @override
  State<CourseMarks> createState() => _CourseMarksState();
}

class _CourseMarksState extends State<CourseMarks> {
  String query = '';
  bool feedbackOnly = false;

  @override
  Widget build(BuildContext context) {
    final grades = widget.grades;
    final percentages = {for (final grade in grades) grade: ?grade.percentage};
    final average = percentages.isEmpty
        ? null
        : percentages.values.fold(
            0.0,
            (sum, value) => sum + value / percentages.length,
          );
    final visible = grades
        .where(
          (grade) =>
              (!feedbackOnly || _hasFeedback(grade)) &&
              learningMatches(query, [grade.name]),
        )
        .toList();
    final assessments = Semantics(
      header: true,
      child: Text(
        'Published assessments',
        style: RidgeType.display(21, color: context.rc.ink),
        semanticsLabel: '${visible.length} published assessments shown',
      ),
    );
    final feedbackFilter = RidgeChip(
      'With feedback',
      selected: feedbackOnly,
      onSelected: () => setState(() => feedbackOnly = !feedbackOnly),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CourseToolHeading(
          'Marks & feedback',
          searchHint: 'Search marks',
          query: query,
          onSearch: grades.isEmpty
              ? null
              : (value) => setState(() => query = value),
        ),
        if (average != null) ...[
          _CourseAverage(
            average: average,
            included: percentages.length,
            published: grades.length,
          ),
          const SizedBox(height: 24),
        ],
        if (grades.isNotEmpty) ...[
          LayoutBuilder(
            builder: (context, box) {
              final inline =
                  box.maxWidth >= 290 &&
                  MediaQuery.textScalerOf(context).scale(15) <= 18;
              return inline
                  ? Row(
                      children: [
                        Expanded(child: assessments),
                        const SizedBox(width: 12),
                        feedbackFilter,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        assessments,
                        const SizedBox(height: 8),
                        feedbackFilter,
                      ],
                    );
            },
          ),
          const SizedBox(height: 12),
        ],
        if (visible.isNotEmpty)
          CourseSurface(
            child: Column(
              children: [
                for (final (index, grade) in visible.indexed) ...[
                  if (index > 0)
                    const Divider(height: 1, indent: 12, endIndent: 12),
                  _AssessmentRow(
                    key: ValueKey(grade.id),
                    grade: grade,
                    percentage: percentages[grade],
                  ),
                ],
              ],
            ),
          )
        else
          CourseEmpty(
            grades.isEmpty ? 'No published marks' : 'No matching assessments',
            grades.isEmpty
                ? widget.enabled
                      ? 'Marks will appear here once your lecturer publishes them.'
                      : 'Grades are unavailable for this course.'
                : 'Try a different search or turn off the feedback filter.',
            icon: Icons.grading_outlined,
          ),
      ],
    );
  }
}

String _formatPercent(double value, {int decimals = 2}) =>
    value.toStringAsFixed(decimals).replaceFirst(RegExp(r'\.?0+$'), '');

class _CourseAverage extends StatelessWidget {
  const _CourseAverage({
    required this.average,
    required this.included,
    required this.published,
  });

  final double average;
  final int included;
  final int published;

  @override
  Widget build(BuildContext context) {
    final colors = context.rc;
    final score = Text(
      '${_formatPercent(average, decimals: 1)}%',
      style: RidgeType.display(48, color: colors.ink),
    );
    const label = Text(
      'Unweighted average',
      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    );
    final caption = CourseMeta(
      '$included of $published published marks included',
    );
    return CourseSurface(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, box) {
          final inline =
              box.maxWidth >= 267 &&
              MediaQuery.textScalerOf(context).scale(15) <= 17;
          if (!inline) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label,
                const SizedBox(height: 9),
                score,
                const SizedBox(height: 9),
                caption,
              ],
            );
          }
          return Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [label, const SizedBox(height: 6), caption],
                ),
              ),
              const SizedBox(width: 18),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth * .48),
                child: score,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AssessmentRow extends StatelessWidget {
  const _AssessmentRow({
    super.key,
    required this.grade,
    required this.percentage,
  });

  final AmathubaGrade grade;
  final double? percentage;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final c = context.rc;
      final value = percentage;
      final inline =
          value != null &&
          MediaQuery.textScalerOf(context).scale(16) <= 20 &&
          constraints.maxWidth >= 270;
      return CourseListRow(
        title: grade.name,
        details: [
          if (!inline) CourseMeta(grade.value),
          if (_hasFeedback(grade))
            CourseMeta(
              'Feedback available',
              icon: Icons.chat_bubble_outline,
              color: c.fynbos,
            ),
        ],
        trailing: inline
            ? ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * .34,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${_formatPercent(value)}%',
                      textAlign: TextAlign.end,
                      style: RidgeType.mono(
                        size: 14,
                        color: c.ink,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (grade.value.contains('/')) ...[
                      const SizedBox(height: 3),
                      Text(
                        grade.value,
                        textAlign: TextAlign.end,
                        style: RidgeType.mono(size: 11, color: c.ink2),
                      ),
                    ],
                  ],
                ),
              )
            : null,
        onTap: () => ridgePush(context, _GradePage(grade: grade)),
      );
    },
  );
}

class CourseMarksLoading extends StatelessWidget {
  const CourseMarksLoading({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      CourseToolHeading('Marks & feedback'),
      RidgeLoadingCards(count: 2),
    ],
  );
}

class _GradePage extends StatelessWidget {
  const _GradePage({required this.grade});

  final AmathubaGrade grade;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Assessment')),
    body: SafeArea(
      top: false,
      child: ListView(
        padding: coursePagePadding,
        children: gradeContent(context, grade),
      ),
    ),
  );
}

List<Widget> gradeContent(BuildContext context, AmathubaGrade grade) => [
  CourseHeading(
    grade.name.trim().isEmpty ? 'Assessment' : grade.name,
    size: MediaQuery.sizeOf(context).width <= 360 ? 30 : 36,
  ),
  _AssessmentMark(grade: grade),
  const SizedBox(height: 28),
  Semantics(
    header: true,
    child: Text(
      'Lecturer feedback',
      style: RidgeType.display(24, color: context.rc.ink),
    ),
  ),
  const SizedBox(height: 12),
  if (_hasFeedback(grade))
    CourseSurface(
      padding: const EdgeInsets.all(18),
      child: nativeLearningHtml(context, grade.feedback!),
    )
  else
    CourseSurface(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(
            Icons.chat_bubble_outline_rounded,
            size: 19,
            color: context.rc.ink2,
          ),
          const SizedBox(width: 12),
          const Expanded(child: CourseMeta('No feedback has been published.')),
        ],
      ),
    ),
];

class _AssessmentMark extends StatelessWidget {
  const _AssessmentMark({required this.grade});

  final AmathubaGrade grade;

  @override
  Widget build(BuildContext context) {
    final colors = context.rc;
    final value = grade.value.trim().isEmpty ? 'Not published' : grade.value;
    final percentage = grade.percentage;
    final label = Text(
      value == 'Not published' ? 'Mark' : 'Published mark',
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: colors.ink,
      ),
    );
    return CourseSurface(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inline =
              constraints.maxWidth >= 245 &&
              MediaQuery.textScalerOf(context).scale(15) <= 18;
          final alignment = inline
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start;
          final score = Column(
            crossAxisAlignment: alignment,
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText(
                value,
                textAlign: inline ? TextAlign.end : TextAlign.start,
                style: RidgeType.display(
                  value.length <= 9 ? 42 : 25,
                  color: colors.ink,
                ),
              ),
              if (percentage != null && value.contains('/')) ...[
                const SizedBox(height: 5),
                Text(
                  '${_formatPercent(percentage)}%',
                  style: RidgeType.mono(size: 12, color: colors.ink2),
                ),
              ],
            ],
          );
          return inline
              ? Row(
                  children: [
                    Expanded(child: label),
                    const SizedBox(width: 16),
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: score,
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [label, const SizedBox(height: 10), score],
                );
        },
      ),
    );
  }
}

class AmathubaGradeLoadPage extends StatelessWidget {
  const AmathubaGradeLoadPage({super.key, required this.id, this.client});

  final String id;
  final AmathubaClient? client;

  AmathubaClient get _api => client ?? AmathubaClient.instance;

  @override
  Widget build(BuildContext context) => LearningLoad<AmathubaGrade>(
    title: 'Assessment',
    load: () => _api.grade(id),
    loadInitial: () => _api.grade(id, preferCached: true),
    padding: coursePagePadding,
    initialLoading: const RidgeLoadingCards(),
    content: (grade) => gradeContent(context, grade),
  );
}
