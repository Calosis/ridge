import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import '../portal/student_models.dart';

// DOM .text drops <br> boundaries (e.g. "AMABC1234S"). Keep visual fields separate.
String _examText(dom.Node node) {
  if (node is dom.Text) return node.text;
  if (node is dom.Element && node.localName == 'br') return '\n';

  return ' ${node.nodes.map(_examText).join()} ';
}

/// Reads only published timetable cards; login and policy forms are not data.
List<StudentEvent> parseExamTimetable(String source) {
  final doc = html.parse(source);
  final heading = _examText(doc.querySelector('nav') ?? doc.body ?? doc);
  final year = RegExp(r'\b(20\d{2})\b').firstMatch(heading)?.group(1);
  if (year == null) throw const FormatException('Missing examination year');

  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final cards = doc.querySelectorAll('.card');
  final events = <StudentEvent>[];
  for (final card in cards) {
    final text = _examText(card);
    final date = RegExp(
      r'\b(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday),?\s+(\d{1,2})\s+([A-Za-z]+)',
    ).firstMatch(text);
    final course = RegExp(r'\b[A-Z]{3}\d{4}[A-Z]\b').firstMatch(text);
    final time = RegExp(
      r'\b(\d{1,2}):(\d{2})\s*(AM|PM)?',
      caseSensitive: false,
    ).firstMatch(_examText(card.querySelector('.card-header') ?? card));
    if (date == null || course == null || time == null) {
      throw const FormatException('Unrecognised exam card');
    }
    final month = months.indexOf(date.group(2)!) + 1;
    var hour = int.parse(time.group(1)!);
    final minute = int.parse(time.group(2)!);
    if (time.group(3)?.toUpperCase() == 'PM' && hour < 12) hour += 12;
    if (time.group(3)?.toUpperCase() == 'AM' && hour == 12) hour = 0;
    final day = int.parse(date.group(1)!);
    final y = int.parse(year);
    if (month == 0 ||
        hour > 23 ||
        minute > 59 ||
        day < 1 ||
        day > DateTime.utc(y, month + 1, 0).day) {
      throw const FormatException('Invalid exam date');
    }
    final start = DateTime.utc(
      y,
      month,
      day,
      hour,
      minute,
    ).subtract(const Duration(hours: 2));
    final duration = RegExp(
      r'Total duration:\s*(?:(\d+)\s*hrs?)?\s*(?:(\d+)\s*min)?',
      caseSensitive: false,
    ).firstMatch(text);
    final minutes =
        (int.tryParse(duration?.group(1) ?? '') ?? 0) * 60 +
        (int.tryParse(duration?.group(2) ?? '') ?? 0);
    events.add(
      StudentEvent.fromJson({
        'description1': '${course.group(0)} Exam',
        'description2': _examText(card.querySelector('.card-header') ?? card)
            .trim(),
        'description3': _examText(card.querySelector('.card-body') ?? card)
            .trim(),
        'courseCode': course.group(0),
        'start': start.toIso8601String(),
        if (minutes > 0)
          'end': start.add(Duration(minutes: minutes)).toIso8601String(),
      }, calendar: 'Examinations'),
    );
  }
  if (events.isEmpty) throw const FormatException('No recognised exam cards');

  return events;
}
