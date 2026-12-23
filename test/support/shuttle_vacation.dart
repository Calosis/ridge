import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shuttle_pdf.dart';

const vacationWords = '(21 Dec 2026 – 10 Jan 2027)';

/// UCT's page about the Jammie, with one or more PDFs, by the end of their
/// address, under each title.
String vacationPage(Map<String, String> sheets, {String note = ''}) => [
  '<html><body><p><strong>Please note:</strong></p><ul>',
  '<li>The timetables below remain valid till 10 January 2027.</li>',
  '<li>Show your sample card before boarding the shuttle.</li>',
  if (note.isNotEmpty) '<li>$note</li>',
  '</ul>',
  for (final MapEntry(key: title, value: links) in sheets.entries) ...[
    '<h4>$title</h4>',
    for (final link in links.split(' '))
      '<a href="/media/$link">Route timetable</a>',
  ],
  '</body></html>',
].join('\n');

const threeSheets = {
  'Route 1: Claremont $vacationWords': '1',
  'Route 11: Obz Square via FHS $vacationWords': '11',
  'Routes 13 and 14: Residence loops $vacationWords': '13',
};

/// UCT for one test: its page and its files, and how often it was asked.
class VacationUct {
  VacationUct({
    Map<String, String> sheets = threeSheets,
    Map<String, Uint8List>? files,
  }) : page = vacationPage(sheets),
       files =
           files ??
           {
             '1': routeOnePdf().build(),
             '11': routeElevenPdf().build(turned: true, bundled: true),
             '13': loopsPdf().build(turned: true),
           };

  String page;
  Map<String, Uint8List> files;
  bool down = false;

  /// Whether Google has the sheets that UCT's guide lists.
  bool sheets = false;

  /// The files that were asked for, in order.
  final asked = <String>[];
  int pages = 0, _open = 0, together = 0;

  late final client = MockClient((request) async {
    if (down) throw http.ClientException('No network');
    final path = request.url.path;
    if (path.endsWith('robots.txt')) return http.Response('', 404);
    if (sheets && request.url.host == 'docs.google.com') {
      return http.Response(
        path.endsWith('/sheet')
            ? '<table class="waffle"><tr><td>UC NORTH</td><td>TUGWELL</td></tr>'
                  '<tr><td>10:02</td><td>10:12</td></tr></table>'
            : 'items.push({name: "Mon - Fri", gid: "0"});',
        200,
      );
    }
    if (!path.startsWith('/media/')) {
      if (!path.contains('uct-shuttle')) return http.Response('', 404);
      pages++;
      return http.Response.bytes(
        utf8.encode(page),
        200,
        headers: {'content-type': 'text/html; charset=utf-8'},
      );
    }
    final name = path.split('/').last;
    asked.add(name);
    if (++_open > together) together = _open;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    _open--;
    final file = files[name];
    return file == null
        ? http.Response('', 503)
        : http.Response.bytes(
            file,
            200,
            headers: {'content-type': 'application/pdf'},
          );
  });
}

/// Nobody is signed in, and UCT's own service does not answer.
class _Portal extends StudentPortal {
  _Portal()
    : super(
        cookieReader: () async => '',
        client: MockClient((_) async => http.Response('{}', 503)),
      );
}

/// Ridge at a moment of the vacation.
class VacationStore extends CampusStore {
  VacationStore(super.preferences, VacationUct uct, DateTime Function() now)
    : super(
        client: uct.client,
        now: now,
        portal: _Portal(),
        live: LiveData(
          client: uct.client,
          storage: LiveStorage.memory(),
          now: now,
        ),
      );

  /// [now] gives instants. [sheets] are the ones Ridge has from the term, and
  /// [saved] what is on the phone; null keeps that as it is.
  static Future<VacationStore> open(
    VacationUct uct, {
    required DateTime Function() now,
    List<ShuttleRoute>? sheets,
    Map<String, Object>? saved,
  }) async {
    if (saved != null) SharedPreferences.setMockInitialValues(saved);
    final store = VacationStore(
      await SharedPreferences.getInstance(),
      uct,
      now,
    );
    await store.load();
    store.routes = sheets ?? termSheets();
    return store;
  }

  /// The sheets are not what is tested here.
  @override
  Future<void> refreshShuttleCatalogue() async {}

  /// Unless it is.
  Future<void> guide() => super.refreshShuttleCatalogue();
}

/// UCT's sheets for the weeks before, which nobody has taken away.
List<ShuttleRoute> termSheets({String dates = '14 - 20 DECEMBER 2026'}) => [
  for (final (id, number, name, stops) in [
    ('0', '1', 'Claremont', ['UC SOUTH', 'CLAREMONT', 'TUGWELL']),
    ('4', '11', 'Obz Square', ['UC NORTH', 'OBZ SQUARE', 'FHS']),
    ('6', '13/14', 'Residence loops', ['UC NORTH', 'KRAMER', 'TUGWELL']),
    ('2', '9', 'Sandown', ['UC NORTH', 'SANDOWN', 'TUGWELL']),
  ])
    ShuttleRoute(
      id: id,
      number: number,
      name: name,
      notice: dates.isEmpty ? '' : 'VACATION TIMETABLE: $dates',
      sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample$id/pubhtml',
      checkedAt: DateTime.utc(2026, 12, 20, 6),
      tabs: [
        Timetable(
          label: 'Mon - Sun',
          gid: '0',
          rows: [
            stops,
            ['10:02', '10:12', '10:22'],
            ['20:02', '20:12', '20:22'],
          ],
        ),
      ],
    ),
];
