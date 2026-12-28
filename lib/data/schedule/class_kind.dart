import '../portal/student_models.dart';

/// UCT publishes most classes as "CSC2002S/LEC".
final _suffix = RegExp(r'/([A-Z]+)\s*$', caseSensitive: false);

/// Whether [event] goes by the name of its course, because its title is only a
/// code. That also holds when Ridge doesn't know the kind behind the stroke.
bool goesByCourse(StudentEvent event) {
  final code = event.courseCode.toUpperCase(), title = event.title.trim();
  if (code.isEmpty) return false;
  return (_suffix.hasMatch(title) && classKind(event) != null) ||
      (title.toUpperCase().startsWith(code) && !title.contains(' '));
}

/// "Lecture" from "CSC2002S/LEC". Null when UCT does not say, or says it with a
/// code that Ridge doesn't know.
String? classKind(StudentEvent event) =>
    switch ((_suffix.firstMatch(event.title)?.group(1) ?? event.details)
        .trim()
        .toUpperCase()) {
      'LEC' || 'LECTURE' => 'Lecture',
      'WKS' || 'WORKSHOP' => 'Workshop',
      'TUT' || 'TUTORIAL' => 'Tutorial',
      'PRA' || 'PRAC' || 'PRC' || 'PRACTICAL' => 'Practical',
      'LAB' => 'Lab',
      'SEM' || 'SEMINAR' => 'Seminar',
      'EXAM' => 'Exam',
      'TEST' => 'Test',
      _ => null,
    };
