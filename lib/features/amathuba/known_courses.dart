import 'dart:async';
import 'dart:convert';

import '../../data/amathuba/amathuba_learning.dart';
import 'amathuba_account.dart';

/// The courses Amathuba last listed, for what lives outside its tab.
///
/// Kept on this phone for each Amathuba account, so that a pinned course opens
/// before Amathuba has answered. Reading it never starts a request.
class KnownCourses extends AccountMemory {
  KnownCourses() : super('amathuba.courses');

  static final instance = KnownCourses();

  List<AmathubaCourse>? _courses;
  String? _kept;

  /// The list came from Amathuba since the account was last known, so a copy on
  /// the phone is older.
  bool _fresh = false;

  /// This year's first. Null while nobody knows: that never means that the
  /// student has no courses.
  List<AmathubaCourse>? get all => _courses;

  void publish(List<AmathubaCourse> courses) {
    _courses = List.unmodifiable(courses);
    _fresh = true;
    notifyListeners();
    _keep();
  }

  /// Without a known account it stays in memory until Amathuba says whose it is.
  void _keep() {
    if (!known) return;
    final next = jsonEncode(write());
    if (next == _kept) return;
    _kept = next;
    unawaited(save());
  }

  @override
  void read(Map<String, dynamic>? saved) {
    _kept = saved == null ? null : jsonEncode(saved);
    if (_fresh && known) {
      if (saved != null) _keep();
      return;
    }
    _fresh = false;
    final courses = saved?['courses'];
    _courses = courses is! List
        ? null
        : List.unmodifiable([
            for (final json in courses) ?courseFromJson(json),
          ]);
  }

  @override
  Map<String, dynamic> write() => {
    'courses': [
      for (final course in _courses ?? const <AmathubaCourse>[])
        courseToJson(course),
    ],
  };

  @override
  Future<void> forget() {
    _fresh = false;
    return super.forget();
  }
}

/// Null for a course that was not kept whole.
AmathubaCourse? courseFromJson(Object? json) {
  if (json is! Map<String, dynamic>) return null;
  try {
    return AmathubaCourse.fromJson(json);
  } on TypeError {
    return null;
  }
}

/// In the shape Amathuba uses, without its counts: those are soon old.
Map<String, dynamic> courseToJson(AmathubaCourse course) => {
  'pinned': course.pinned,
  'organization': {
    'id': course.id,
    'name': course.name,
    'code': course.code,
    'homeUrl': course.homeUrl,
    'isActive': course.active,
    'hasGradesEnabled': course.gradesEnabled,
    'semester': {'name': course.semester},
  },
};
