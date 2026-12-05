import 'dart:convert';

import 'package:html/parser.dart' as html;

import 'portal_exception.dart';

String plainText(Object? value) {
  final fragment = html.parseFragment(value?.toString() ?? '');
  for (final node in fragment.querySelectorAll('script,style,iframe,object')) {
    node.remove();
  }
  return (fragment.text ?? '').trim();
}

String scalar(Object? value) => value?.toString() ?? '';

List<Map<String, dynamic>> objectList(dynamic value, String field) {
  if (value is! List || value.any((v) => v is! Map)) {
    throw PortalException('UCT returned an unexpected $field response.');
  }

  return value.map((v) => Map<String, dynamic>.from(v as Map)).toList();
}

DateTime? portalDate(Object? value) {
  if (value is num) {
    return DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true);
  }

  final text = scalar(value);
  if (RegExp(r'^\d{13}$').hasMatch(text)) {
    return DateTime.fromMillisecondsSinceEpoch(int.parse(text), isUtc: true);
  }
  // Timetable values without an explicit offset are UCT local time (UTC+2).
  final normalized =
      RegExp(r'^\d{4}-\d\d-\d\d[T ]\d\d:\d\d(?::\d\d(?:\.\d+)?)?$')
          .hasMatch(text)
      ? '$text+02:00'
      : text;
  return DateTime.tryParse(normalized);
}

DateTime uctTime(DateTime value) => value.toUtc().add(const Duration(hours: 2));

String hhmm(DateTime value) {
  final t = uctTime(value);
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

class CampusAlert {
  CampusAlert.fromJson(Map<String, dynamic> value)
    : code = scalar(value['code']),
      title = plainText(value['title'] ?? value['note']),
      message = plainText(value['message'] ?? value['description']),
      read =
          value['read'] == 'Y' ||
          value['isRead'] == true ||
          value['isRead'] == 'Y',
      date = portalDate(value['date'] ?? value['dt']),
      action = scalar(value['action']),
      links = html
          .parseFragment(scalar(value['message'] ?? value['description']))
          .querySelectorAll('a[href]')
          .map((a) => (label: a.text.trim(), url: a.attributes['href']!))
          .where((a) => Uri.tryParse(a.url)?.scheme == 'https')
          .toList();

  final String code;
  final String title;
  final String message;
  final String action;
  final bool read;
  final DateTime? date;
  final List<({String label, String url})> links;
}

List<CampusAlert> parseAlerts(dynamic data) {
  if (data is! Map || !data.containsKey('alerts')) {
    throw const PortalException('UCT did not return the alerts inbox.');
  }

  final alerts = objectList(
    data['alerts'],
    'alerts',
  ).map(CampusAlert.fromJson).toList();
  if (alerts.any((a) => a.code.isEmpty)) {
    throw const PortalException('An alert is missing its identifier.');
  }

  alerts.sort(
    (a, b) => (b.date ?? DateTime(1970)).compareTo(a.date ?? DateTime(1970)),
  );
  return alerts;
}

class AcademicTerm {
  AcademicTerm.fromJson(Map<String, dynamic> data)
    : code = scalar(data['code']),
      description = plainText(data['description']);

  final String code;
  final String description;
}

class CourseResult {
  CourseResult.fromJson(Map<String, dynamic> data)
    : code = plainText(data['courseCode']),
      title = plainText(data['courseTitle']),
      finalGrade = plainText(data['gradeFinal']),
      midtermGrade = plainText(data['gradeMidterm']),
      details = plainText(data['additionalDetails']),
      termCode = scalar(data['termCode']),
      link = scalar(data['linkUrl']);

  final String code;
  final String title;
  final String finalGrade;
  final String midtermGrade;
  final String details;
  final String termCode;
  final String link;
}

class FeeBalance {
  FeeBalance.fromJson(Map<String, dynamic> data)
    : businessUnit = plainText(data['BUSINESS_UNIT']),
      studentId = plainText(data['EMPLID']),
      balance = plainText(data['EXP6_3']);

  final String businessUnit;
  final String studentId;
  final String balance;
}

List<FeeBalance> parseFees(dynamic data) {
  // The original service explicitly returns JSON null when there is no account data.
  if (data == null) return [];
  if (data is! Map || data['data'] is! Map || data['data']['query'] is! Map) {
    throw const PortalException(
      'UCT returned an unexpected fee account response.',
    );
  }

  return objectList(
    data['data']['query']['rows'],
    'fee account',
  ).map(FeeBalance.fromJson).toList();
}

String _eventField(Map<String, dynamic> value, List<String> keys) {
  for (final key in keys) {
    final text = plainText(value[key]);
    if (text.isNotEmpty) return text;
  }
  return '';
}

String _eventLocation(Map<String, dynamic> value) {
  final location = _eventField(value, ['locationDescription', 'locCode']);
  if (location.isNotEmpty) return location;

  return ['locAdd1', 'locAdd2']
      .map((key) => plainText(value[key]))
      .where((part) => part.isNotEmpty)
      .join(', ');
}

class StudentEvent {
  StudentEvent.fromJson(Map<String, dynamic> value, {required this.calendar})
    : title = _eventField(value, ['description1', 'desc1', 'courseName']),
      subtitle = _eventField(value, ['description2', 'desc2']),
      details = _eventField(value, ['description3', 'desc3']),
      location = _eventLocation(value),
      teacher = plainText(value['teacherName']),
      courseCode = plainText(value['courseCode']).isNotEmpty
          ? plainText(value['courseCode'])
          : RegExp(r'\b[A-Z]{3}\d{4}[A-Z]\b', caseSensitive: false)
                    .firstMatch(
                      _eventField(value, [
                        'description1',
                        'desc1',
                        'courseName',
                      ]),
                    )
                    ?.group(0)
                    ?.toUpperCase() ??
                '',
      start = portalDate(value['start']),
      end = portalDate(value['end']),
      allDay = value['isAllDay'] == true || value['isAllDay'] == 'true',
      meeting = scalar(value['meetingURL']),
      locationUrl = scalar(value['locationURL']);

  final String title;
  final String subtitle;
  final String details;
  final String location;
  final String teacher;
  final String courseCode;
  final String calendar;
  final String meeting;
  final String locationUrl;
  final DateTime? start;
  final DateTime? end;
  final bool allDay;

  Map<String, dynamic> toJson() {
    const escape = HtmlEscape(HtmlEscapeMode.element);
    return {
      'description1': escape.convert(title),
      'description2': escape.convert(subtitle),
      'description3': escape.convert(details),
      'locationDescription': escape.convert(location),
      'teacherName': escape.convert(teacher),
      'courseCode': escape.convert(courseCode),
      'start': start?.toUtc().toIso8601String(),
      'end': end?.toUtc().toIso8601String(),
      'isAllDay': allDay,
      'meetingURL': meeting,
      'locationURL': locationUrl,
    };
  }
}

class CalendarFeed {
  const CalendarFeed({
    required this.events,
    required this.errors,
    this.calendars = const [],
  });

  final List<StudentEvent> events;
  final List<String> errors;
  final List<String> calendars;
}
