import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../api/amathuba/amathuba_client.dart';

class AmathubaCourse {
  AmathubaCourse.fromJson(Map<String, dynamic> json)
    : assignmentUpdates =
          ((json['notifications'] as Map?)?['assignmentsCount'] as num?)
              ?.toInt(),
      discussionUpdates =
          ((json['notifications'] as Map?)?['discussionsCount'] as num?)
              ?.toInt(),
      pinned = json['pinned'] == true,
      id = (json['organization'] as Map)['id'] as String,
      name = (json['organization'] as Map)['name'] as String? ?? 'Course',
      code = (json['organization'] as Map)['code'] as String? ?? '',
      homeUrl = (json['organization'] as Map)['homeUrl'] as String?,
      semester =
          ((json['organization'] as Map)['semester'] as Map?)?['name']
              as String? ??
          '',
      gradesEnabled = (json['organization'] as Map)['hasGradesEnabled'] == true,
      active = (json['organization'] as Map)['isActive'] == true;

  final String id;
  final String name;
  final String code;
  final String semester;
  final String? homeUrl;

  /// UserGraph IDs are opaque. Resolve the LMS course ID from its first-party
  /// home URL instead of treating the GraphQL ID as a REST org-unit ID.
  String? get orgUnitId {
    final uri = Uri.tryParse(homeUrl ?? '');
    if (uri?.scheme == 'https' && uri?.host == 'amathuba.uct.ac.za') {
      final match = RegExp(r'^/d2l/home/(\d+)/?$').firstMatch(uri!.path);
      final value = match?.group(1) ?? uri.queryParameters['ou'];
      if (value != null && RegExp(r'^\d+$').hasMatch(value)) return value;
    }
    return RegExp(r'^\d+$').hasMatch(id) ? id : null;
  }

  final bool gradesEnabled;
  final bool active;
  final bool pinned;
  final int? assignmentUpdates;
  final int? discussionUpdates;

  int? get year {
    final pattern = RegExp(
      r'(?:^|[^A-Za-z0-9])((?:19|20)\d{2})(?=$|[^A-Za-z0-9])',
    );
    for (final value in [semester, code, name.split('|').first]) {
      final match = pattern.firstMatch(value);
      if (match != null) return int.parse(match.group(1)!);
    }
    return null;
  }
}

class AmathubaGrade {
  AmathubaGrade.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      name = json['name'] as String? ?? 'Assessment',
      value = json['value'] as String? ?? 'Not published',
      feedback = (json['feedback'] as Map?)?['text'] as String?;

  final String id;
  final String name;
  final String value;
  final String? feedback;

  static final _percent = RegExp(r'^([+-]?\d+(?:\.\d+)?)\s*%$');
  static final _points = RegExp(
    r'^([+-]?\d+(?:\.\d+)?)\s*/\s*(\d+(?:\.\d+)?)$',
  );

  /// The display string can also be a letter, status, or a number with no unit.
  double? get percentage {
    final text = value.trim();
    if (_percent.firstMatch(text) case final match?) {
      final percentage = double.parse(match[1]!);
      return percentage.isFinite ? percentage : null;
    }

    final points = _points.firstMatch(text);
    if (points == null) return null;

    final scored = double.parse(points[1]!);
    final possible = double.parse(points[2]!);
    if (!possible.isFinite || possible <= 0) return null;

    final percentage = scored / possible * 100;
    return percentage.isFinite ? percentage : null;
  }
}

class AmathubaUpdate {
  AmathubaUpdate.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      message = json['message'] as String? ?? 'Course update',
      course = (json['organization'] as Map?)?['name'] as String? ?? '',
      courseId = (json['organization'] as Map?)?['id'] as String? ?? '',
      date = DateTime.tryParse(json['date'] as String? ?? ''),
      announcementId = json['announcementId'] as String?,
      gradeId = json['gradeId'] as String?;

  final String id;
  final String message;
  final String course;
  final String courseId;
  final DateTime? date;
  final String? announcementId;
  final String? gradeId;
}

class AmathubaAnnouncement {
  AmathubaAnnouncement.fromJson(Map<String, dynamic> json)
    : title = json['title'] as String? ?? 'Announcement',
      body = _body(json);

  final String title;
  final String body;

  static String _body(Map<String, dynamic> json) {
    final html = json['bodyHtml'];
    if (html is String && html.trim().isNotEmpty) return html;

    final fallback = json['body'];
    return fallback is String ? fallback : '';
  }
}

typedef AmathubaUpdatePage = ({List<AmathubaUpdate> items, String? next});

enum AmathubaWorkFilter { toDo, dueSoon, overdue, completed }

List<AmathubaActivity> filterAmathubaWork(
  List<AmathubaActivity> items,
  AmathubaWorkFilter filter,
  DateTime now,
) => items
    .where(
      (item) => switch (filter) {
        AmathubaWorkFilter.toDo => !item.completed,
        AmathubaWorkFilter.completed => item.completed,
        AmathubaWorkFilter.overdue =>
          !item.completed && item.due != null && item.due!.isBefore(now),
        AmathubaWorkFilter.dueSoon =>
          !item.completed &&
              item.due != null &&
              !item.due!.isBefore(now) &&
              item.due!.isBefore(now.add(const Duration(days: 7))),
      },
    )
    .toList();

List<AmathubaCourse> filterAmathubaCourses(
  List<AmathubaCourse> courses, {
  String search = '',
  int? year,
  bool pinnedOnly = false,
}) => courses
    .where(
      (course) =>
          (!pinnedOnly || course.pinned) &&
          (year == null ||
              (year == 0 ? course.year == null : course.year == year)) &&
          '${course.name} ${course.code}'.toLowerCase().contains(
            search.trim().toLowerCase(),
          ),
    )
    .toList();

/// Device preferences only; these do not change pins on the Amathuba server.
class AmathubaCourseFilterStore {
  AmathubaCourseFilterStore(this.preferences, {this.preferenceKey = key});

  final SharedPreferences preferences;

  static const key = 'amathuba.courseFilters.v1';

  final String preferenceKey;

  ({int? year, bool pinnedOnly}) read() {
    try {
      final value =
          jsonDecode(preferences.getString(preferenceKey) ?? '{}') as Map;
      final storedYear = value['year'];
      final year =
          storedYear is int &&
              (storedYear == 0 || storedYear >= 1900 && storedYear <= 2099)
          ? storedYear
          : null;
      return (year: year, pinnedOnly: value['pinnedOnly'] == true);
    } catch (_) {
      return (year: null, pinnedOnly: false);
    }
  }

  Future<void> save({int? year, required bool pinnedOnly}) async {
    final success = await preferences.setString(
      preferenceKey,
      jsonEncode({'year': year, 'pinnedOnly': pinnedOnly}),
    );
    if (!success) throw StateError('Course filters could not be saved');
  }
}
