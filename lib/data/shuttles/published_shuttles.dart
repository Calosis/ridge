import 'dart:convert';

import 'package:html/parser.dart' as html;

import '../campus/uct_content.dart';
import 'shuttle_timetable.dart';

typedef PublishedRoute = ({
  String guideId,
  String number,
  String name,
  String notice,
  Uri source,
});

List<PublishedRoute> publishedRoutes(UctContent content) =>
    publishedRouteItems(content.guides['23012'] ?? const []);

List<PublishedRoute> publishedRouteItems(List<GuideItem> items) {
  final routes = <PublishedRoute>[];
  for (final item in items.expand((item) => item.descendants)) {
    final document = html.parse(item.html);
    final source = document.querySelector('iframe')?.attributes['src'];
    final uri = Uri.tryParse(source ?? '');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'docs.google.com' ||
        !uri.path.endsWith('/pubhtml')) {
      continue;
    }
    final match = RegExp(r'^([\d/]+)\.\s*(.+)$').firstMatch(item.title);
    for (final element in document.querySelectorAll('style, script, iframe')) {
      element.remove();
    }
    routes.add((
      guideId: item.id,
      number: match?[1] ?? 'N',
      name: shuttleRouteName(match?[2] ?? item.title),
      notice: (document.body?.text ?? '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
      source: uri.replace(query: '', fragment: ''),
    ));
  }
  return routes;
}

/// Read Google’s published tab list without evaluating its JavaScript. Route
/// diagram tabs have no departures and are exposed through the original source.
List<({String label, String gid})> publishedTabs(String source) {
  final tabs = <({String label, String gid})>[];
  final pattern = RegExp(
    r'items\.push\(\{name:\s*("(?:\\.|[^"\\])*"),.*?gid:\s*"(-?\d+)"',
    dotAll: true,
  );
  for (final m in pattern.allMatches(source)) {
    final label = (jsonDecode(m[1]!) as String)
        .replaceFirst(RegExp(r'^\|\s*'), '')
        .trim();
    if (label.isNotEmpty && !tabs.any((t) => t.gid == m[2])) {
      tabs.add((label: label, gid: m[2]!));
    }
  }
  if (tabs.isEmpty) throw const FormatException('No published timetable tabs');

  return tabs;
}

String timetableNotice(List<Timetable> tabs) => tabs
    .expand((t) => t.notes)
    .where(
      (n) => RegExp(
        'timetable|schedule|effective|consolidation|exam|vacation',
        caseSensitive: false,
      ).hasMatch(n),
    )
    .toSet()
    .take(3)
    .join('\n');
