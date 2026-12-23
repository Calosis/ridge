import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import 'portal_exception.dart';

String plainText(Object? value) {
  final fragment = html.parseFragment(value?.toString() ?? '');
  for (final node in fragment.querySelectorAll('script,style,iframe,object')) {
    node.remove();
  }
  return (fragment.text ?? '').trim();
}

/// What a formatted message says, with the lines its author gave it.
///
/// Paragraphs, headings and lists are set apart by a blank line, `<br>` starts a
/// new line, items begin with "• " or their number and a tab stands between the
/// cells of a row. Text without markup keeps its own line breaks. Three or more
/// of them become two.
String readableText(Object? value) {
  final fragment = html.parseFragment(value?.toString() ?? '');
  final text = _Writing(
    // Without a tag that shapes the text, its line breaks are the only shape.
    laidOut: fragment.querySelector(_shaping) != null,
  )..children(fragment);
  return text.finish();
}

const _shaping =
    'p,div,br,li,tr,h1,h2,h3,h4,h5,h6,hr,blockquote,pre,section,article,dd,dt';
const _unread = {
  'script', 'style', 'iframe', 'object', 'template', 'noscript', 'head', //
  'title', 'svg',
};
const _ownParagraph = {
  'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'hr', 'blockquote', 'pre', 'ul', //
  'ol', 'dl', 'table', 'section', 'article',
};
const _ownLine = {
  'div', 'li', 'tr', 'dt', 'dd', 'address', 'header', 'footer', 'figure', //
  'figcaption', 'caption', 'main', 'aside', 'center',
};

class _Writing {
  _Writing({required this.laidOut});

  final bool laidOut;
  final _text = StringBuffer();

  /// Line breaks and the start of a list item wait for the next word, so that
  /// an empty paragraph or item leaves nothing behind.
  int _breaks = 0;
  bool _space = false;
  String _marker = '';
  final _lists = <({bool numbered, int next})>[];

  static final _hiddenStyle = RegExp(
    r'(?:^|;)\s*(?:display\s*:\s*none|visibility\s*:\s*hidden)',
    caseSensitive: false,
  );
  static final _spaces = RegExp(r'[ \t\r\n\f\u00a0]+');
  static final _blankLine = RegExp(r'\r?\n[ \t\u00a0]*\r?\n\s*');

  String finish() {
    var text = _text.toString();
    if (laidOut) text = text.replaceAll(RegExp(r'[ \t]+\n'), '\n');
    return text.replaceAll(RegExp(r'\n(?:[ \t\u00a0]*\n){2,}'), '\n\n').trim();
  }

  void children(dom.Node node) {
    for (final child in node.nodes) {
      if (child is dom.Text) {
        _read(child.text);
      } else if (child is dom.Element && !_isHidden(child)) {
        _element(child);
      }
    }
  }

  static bool _isHidden(dom.Element node) =>
      _unread.contains(node.localName) ||
      node.attributes.containsKey('hidden') ||
      _hiddenStyle.hasMatch(node.attributes['style'] ?? '');

  void _element(dom.Element node) {
    final name = node.localName ?? '';
    if (name == 'br') {
      _breaks = _breaks == 0 ? 1 : 2;
      return;
    }
    final gap = _ownParagraph.contains(name)
        // A list inside an item goes on in the same block.
        ? (_lists.isNotEmpty ? 1 : 2)
        : _ownLine.contains(name)
        ? 1
        : 0;
    _break(gap);
    switch (name) {
      case 'ul' || 'ol':
        final start = int.tryParse(node.attributes['start'] ?? '') ?? 1;
        _lists.add((numbered: name == 'ol', next: start));
        children(node);
        _lists.removeLast();
      case 'li':
        final list = _lists.lastOrNull ?? (numbered: false, next: 1);
        _marker =
            '${'  ' * (_lists.length - 1)}'
            '${list.numbered ? '${list.next}. ' : '• '}';
        if (_lists.isNotEmpty) {
          _lists.last = (numbered: list.numbered, next: list.next + 1);
        }
        children(node);
        _marker = '';
      case 'td' || 'th':
        // Cells of a row stay on its line, apart from each other.
        if (_breaks == 0 && _text.isNotEmpty) _write('\t');
        children(node);
      default:
        children(node);
    }
    _break(gap);
  }

  void _break(int lines) {
    if (lines > _breaks) _breaks = lines;
  }

  void _read(String text) {
    if (!laidOut) return _write(text);

    // Markup and typed blank lines together: both were meant.
    for (final (index, part) in text.split(_blankLine).indexed) {
      if (index > 0) _break(2);
      final words = part.replaceAll(_spaces, ' ');
      if (words.trim().isEmpty) {
        _space |= words.isNotEmpty;
        continue;
      }
      if (_breaks == 0 && (_space || words.startsWith(' '))) _write(' ');
      _write(words.trim());
      _space = words.endsWith(' ');
    }
  }

  void _write(String text) {
    if (_text.isNotEmpty) _text.write('\n' * _breaks);
    _text
      // A second line of an item stands under its first.
      ..write(_marker.isEmpty && _breaks > 0 ? '  ' * _lists.length : _marker)
      ..write(text);
    _breaks = 0;
    _marker = '';
    _space = false;
  }
}

String scalar(Object? value) => value?.toString() ?? '';

List<Map<String, dynamic>> objectList(dynamic value, String field) {
  if (value is! List || value.any((v) => v is! Map)) {
    throw PortalException.of(Trouble.noAnswer, detail: 'unexpected $field');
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

/// "09:05" at UCT, for the instant [value].
String hhmm(DateTime value) => clockTime(uctTime(value));

/// "09:05", for a time that is already what UCT's clocks show.
String clockTime(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

class CampusAlert {
  CampusAlert.fromJson(Map<String, dynamic> value)
    : code = scalar(value['code']),
      title = plainText(value['title'] ?? value['note']),
      message = readableText(value['message'] ?? value['description']),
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
    throw const PortalException.of(Trouble.noAnswer, detail: 'no alerts inbox');
  }

  final alerts = objectList(
    data['alerts'],
    'alerts',
  ).map(CampusAlert.fromJson).toList();
  if (alerts.any((a) => a.code.isEmpty)) {
    throw const PortalException.of(
      Trouble.noAnswer,
      detail: 'an alert without its code',
    );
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
    throw const PortalException.of(
      Trouble.noAnswer,
      detail: 'unexpected fee account',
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
      givenLocation = _eventLocation(value),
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
      locationUrl = scalar(value['locationURL']),
      ownVenue = '',
      keepsOwnVenue = false;

  /// [event] with the venue that the student wrote down for it. [keep] when
  /// that one counts although UCT gives a venue too.
  StudentEvent.placed(
    StudentEvent event, {
    required this.ownVenue,
    bool keep = false,
  }) : title = event.title,
       subtitle = event.subtitle,
       details = event.details,
       givenLocation = event.givenLocation,
       teacher = event.teacher,
       courseCode = event.courseCode,
       calendar = event.calendar,
       meeting = event.meeting,
       locationUrl = event.locationUrl,
       start = event.start,
       end = event.end,
       allDay = event.allDay,
       keepsOwnVenue = keep;

  final String title;
  final String subtitle;
  final String details;

  /// What UCT says, and empty when it does not say.
  final String givenLocation;

  /// What the student wrote down because UCT did not say. It stays apart from
  /// [givenLocation], and never goes into [toJson].
  final String ownVenue;
  final bool keepsOwnVenue;

  /// Where it is: what UCT says, or else the student's own venue.
  String get location => hasOwnVenue ? ownVenue : givenLocation;

  /// Whether [location] is the student's own.
  bool get hasOwnVenue =>
      ownVenue.isNotEmpty && (givenLocation.isEmpty || keepsOwnVenue);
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
      'locationDescription': escape.convert(givenLocation),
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
