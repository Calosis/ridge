import '../portal/student_models.dart';

final _suffix = RegExp(r'/([A-Z]+)\s*$', caseSensitive: false);

/// "Lecture" from "CSC2002S/LEC". Null when UCT does not say.
String? classKind(StudentEvent event) {
  final code = _suffix.firstMatch(event.title)?.group(1)?.toUpperCase();
  return switch (code ?? event.details.trim().toUpperCase()) {
    'LEC' => 'Lecture',
    'WKS' => 'Workshop',
    'TUT' => 'Tutorial',
    'PRA' || 'PRAC' => 'Practical',
    'LAB' => 'Lab',
    'SEM' => 'Seminar',
    'EXAM' => 'Exam',
    'TEST' => 'Test',
    _ => null,
  };
}
