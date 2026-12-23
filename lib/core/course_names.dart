import 'package:flutter/foundation.dart';

/// What the student's courses are called, by code.
///
/// UCT's timetable only knows codes. Amathuba and the exam timetable publish
/// names, and whoever loads those hands them over here, so Today, Schedule and
/// the home-screen widgets all call a course the same thing. Asking for a name
/// never starts a request. A course without a published name keeps its code.
class CourseNames extends ChangeNotifier {
  static final instance = CourseNames();

  static final _code = RegExp(r'^[A-Z]{3}\d{4}[A-Z]{0,2}(?![A-Za-z0-9])');

  Map<String, String> _amathuba = const {};
  Map<String, String> _exams = const {};

  /// The name for a code such as "CSC2002S" or "CSC2002S_2026", or null when
  /// nobody has published one.
  String? nameOf(String courseCode) {
    final code = _key(courseCode);
    // Amathuba writes names out. The exam timetable shortens some.
    return code == null ? null : _amathuba[code] ?? _exams[code];
  }

  /// The names of the student's Amathuba sites, replacing the earlier ones.
  void fromAmathuba(Map<String, String> names) {
    final next = _clean(names);
    if (mapEquals(next, _amathuba)) return;

    _amathuba = next;
    notifyListeners();
  }

  /// The subjects on the student's exam timetable, replacing the earlier ones.
  void fromExams(Map<String, String> names) {
    final next = _clean(names);
    if (mapEquals(next, _exams)) return;

    _exams = next;
    notifyListeners();
  }

  /// The student signed out, or somebody else signed in.
  void clear() {
    if (_amathuba.isEmpty && _exams.isEmpty) return;

    _amathuba = const {};
    _exams = const {};
    notifyListeners();
  }

  static String? _key(String courseCode) => _code
      .firstMatch(courseCode.trim().toUpperCase().replaceAll('_', ' '))
      ?.group(0);

  static Map<String, String> _clean(Map<String, String> names) => {
    for (final MapEntry(:key, :value) in names.entries)
      if (_key(key) case final code?)
        // A "name" that only repeats the code tells nobody anything.
        if (value.trim().isNotEmpty && _key(value) == null) code: value.trim(),
  };
}
