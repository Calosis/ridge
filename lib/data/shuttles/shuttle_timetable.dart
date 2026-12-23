import 'dart:convert';

import 'package:html/parser.dart' as html;

final _time = RegExp(r'^(\d{1,2}):([0-5]\d)$');

bool isDeparture(String value) {
  final match = _time.firstMatch(value);
  return match != null && int.parse(match[1]!) < 24;
}

bool _isHeader(List<String> row) =>
    row.where((cell) => cell.isNotEmpty).length >= 2 &&
    !row.any(isDeparture) &&
    row.where((cell) => cell.isNotEmpty).every((cell) => cell.length < 60);

/// Published HTML excludes hidden rows and columns; CSV exports do not.
List<List<String>> parsePublishedTable(String source) {
  final doc = html.parse(source);
  final rows = <List<String>>[];
  final spans = <int, int>{};
  for (final tr in doc.querySelectorAll('table.waffle tr')) {
    if (tr.attributes['style']?.contains('display:none') == true ||
        tr.attributes['style']?.contains('display: none') == true) {
      continue;
    }
    final cells = tr.querySelectorAll('td');
    if (cells.isEmpty) continue;
    final row = <String>[];
    final nextSpans = <int, int>{};
    void consumeSpans() {
      while (spans.containsKey(row.length)) {
        final remaining = spans[row.length]!;
        if (remaining > 1) nextSpans[row.length] = remaining - 1;
        row.add('');
      }
    }

    for (final td in cells) {
      consumeSpans();
      final width = int.tryParse(td.attributes['colspan'] ?? '') ?? 1;
      final height = int.tryParse(td.attributes['rowspan'] ?? '') ?? 1;
      if (width < 1 || width > 100 || height > 1000) {
        throw const FormatException('Invalid table span');
      }
      for (var i = 0; i < width; i++) {
        if (height > 1) nextSpans[row.length] = height - 1;
        row.add(i == 0 ? td.text.trim().replaceAll(RegExp(r'\s+'), ' ') : '');
      }
    }
    consumeSpans();
    rows.add(row);
    spans
      ..clear()
      ..addAll(nextSpans);
  }
  if (rows.isEmpty) throw const FormatException('No published timetable');

  return rows;
}

class TimetableSection {
  TimetableSection(this.headers);

  final List<String> headers;
  final List<List<String>> rows = [];

  List<int> get stopColumns => headers.indexed
      .where((entry) => entry.$2.isNotEmpty)
      .map((entry) => entry.$1)
      .toList();

  String get label => headers.where((h) => h.isNotEmpty).toSet().join(' → ');

  String stopLabel(int column) {
    final name = headers[column];
    return headers.where((h) => h == name).length > 1
        ? '$name · column ${column + 1}'
        : name;
  }

  List<String> departures(int column) => rows
      .where((row) => row.length > column && isDeparture(row[column]))
      .map((row) => row[column].padLeft(5, '0'))
      .toList();
}

class Timetable {
  Timetable({required this.label, required this.gid, required this.rows}) {
    TimetableSection? current;
    final noteSet = <String>{};
    for (final row in rows) {
      if (_isHeader(row)) {
        current = TimetableSection(row);
        sections.add(current);
      } else if (row.any(isDeparture)) {
        if (current == null) {
          throw const FormatException('Times without stop labels');
        }
        current.rows.add(row);
      } else {
        final note = row.where((cell) => cell.isNotEmpty).join(' • ');
        if (note.isNotEmpty) noteSet.add(note);
      }
    }
    sections.removeWhere((section) => section.rows.isEmpty);
    if (sections.isEmpty) throw const FormatException('No timetable sections');
    notes = noteSet.toList();
  }

  factory Timetable.fromJson(Map<String, dynamic> json) => Timetable(
    label: json['label'] as String,
    gid: json['gid'] as String,
    rows: (json['rows'] as List)
        .map((r) => (r as List).cast<String>())
        .toList(),
  );

  factory Timetable.fromPublishedHtml({
    required String label,
    required String gid,
    required String source,
  }) => Timetable(label: label, gid: gid, rows: parsePublishedTable(source));

  final String label;
  final String gid;
  final List<List<String>> rows;
  final List<TimetableSection> sections = [];
  late final List<String> notes;

  List<String> get headers => sections.first.headers;

  Map<String, dynamic> toJson() => {'label': label, 'gid': gid, 'rows': rows};
}

/// UCT heads the sheet of two routes to one place "Hiddingh/Hiddingh via
/// Tugwell". The place is enough, once.
String shuttleRouteName(String name) {
  final via = RegExp(r'\s+via\s.*$', caseSensitive: false);
  final places = [
    for (final part in name.split('/')) part.trim().replaceFirst(via, ''),
  ];
  final one = {for (final place in places) place.toLowerCase()}.length == 1;
  return places.length > 1 && one ? places.first : name;
}

class ShuttleRoute {
  const ShuttleRoute({
    required this.id,
    required this.number,
    required this.name,
    required this.notice,
    required this.sourceUrl,
    required this.tabs,
    this.checkedAt,
    this.dates,
    this.ends = const {},
    this.editions = const [],
  });

  factory ShuttleRoute.fromJson(Map<String, dynamic> json) => ShuttleRoute(
    id: json['id'] as String,
    number: json['number'] as String,
    name: shuttleRouteName(json['name'] as String),
    notice: json['notice'] as String,
    sourceUrl: json['sourceUrl'] as String,
    tabs: (json['tabs'] as List)
        .map((t) => Timetable.fromJson(Map<String, dynamic>.from(t as Map)))
        .toList(),
    checkedAt: DateTime.tryParse(json['checkedAt'] as String? ?? ''),
    dates: switch (json['dates']) {
      final Map<dynamic, dynamic> dates => ShuttleServicePeriod.fromJson(
        dates.cast(),
      ),
      _ => null,
    },
    ends: ((json['ends'] ?? const []) as List).cast<String>().toSet(),
  );

  final String id;
  final String number;
  final String name;
  final String notice;
  final String sourceUrl;
  final List<Timetable> tabs;
  final DateTime? checkedAt;

  /// The days this is for, when they came with it. A sheet only has them in its
  /// words, see `ShuttleEditions.datesOn`.
  final ShuttleServicePeriod? dates;

  /// The stops between which the route goes, as the title in a PDF has them.
  /// Empty when that is not clear.
  final Set<String> ends;

  /// The same route in UCT's PDFs, each for [dates] of its own. One without
  /// [tabs] is a PDF whose times Ridge does not have.
  ///
  /// Anything that asks about a day goes by `ShuttleEditions.on`.
  final List<ShuttleRoute> editions;

  /// UCT published this as a PDF.
  bool get isPdf => dates != null;

  /// This route with [editions] in place of its own.
  ShuttleRoute withEditions(List<ShuttleRoute> editions) => ShuttleRoute(
    id: id,
    number: number,
    name: name,
    notice: notice,
    sourceUrl: sourceUrl,
    tabs: tabs,
    checkedAt: checkedAt,
    dates: dates,
    ends: ends,
    editions: editions,
  );

  String get favoriteId => 'route:$id';

  String get stops =>
      tabs.first.headers.where((h) => h.isNotEmpty).toSet().take(4).join(' · ');

  String encode() => jsonEncode(toJson());

  /// Without [editions]: those are kept as what they are, UCT's PDFs.
  Map<String, dynamic> toJson() => {
    'id': id,
    'number': number,
    'name': name,
    'notice': notice,
    'sourceUrl': sourceUrl,
    'tabs': tabs.map((t) => t.toJson()).toList(),
    'checkedAt': checkedAt?.toIso8601String(),
    'dates': ?dates?.toJson(),
    if (ends.isNotEmpty) 'ends': ends.toList(),
  };
}

/// Dates here are SAST wall-clock values, like CampusClock.value. Never convert
/// these values using the device timezone when comparing timetable columns.
DateTime shuttleDay(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

/// The days a timetable is for.
class ShuttleServicePeriod {
  const ShuttleServicePeriod(this.start, this.end);

  factory ShuttleServicePeriod.fromJson(Map<String, dynamic> json) =>
      ShuttleServicePeriod(
        DateTime.parse(json['start'] as String),
        DateTime.parse(json['end'] as String),
      );

  final DateTime start;
  final DateTime end;

  Map<String, dynamic> toJson() => {
    'start': start.toIso8601String(),
    'end': end.toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is ShuttleServicePeriod && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  bool contains(DateTime day) =>
      !shuttleDay(day).isBefore(start) && !shuttleDay(day).isAfter(end);

  /// The first range of dates in [notice]. UCT leaves out what both days share,
  /// as in "14 - 20 DECEMBER 2026", and sometimes shortens the year.
  static ShuttleServicePeriod? parse(String notice) {
    for (final match in _range.allMatches(notice.toUpperCase())) {
      final last = _month(match[5]!);
      final first = match[2] == null ? last : _month(match[2]!);
      if (first == 0 || last == 0) continue;

      final endYear = _year(match[6]!);
      final startYear = match[3] == null
          ? (first > last ? endYear - 1 : endYear)
          : _year(match[3]!);
      final start = DateTime.utc(startYear, first, int.parse(match[1]!));
      final end = DateTime.utc(endYear, last, int.parse(match[4]!));
      // A day the month does not have moves into the next one.
      if (start.month != first || end.month != last || end.isBefore(start)) {
        continue;
      }
      return ShuttleServicePeriod(start, end);
    }
    return null;
  }

  static final _range = RegExp(
    r'(?<!\d)(?<!\d:)(\d{1,2})(?:ST|ND|RD|TH)?(?:\s+([A-Z]{3,9}))?'
    r'(?:\s+(20\d{2}|2[4-9]|3\d))?(?:\s*[-–—]\s*|\s+(?:TO|TILL|UNTIL)\s+)'
    r'(\d{1,2})(?:ST|ND|RD|TH)?\s+([A-Z]{3,9})\s+(20\d{2}|2[4-9]|3\d)(?![\d:])',
  );

  static int _year(String text) => int.parse(text) % 100 + 2000;

  /// From 1, or 0 for a word that is no month.
  static int _month(String word) =>
      const [
        'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', //
        'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
      ].indexWhere(word.startsWith) +
      1;
}
