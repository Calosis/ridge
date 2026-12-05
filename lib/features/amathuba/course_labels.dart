import 'package:material_ui/material_ui.dart';

import '../../api/amathuba/learning_api.dart';
import '../../data/portal/student_models.dart' show plainText, uctTime;

String learningCourseCode(AmathubaCourse course) =>
    course.code.trim().replaceFirst(RegExp(r'[_ -](?:19|20)\d{2}$'), '');

String learningCourseTitle(AmathubaCourse course) {
  final parts = course.name.split('|');
  final code = learningCourseCode(course);
  if (parts.length > 1 &&
      code.isNotEmpty &&
      parts.first.trim().toLowerCase().startsWith(code.toLowerCase())) {
    final title = parts.skip(1).join('|').trim();
    if (title.isNotEmpty) return title;
  }
  return course.name;
}

String learningDateLabel(BuildContext context, DateTime? date, String absent) {
  if (date == null) return absent;

  final local = uctTime(date);
  return '${MaterialLocalizations.of(context).formatMediumDate(local)}, ${local.year} · ${TimeOfDay.fromDateTime(local).format(context)} SAST';
}

String discussionPreview(String html) =>
    plainText(html).replaceAll(RegExp(r'\s+'), ' ');
