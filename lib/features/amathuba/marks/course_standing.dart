import '../../../data/amathuba/amathuba_learning.dart';
import '../../../data/study/mark_plan.dart';
import '../../../data/study/uct_marks.dart';
import '../course_labels.dart';
import 'mark_book.dart';

/// What one course has to say about its marks, next to others.
///
/// There is a [figure] or a [word], never both. Before the marks are in there
/// is neither, and [loading] is true.
class CourseStanding {
  const CourseStanding._(
    this.course, {
    this.figure,
    this.word,
    this.height,
    this.basis = '',
    this.note,
    this.loading = false,
  });

  /// [grades] is null while they load, or when that [failed].
  factory CourseStanding.of(
    AmathubaCourse course, {
    List<AmathubaGrade>? grades,
    bool failed = false,
    MarkPlan? plan,
  }) {
    if (!course.gradesEnabled) {
      return CourseStanding._(course, word: 'Not on Amathuba');
    }
    if (grades == null) {
      return failed
          ? CourseStanding._(course, word: 'Didn’t load')
          : CourseStanding._(course, loading: true, note: _note(plan));
    }
    final book = MarkBook(grades, plan: plan);
    if (book.outlook case final outlook? when outlook.soFar != null) {
      final value = outlook.settled ? outlook.earned : outlook.soFar!;
      return CourseStanding._(
        course,
        figure: estimateText(value),
        height: value,
        basis: 'by your weights',
        note: _note(plan),
      );
    }
    final many = grades.length;
    return switch (book.average) {
      final average? => CourseStanding._(
        course,
        figure: percentText(average.value),
        height: average.value,
        basis: many == 1 ? 'one mark' : 'average of ${book.counted}',
      ),
      _ => CourseStanding._(
        course,
        word: switch (many) {
          0 => 'No marks yet',
          1 => '1 mark, no number',
          _ => '$many marks, no numbers',
        },
      ),
    };
  }

  static String? _note(MarkPlan? plan) =>
      plan == null ? null : 'By your weights, goal\u00A0${plan.target}%';

  final AmathubaCourse course;

  /// "63.4%"
  final String? figure;

  /// In place of a figure.
  final String? word;

  /// The figure as a number, out of 100.
  final double? height;

  /// How the figure came about. The page says it once for all of them, a screen
  /// reader hears it with each.
  final String basis;

  /// What only this course has to say.
  final String? note;
  final bool loading;

  String get name => learningCourseTitle(course);

  /// All marks count equally in it.
  bool get plain => figure != null && note == null;

  String get heard => [
    name,
    if (loading) 'Loading',
    ?figure,
    ?word,
    if (basis.isNotEmpty) basis,
  ].join(', ');
}
