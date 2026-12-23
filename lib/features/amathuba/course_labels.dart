import 'package:material_ui/material_ui.dart';

import '../../api/amathuba/learning_api.dart';
import '../../data/portal/student_models.dart' show plainText;
import '../../theme/ridge_theme.dart';

final _code = RegExp(r'^[A-Z]{3}\d{4}[A-Z]{0,2}(?![A-Za-z0-9])');
final _label = RegExp(
  r'^([A-Z]{3}\d{4}[A-Z]{0,2})(?:[ _,-]+((?:19|20)\d{2}))?\s*\|\s*(\S.*)$',
);

/// The course code a student would recognise, such as "CSC2002S".
///
/// Amathuba also gives clubs and orientation sites a code, often a generated
/// one such as "SCI_a173cce5-02a9". Those come back empty.
String learningCourseCode(AmathubaCourse course) {
  for (final value in [course.code.trim(), course.name.trim()]) {
    // Amathuba appends the year with an underscore: "CSC2002S_2026".
    final match = _code.firstMatch(value.replaceAll('_', ' '));
    if (match != null) return match[0]!;
  }
  return '';
}

String learningCourseTitle(AmathubaCourse course) =>
    courseLabel(course.name).title;

/// Splits a site name such as "CSC2042S 2026 | AI: Machine Learning".
({String code, String title, int? year}) courseLabel(String name) {
  final value = name.trim();
  final match = _label.firstMatch(value);
  return match == null
      ? (code: '', title: value, year: null)
      : (
          code: match[1]!,
          title: match[3]!.trim(),
          year: int.tryParse(match[2] ?? ''),
        );
}

/// What a course's pigment and stretch of the ridge are chosen by. The code
/// when there is one, so the course matches its classes in the timetable.
String courseSeed(AmathubaCourse course) {
  final code = learningCourseCode(course);
  return code.isEmpty ? learningCourseTitle(course) : code;
}

RidgePaint coursePaintOf(BuildContext context, AmathubaCourse course) =>
    context.rc.coursePaint(courseSeed(course));

final _block = RegExp(
  r'<(?=/?(?:p|div|li|ul|ol|br|h[1-6]|tr|td|blockquote)\b)',
  caseSensitive: false,
);

/// A post in one line, with a space where one paragraph meets the next.
String discussionPreview(String html) =>
    plainText(html.replaceAll(_block, ' <'))
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
