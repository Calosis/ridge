import 'dart:math' as math;

import '../../../data/amathuba/amathuba_learning.dart';
import '../../../data/amathuba/amathuba_overview.dart';
import '../course_labels.dart';
import '../marks/mark_book.dart' show percentText;
import '../marks/mark_names.dart';
import 'news_plan.dart' show givenMark, isBareNumber;

/// What the three doors under the news say. Each gives several answers, the one
/// that says most first, for a door that has no room for it.
///
/// A shorter answer may drop words, but never what makes it mean something: a
/// mark always has with it what it is for, and a number what it counts. A number
/// without a unit is not shown here at all.
abstract final class DoorWords {
  static const _allMarks = ['All marks and feedback', 'All marks'];

  /// The newest mark, unless it [stands] in the news right above.
  static List<String> marks(
    AmathubaOverviewController controller, {
    required bool stands,
  }) {
    final latest = controller.releasedMarks.firstOrNull;
    final grade = latest?.grade.value;
    return stands || latest == null || grade == null
        ? _allMarks
        : mark(grade, latest.update.course);
  }

  /// "64% for Class Test 2", "64% in Linear Models" or "64% in STA2005S".
  static List<String> mark(AmathubaGrade grade, String courseName) {
    final percentage = grade.percentage;
    final value = percentage == null
        ? givenMark(grade)
        : percentText(percentage);
    if (value.isEmpty) return _allMarks;

    final (:code, :title, year: _) = courseLabel(courseName);
    final name = shortMarkName(grade.name, course: code);
    // What Ridge calls a mark that came without a name.
    final named = name.isNotEmpty && name != 'Assessment';
    if (isBareNumber(value)) {
      return [
        if (named) 'Latest: $name',
        if (title.isNotEmpty) 'Latest in $title',
        if (code.isNotEmpty) 'Latest in $code',
        ..._allMarks,
      ];
    }
    // Some marks are a word, such as "Complete".
    if (value.length > 3 && !value.contains(RegExp(r'\d'))) {
      return [if (named) '$name: $value', ..._allMarks];
    }
    return [
      if (named) '$value for $name',
      if (title.isNotEmpty) '$value in $title',
      if (code.isNotEmpty) '$value in $code',
      ..._allMarks,
    ];
  }

  /// How much is new, and where.
  static List<String> talk(AmathubaOverviewController controller) {
    final courses = controller.currentCourses;
    final busy = [
      for (final course in courses)
        if ((course.discussionUpdates ?? 0) > 0) course,
    ];
    if (busy.isNotEmpty) {
      final count = busy.fold(0, (sum, c) => sum + c.discussionUpdates!);
      final code = learningCourseCode(busy.first);
      return [
        if (busy.length > 1)
          '$count new in ${busy.length} courses'
        else if (code.isNotEmpty)
          '$count new in $code',
        '$count new',
      ];
    }
    return courses.any((course) => course.discussionUpdates != null)
        ? const ['Nothing new']
        : const ['Questions and answers', 'Questions'];
  }

  static List<String> groups(AmathubaOverviewController controller) {
    final groups = controller.groups.value;
    final course = controller.focusedCourse;
    return groupsOf(
      [for (final group in groups?.mine ?? const []) group.name],
      open: groups?.available.length ?? 0,
      code: course == null ? '' : learningCourseCode(course),
    );
  }

  /// [mine] are the names of the student's groups in the course [code], and
  /// [open] is how many others can be joined there.
  static List<String> groupsOf(
    List<String> mine, {
    int open = 0,
    String code = '',
  }) => [
    if (mine.length > 1) ...[
      if (code.isNotEmpty) '${mine.length} groups in $code',
      '${mine.length} groups',
    ],
    if (mine.length == 1) ...[
      groupWords(mine.single),
      if (code.isNotEmpty) 'Your group in $code',
    ],
    if (mine.isEmpty && open > 0) '$open open to join',
    'Your groups',
  ];

  /// Ridge's own words, which go on after a comma when they are read out.
  static final _own = RegExp('^(All|Nothing|Questions|Your) ');

  /// The best of [words] for a screen reader: "all marks and feedback".
  static String heard(List<String> words) {
    final best = words.first;
    return _own.hasMatch(best)
        ? best[0].toLowerCase() + best.substring(1)
        : best;
  }
}

/// When a group meets, in the ways lecturers write it: "Tuesdays 3-4pm",
/// "Mon 14:00", "5th period".
final _when = RegExp(
  r'\b(?:(?:mon|tues?|wed(?:nes)?|thu(?:rs)?|fri|sat(?:ur)?|sun)(?:day)?s?|'
  r'am|pm|noon|period|at|on|and|to|from|week(?:ly)?|the|st|nd|rd|th)\b|'
  r'\d+(?:st|nd|rd|th|am|pm|h\d*)?',
  caseSensitive: false,
);

/// The name of a group as far as a door has room for it. Lecturers put when and
/// where into it: "Tuesdays 3-4pm, Lab 12 (if you have no laptop)". What stands
/// before the first comma or bracket is its name, and one that is only a time
/// or a number says that it is a group.
String groupWords(String name) {
  final whole = name.replaceAll(RegExp(r'\s+'), ' ').trim();
  final first = whole.split(RegExp(r'[,;(\[{]')).first.trim();
  final short = first.contains(RegExp(r'[\p{L}\d]', unicode: true))
      ? first
      : whole;
  if (short.isEmpty) return 'Your groups';
  if (RegExp(r'^(?:\d+|[A-Za-z]\d?)$').hasMatch(short)) return 'Group $short';
  return short.replaceAll(_when, '').contains(RegExp(r'\p{L}', unicode: true))
      ? short
      : 'Your group: $short';
}

final _leads = RegExp(r'(?: (?:for|in)|:)$');

/// [text] on one line, or broken between two words into two lines. Null when a
/// line would be wider than [room].
///
/// It breaks before what the text is about, as in "64 for / Class Test 2", so
/// that a name stays whole. Otherwise the lines are about the same length.
String? inTwoLines(
  String text,
  double room,
  double Function(String text) width,
) {
  if (width(text) <= room) return text;
  final words = text.split(' ');
  String? best;
  var least = room;
  for (var i = 1; i < words.length; i++) {
    final first = words.take(i).join(' '), second = words.skip(i).join(' ');
    final wide = math.max(width(first), width(second));
    if (wide <= room && _leads.hasMatch(first)) return '$first\n$second';
    if (wide <= least) {
      least = wide;
      best = '$first\n$second';
    }
  }
  return best;
}
