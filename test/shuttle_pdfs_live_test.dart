// Opt in: flutter test test/shuttle_pdfs_live_test.dart \
//   --dart-define=VERIFY_LIVE_SHUTTLES=true
//
// Asks UCT once for its shuttle page and for each timetable that it links to,
// and prints what Ridge makes of them. With --dart-define=KEEP_SHUTTLES=<folder>
// the files and the times go there, to be compared with something else.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/shuttles/shuttle_advice.dart';
import 'package:ridge/data/shuttles/shuttle_pdfs.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _keep = String.fromEnvironment('KEEP_SHUTTLES');

/// Passes everything on, and keeps the files that come.
class _Keeping extends http.BaseClient {
  final _http = IOClient(
    HttpClient()..findProxy = HttpClient.findProxyFromEnvironment,
  );

  /// What the next file is called. Its address leads on to another one.
  String name = '';

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final answer = await _http.send(request);
    if (_keep.isEmpty ||
        answer.statusCode != 200 ||
        !'${answer.headers['content-type']}'.contains('pdf')) {
      return answer;
    }
    final bytes = await answer.stream.toBytes();
    File('$_keep/$name.pdf').writeAsBytesSync(bytes);
    return http.StreamedResponse(
      Stream.value(bytes),
      200,
      contentLength: bytes.length,
      headers: answer.headers,
      request: request,
    );
  }

  @override
  void close() => _http.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'every timetable that UCT links to is understood, or has a reason',
    () async {
      final overrides = HttpOverrides.current;
      HttpOverrides.global = null;
      SharedPreferences.setMockInitialValues({});
      final client = _Keeping();
      final live = LiveData(client: client, storage: LiveStorage.memory());
      var today = DateTime.now();
      final pdfs = ShuttlePdfs(
        preferences: await SharedPreferences.getInstance(),
        client: client,
        now: () => today,
      );
      final report = StringBuffer('\n');
      try {
        final feed = live.feed(jammieAdvice);
        await feed.refresh();
        final sheets = feed.value.valueOrNull!.sheets;
        report.writeln('UCT links to ${sheets.length} timetables.');
        for (final sheet in sheets) {
          // Also those whose dates are over, or far off.
          today = sheet.dates.start;
          pdfs.list([sheet]);
          client.name = sheet.link.pathSegments.last;
          expect(
            await pdfs.refresh(const [], asked: true, onChange: () {}),
            null,
          );
          final [pdf] = pdfs.opened;
          final cells = [
            for (final tab in pdf.tabs)
              for (final section in tab.sections)
                for (final row in section.rows) ...row,
          ];
          report
            ..writeln('${sheet.title} (${sheet.link})')
            ..writeln(
              pdf.tabs.isEmpty
                  ? '  refused: ${pdf.reason}'
                  : '  understood: ${pdf.tabs.map((tab) => tab.label).join(', ')}; '
                        '${cells.length} cells, '
                        '${cells.where((cell) => cell.contains(':')).length} times',
            );
          expect(pdf.tabs.isEmpty, pdf.reason != null);
          if (_keep.isNotEmpty) {
            File('$_keep/${client.name}.json').writeAsStringSync(
              jsonEncode({
                for (final tab in pdf.tabs)
                  tab.label: [
                    for (final section in tab.sections)
                      [section.headers, ...section.rows],
                  ],
              }),
            );
          }
        }
      } finally {
        pdfs.close();
        live.dispose();
        client.close();
        HttpOverrides.global = overrides;
        // ignore: avoid_print
        print(report);
      }
    },
    skip: !const bool.fromEnvironment('VERIFY_LIVE_SHUTTLES'),
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
