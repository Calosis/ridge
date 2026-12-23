import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import '../campus_info/published_text.dart' show monthNumber, oneLine;
import '../portal/student_models.dart';
import 'exam_release.dart';

// DOM .text drops <br> boundaries (e.g. "AMABC1234S"). Keep visual fields separate.
String _examText(dom.Node node) {
  if (node is dom.Text) return node.text;
  if (node is dom.Element && node.localName == 'br') return '\n';

  return ' ${node.nodes.map(_examText).join()} ';
}

/// Whether [source] has the cards UCT prints exams on.
bool hasExamCards(String source) =>
    html.parse(source).querySelector('.card .card-header') != null;

/// Whether [source] has anything on it that looks like an exam, readable or not.
bool mentionsExams(String source) {
  final body = html.parse(source).body ?? dom.Element.tag('body');
  _dropCode(body);
  return _mentionsExams(body);
}

/// Whether [source] is a page that waits for the student to do something.
bool asksForStep(String source) =>
    html
        .parse(source)
        .querySelector('input[type=password], input[type=checkbox]') !=
    null;

/// A script that knows the days of the week is no trace of an exam.
void _dropCode(dom.Element body) {
  for (final part in body.querySelectorAll('script, style, noscript')) {
    part.remove();
  }
}

/// UCT's own words when it has nothing for this student: "No timetable data was
/// found for student number ABCDEF001 for the exam period 2027S."
final _noData = RegExp(
  r'\bno timetable data (?:was|has been) found for student number \w+ '
  r'for the exam period (\w+)',
  caseSensitive: false,
);

/// The exams that a page of the exam site is about, as its top bar names them.
@immutable
class ExamPeriod {
  const ExamPeriod({required this.name, this.cycle, this.year, this.code});

  /// "2027 Supplementary and Deferred exams".
  final String name;
  final ExamCycle? cycle;
  final int? year;

  /// UCT's own short name, such as "2027S". Not a word for a student.
  final String? code;
}

/// Null when the page does not name them.
ExamPeriod? examPeriodOf(String source) {
  final body = html.parse(source).body;
  if (body == null) return null;

  _dropCode(body);
  final name = RegExp(
    r'\b20\d\d (?:[\w-]+ ){1,6}exams\b',
    caseSensitive: false,
  ).firstMatch(oneLine(_examText(body.querySelector('nav') ?? body)))?[0];
  if (name == null) return null;

  final about = examCycleOf(name);
  return ExamPeriod(
    name: name,
    cycle: about?.cycle,
    year: about?.year,
    code: _noData.firstMatch(oneLine(_examText(body)))?[1],
  );
}

bool _mentionsExams(dom.Element body) =>
    body.querySelector('.card .card-header') != null ||
    RegExp(
      r'\b[A-Z]{3}\d{4}[A-Z]\b|\bSeat\s*#|\bTotal duration\b|'
      r'\b(?:Mon|Tues|Wednes|Thurs|Fri|Satur|Sun)day\b',
    ).hasMatch(_examText(body));

/// Whether this is UCT's list page, saying that there are no exams: in words,
/// or with a heading that names the student and nothing under it.
///
/// A page that is not recognised proves nothing, so whatever asks for a step,
/// reports a problem or holds a trace of an exam is not an empty timetable.
/// Only ask this about a page from the exact list address.
bool _listsNoExams(dom.Document doc) {
  final body = doc.body;
  if (body == null) return false;

  _dropCode(body);
  if (body.querySelector('.card .card-header') == null &&
      _noData.hasMatch(oneLine(_examText(body)))) {
    return true;
  }
  if (_mentionsExams(body)) return false;

  String words(dom.Node? node) => node == null
      ? ''
      : _examText(node).toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  final step = RegExp(
    r'\b(?:accept|agree|acknowledge|continue|proceed|next|sign in|log ?in)\b',
  );
  if (body.querySelector('input[type=password], input[type=checkbox]') !=
          null ||
      body
          .querySelectorAll('a, button, input[type=submit], input[type=button]')
          .any(
            (control) => step.hasMatch(
              '${words(control)} ${control.attributes['value'] ?? ''} '
                      '${control.attributes['aria-label'] ?? ''}'
                  .toLowerCase(),
            ),
          )) {
    return false;
  }

  final headings = [
    doc.querySelector('title'),
    ...body.querySelectorAll('nav, header, h1, h2, h3'),
  ].map(words).toList();
  if (!headings.any(
    RegExp(r'\bexam(?:s|ination|inations)?\b.*\btimetable\b').hasMatch,
  )) {
    return false;
  }

  for (final part in body.querySelectorAll('nav, header, footer')) {
    part.remove();
  }
  final content = words(body);
  if (RegExp(
    r'\b(?:policy|terms|rules and regulations|error|problem|maintenance|'
    r'unavailable|offline|expired|temporar\w*|try again|timed out)\b',
  ).hasMatch(content)) {
    return false;
  }

  const exam = r'(?:exams?|examinations?|timetables?)';
  const out = r'(?:released|published|scheduled|listed|found)';
  final none = RegExp(
    '\\b(?:no|not have any) (?:[\\w-]+ ){0,3}$exam\\b|'
    '\\b$exam\\b[^.!?]*\\b(?:not|will|to) (?:yet )?(?:been |be )?$out\\b',
  );
  // "If no exams are listed here, contact us" says nothing about this student.
  final condition = RegExp(r'\b(?:if|when|where|once|unless|should)\b');
  if (content
      .split(RegExp(r'[.!?]'))
      .any((s) => none.hasMatch(s) && !condition.hasMatch(s))) {
    return true;
  }

  for (final control in body.querySelectorAll('a, button, h1, h2, h3')) {
    control.remove();
  }
  return words(body).isEmpty &&
      headings.any(
        RegExp(r'\bexam(?:s|ination|inations)? timetable for [a-z]+\d+\b')
            .hasMatch,
      );
}

/// Reads only published timetable cards; login and policy forms are not data.
///
/// Empty means that UCT answered and lists no exams. A page that does not say
/// so throws a [FormatException].
List<StudentEvent> parseExamTimetable(String source) {
  final doc = html.parse(source);
  if (_listsNoExams(html.parse(source))) return const [];

  final heading = _examText(doc.querySelector('nav') ?? doc.body ?? doc);
  final year = RegExp(r'\b(20\d{2})\b').firstMatch(heading)?.group(1);
  if (year == null) throw const FormatException('Missing examination year');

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
    final month = monthNumber(date.group(2)!) ?? 0;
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
