import 'dart:convert';

import 'package:ridge/data/campus/building_source.dart';
import 'package:ridge/data/live/live_data.dart';
import 'package:ridge/data/live/live_storage.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/campus_snapshots.dart';

void main() {
  useCampusSnapshots();
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Visible table parsing skips hidden rows and expands merged cells', () {
    final rows = parsePublishedTable(
      '<table class="waffle"><tr><th>1</th><td>A</td><td>B</td></tr><tr style="display:none"><td>10:00</td><td>10:10</td></tr><tr><td colspan="2">Route change</td></tr><tr><td>11:00</td><td>11:10</td></tr></table>',
    );
    expect(rows, [
      ['A', 'B'],
      ['Route change', ''],
      ['11:00', '11:10'],
    ]);
    expect(
      () => parsePublishedTable('<html>Error</html>'),
      throwsFormatException,
    );
  });
  test(
    'Route fixtures parse service days and distinct stop patterns',
    () async {
      final data = jsonDecode(
        await rootBundle.loadString('assets/data/shuttles.json'),
      ) as Map<String, dynamic>;
      final routes = (data['routes'] as List)
          .map(
            (r) => ShuttleRoute.fromJson(Map<String, dynamic>.from(r as Map)),
          )
          .toList();
      expect(routes.length, 15);
      expect(routes.map((r) => r.id).toSet().length, 15);
      for (final route in routes) {
        expect(route.tabs, isNotEmpty, reason: route.name);
        for (final tab in route.tabs) {
          expect(
            tab.sections.first.stopColumns,
            isNotEmpty,
            reason: '${route.name}: ${tab.label}',
          );
          expect(
            tab.sections.first.stopColumns.any(
              (col) => tab.sections.first.departures(col).isNotEmpty,
            ),
            isTrue,
          );
        }
      }
      final claremont = routes.first;
      expect(claremont.tabs.first.headers.take(3), [
        'UC SOUTH',
        'CLAREMONT',
        'TUGWELL',
      ]);
      expect(claremont.tabs.first.sections.first.departures(1).first, '07:10');
      expect(claremont.tabs.length, 2);
      expect(claremont.tabs.first.sections.length, 3);
      expect(claremont.tabs.first.sections[1].headers[1], 'ROSCOMMON HOUSE');
      expect(
        claremont.tabs.first.sections.first.departures(0),
        isNot(contains('23:15')),
      );
      expect(claremont.tabs.first.sections.last.departures(0), [
        '20:55',
        '22:05',
      ]);
      final tugwell = Timetable(
        label: 'Test',
        gid: '0',
        rows: [
          ['STOP', 'STOP', 'STOP'],
          ['6:00', '6:10', '6:20'],
        ],
      );
      expect(
        tugwell.sections.first.stopLabel(1),
        isNot(tugwell.sections.first.stopLabel(2)),
      );
    },
  );
  test(
    'Refresh persists a validated timetable and offline loading restores it',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final client = MockClient((request) async {
        expect(request.url.host, 'docs.google.com');
        expect(request.url.path, endsWith('/pubhtml/sheet'));
        expect(request.url.queryParameters['headers'], 'false');
        return http.Response(
          '<table class="waffle"><tr><td>STOP ONE</td><td>STOP TWO</td></tr><tr><td>6:05</td><td>6:15</td></tr></table>',
          200,
        );
      });
      final store = CampusStore(prefs, client: client);
      await store.load();
      final updated = await store.refreshRoute(store.routes.first);
      expect(updated.tabs.first.sections.first.departures(0), ['06:05']);
      expect(updated.checkedAt, isNotNull);
      final offline = CampusStore(prefs);
      await offline.load();
      expect(offline.routes.first.tabs.first.sections.first.departures(0), [
        '06:05',
      ]);
      store.dispose();
      offline.dispose();
    },
  );
  test('Invalid network responses never replace the saved snapshot', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = CampusStore(
      prefs,
      client: MockClient(
        (_) async => http.Response('<html>Sign in</html>', 200),
      ),
    );
    await store.load();
    final before = store.routes.first.encode();
    await expectLater(
      store.refreshRoute(store.routes.first),
      throwsFormatException,
    );
    expect(store.routes.first.encode(), before);
    expect(prefs.getString('schedule:visible-v1:0'), isNull);
    store.dispose();
  });
  test('live guide workbook changes and newly published tabs replace the route inventory atomically', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var failDay = false;
    final store = CampusStore(
      prefs,
      client: MockClient((r) async {
        if (!r.url.path.endsWith('/sheet')) {
          return http.Response(
            'items.push({name: "New weekdays", pageUrl:"x", gid: "10"});items.push({name: "Saturday", pageUrl:"x", gid: "20"});items.push({name: "Route map", pageUrl:"x", gid: "30"});',
            200,
          );
        }
        if (r.url.queryParameters['gid'] == '30') {
          return http.Response('<img alt="Route diagram">', 200);
        }
        if (failDay && r.url.queryParameters['gid'] == '20') {
          return http.Response('<html>Sign in</html>', 200);
        }
        return http.Response(
          '<table class="waffle"><tr><td>NEW STOP</td><td>UPPER CAMPUS</td></tr><tr><td>07:15</td><td>07:35</td></tr></table>',
          200,
        );
      }),
    );
    await store.load();
    store.content.guides['23012'] = [
      GuideItem.fromJson({
        'itemNo': 'new-source',
        'desc': '1. Claremont revised',
        'htmlContent': '<iframe src="https://docs.google.com/spreadsheets/d/e/new-workbook/pubhtml"></iframe>',
      }, menuId: '23012'),
    ];
    await store.refreshShuttleCatalogue();
    final route = store.routes.single;
    expect(route.id, '0');
    expect(route.name, 'Claremont revised');
    expect(route.sourceUrl, contains('new-workbook'));
    expect(route.tabs.map((t) => t.gid), ['10', '20']);
    expect(route.tabs.first.sections.first.departures(0), ['07:15']);
    final offline = CampusStore(prefs);
    await offline.load();
    expect(offline.routes.single.sourceUrl, route.sourceUrl);
    final before = route.encode();
    failDay = true;
    await expectLater(
      store.refreshRoute(route, discoverTabs: true),
      throwsFormatException,
    );
    expect(store.routes.single.encode(), before);
    store.dispose();
    offline.dispose();
  });
  test(
    'Saved items and theme preferences persist independently of connectivity',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = CampusStore(prefs);
      await store.load();
      await store.toggleFavorite('route:0');
      final restored = CampusStore(prefs);
      expect(restored.isFavorite('route:0'), isTrue);
      await restored.toggleFavorite('route:0');
      expect(restored.isFavorite('route:0'), isFalse);
      store.dispose();
      restored.dispose();
    },
  );
  test(
    'Buildings come from UCT’s own page, and only when one is opened',
    () async {
      SharedPreferences.setMockInitialValues({});
      final asked = <Uri>[];
      final page = [
        '<article class="node--view-mode-full"><table><tr><th>Building</th><th>Campus</th>',
        '<th>Co-ordinates</th></tr>',
        '<tr><td>Menzies Building</td><td>Upper Campus</td><td>D4</td></tr>',
        for (var i = 1; i < 24; i++)
          '<tr><td>Hall $i</td><td>Middle Campus</td><td>B$i</td></tr>',
        '</table></article>',
      ].join();
      final store = CampusStore(
        await SharedPreferences.getInstance(),
        client: MockClient((_) async => http.Response('', 503)),
        live: LiveData(
          client: MockClient((request) async {
            asked.add(request.url);
            return http.Response(
              page,
              200,
              headers: {'content-type': 'text/html; charset=utf-8'},
            );
          }),
          storage: LiveStorage.memory(),
        ),
      );
      await store.load();
      expect(store.buildings, isEmpty);
      expect(asked, isEmpty, reason: 'starting Ridge asks nobody');

      var changes = 0;
      store.addListener(() => changes++);
      await store.live.feed(buildingDirectory).open();
      expect(asked, hasLength(1));
      expect(store.buildings, hasLength(24));
      expect(store.buildings.any((b) => b.matches('Menzies')), isTrue);
      expect(changes, greaterThan(0), reason: 'Search and Saved listen here');
      store.dispose();
    },
  );
  test('global sign-out clears secondary credentials and primary session before closing personal routes', () async {
    SharedPreferences.setMockInitialValues({});
    final events = <String>[];
    final portal = StudentPortal(
      cookieReader: () async => '',
      cookieClearer: () async {
        events.add('primary');
      },
      client: MockClient(
        (_) async => throw StateError(
          'No network logout is needed for this synthetic signed-out session',
        ),
      ),
    );
    final store = CampusStore(
      await SharedPreferences.getInstance(),
      portal: portal,
      secondarySignOut: () async {
        events.add('secondary');
      },
    );
    store.onSignedOut = () => events.add('routes');
    await store.signOut();
    expect(events, ['secondary', 'primary', 'routes']);
    expect(portal.authenticated, isFalse);
    store.dispose();
  });
}
