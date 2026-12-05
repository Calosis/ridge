// Run from the repository root with: dart run tools/refresh_shuttles.dart
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:ridge/data/shuttles/shuttle_timetable.dart';

Future<void> main() async {
  final file = File('assets/data/shuttles.json');
  if (!await file.exists()) {
    stderr.writeln('Supply a local shuttle snapshot at ${file.path} first.');
    exitCode = 2;
    return;
  }
  final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
  final client = http.Client();
  try {
    for (final item in data['routes'] as List) {
      final route = ShuttleRoute.fromJson(
        Map<String, dynamic>.from(item as Map),
      );
      final tabs = <Map<String, dynamic>>[];
      for (final tab in route.tabs) {
        final source = Uri.parse(route.sourceUrl);
        if (source.scheme != 'https' || source.host != 'docs.google.com') {
          throw const FormatException('Unexpected timetable host');
        }
        final uri = source.replace(
          path: '${source.path}/sheet',
          queryParameters: {'headers': 'false', 'gid': tab.gid},
        );
        final response = await client
            .get(uri)
            .timeout(const Duration(seconds: 20));
        if (response.statusCode != 200) {
          throw HttpException('Timetable fetch failed', uri: uri);
        }
        final table = Timetable.fromPublishedHtml(
          label: tab.label,
          gid: tab.gid,
          source: utf8.decode(response.bodyBytes),
        );
        tabs.add(table.toJson());
      }
      item['tabs'] = tabs;
      stdout.writeln('Updated ${route.name}');
    }
    data['capturedAt'] = DateTime.now().toUtc().toIso8601String();
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(data)}\n',
    );
    await temporary.rename(file.path);
    stdout.writeln(
      'Snapshot updated. Verify source notices and validity dates separately; they have not been changed.',
    );
  } finally {
    client.close();
  }
}
