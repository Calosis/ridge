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

class ShuttleRoute {
  const ShuttleRoute({
    required this.id,
    required this.number,
    required this.name,
    required this.notice,
    required this.sourceUrl,
    required this.tabs,
    this.checkedAt,
  });

  factory ShuttleRoute.fromJson(Map<String, dynamic> json) => ShuttleRoute(
    id: json['id'] as String,
    number: json['number'] as String,
    name: json['name'] as String,
    notice: json['notice'] as String,
    sourceUrl: json['sourceUrl'] as String,
    tabs: (json['tabs'] as List)
        .map((t) => Timetable.fromJson(Map<String, dynamic>.from(t as Map)))
        .toList(),
    checkedAt: DateTime.tryParse(json['checkedAt'] as String? ?? ''),
  );

  final String id;
  final String number;
  final String name;
  final String notice;
  final String sourceUrl;
  final List<Timetable> tabs;
  final DateTime? checkedAt;

  String get favoriteId => 'route:$id';

  String get stops =>
      tabs.first.headers.where((h) => h.isNotEmpty).toSet().take(4).join(' · ');

  String encode() => jsonEncode(toJson());

  Map<String, dynamic> toJson() => {
    'id': id,
    'number': number,
    'name': name,
    'notice': notice,
    'sourceUrl': sourceUrl,
    'tabs': tabs.map((t) => t.toJson()).toList(),
    'checkedAt': checkedAt?.toIso8601String(),
  };
}
