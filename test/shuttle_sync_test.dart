import 'dart:async';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/campus_snapshots.dart';

const sheet =
    '<table class="waffle"><tr><td>STOP</td><td>CAMPUS</td></tr><tr><td>07:15</td><td>07:30</td></tr></table>';
const tabs = 'items.push({name: "Mon - Fri", gid: "0"});';

void main() {
  useCampusSnapshots();
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<CampusStore> create(
    http.Client client, {
    StudentPortal? portal,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final store = CampusStore(
      await SharedPreferences.getInstance(),
      client: client,
      portal: portal,
    );
    await store.load();
    return store;
  }

  test('simultaneous refreshes share one request and complete', () async {
    var requests = 0;
    final gate = Completer<http.Response>();
    final store = await create(
      MockClient((r) async {
        requests++;
        return gate.future;
      }),
    );
    addTearDown(store.dispose);
    final route = store.routes[1]; // one service-day tab
    final first = store.refreshRoute(route);
    final second = store.refreshRoute(route);
    expect(identical(first, second), isTrue);
    gate.complete(http.Response(sheet, 200));
    final results = await Future.wait([first, second]);
    expect(requests, 1);
    expect(identical(results.first, results.last), isTrue);
    await store.refreshRoute(results.first);
    expect(requests, 2);
  });

  test('a failed route keeps its cache while other routes refresh with bounded concurrency', () async {
    var active = 0, peak = 0;
    String? failedSource;
    final store = await create(
      MockClient((r) async {
        if (!r.url.path.endsWith('/sheet')) {
          active++;
          if (active > peak) peak = active;
          await Future<void>.delayed(const Duration(milliseconds: 3));
          active--;
          if (r.url.toString() == failedSource) {
            return http.Response('Offline', 503);
          }
          return http.Response(tabs, 200);
        }
        return http.Response(sheet, 200);
      }),
    );
    addTearDown(store.dispose);
    store.routes = store.routes.take(4).toList();
    failedSource = store.routes[1].sourceUrl;
    final previous = store.routes[1].encode();
    store.content.guides.clear();
    store.content.profile = '349';
    store.content.updatedAt = DateTime.now();
    await store.syncShuttles();
    expect(peak, lessThanOrEqualTo(6));
    expect(store.routes[1].encode(), previous);
    expect(store.routes.where((r) => r.checkedAt != null).length, 3);
    expect(store.shuttleError, contains('1 route'));
  });

  test('guide dates and the identity of routes with spaced numbers refresh independently of sheets', () async {
    final store = await create(
      MockClient(
        (_) async => throw StateError('No workbook should be fetched'),
      ),
    );
    addTearDown(store.dispose);
    final route = store.routes.firstWhere((r) => r.number.contains('17'));
    store.content.guides['23012'] = [
      GuideItem.fromJson({
        'itemNo': 'route',
        'desc': '10/17. Hiddingh updated',
        'htmlContent':
            '<style>ignored</style><p>CORE TIMETABLE: 23 NOVEMBER - 11 DECEMBER 2026</p><iframe src="${route.sourceUrl}"></iframe>',
      }, menuId: '23012'),
    ];
    await store.refreshShuttleCatalogue();
    expect(store.routes.single.id, route.id);
    expect(
      store.routes.single.notice,
      'CORE TIMETABLE: 23 NOVEMBER - 11 DECEMBER 2026',
    );
    expect(store.routes.single.checkedAt, route.checkedAt);
  });

  test(
    'an old workbook response cannot overwrite a newly discovered source',
    () async {
      final gate = Completer<http.Response>();
      final store = await create(MockClient((_) => gate.future));
      addTearDown(store.dispose);
      final old = store.routes[1];
      final refresh = store.refreshRoute(old);
      final newer = ShuttleRoute(
        id: old.id,
        number: old.number,
        name: old.name,
        notice: 'New notice',
        sourceUrl: '${old.sourceUrl}-replacement',
        tabs: old.tabs,
      );
      store.routes = [newer];
      gate.complete(http.Response(sheet, 200));
      expect(await refresh, same(newer));
      expect(store.routes.single, same(newer));
      expect(
        store.preferences.getString('schedule:visible-v1:${old.id}'),
        isNull,
      );
    },
  );

  test('six routes refresh and publish results before slow campus metadata completes', () async {
    final metadata = Completer<http.Response>();
    addTearDown(() {
      if (!metadata.isCompleted) metadata.complete(http.Response('', 503));
    });
    var active = 0, peak = 0;
    final store = await create(
      MockClient((r) async {
        active++;
        if (active > peak) peak = active;
        await Future<void>.delayed(const Duration(milliseconds: 2));
        active--;
        return http.Response(r.url.path.endsWith('/sheet') ? sheet : tabs, 200);
      }),
      portal: StudentPortal(
        client: MockClient((_) => metadata.future),
        cookieReader: () async => '',
      ),
    );
    addTearDown(store.dispose);
    store.routes = store.routes.take(6).toList();
    store.content.guides.clear();
    var published = false;
    final firstResult = Completer<void>();
    store.addListener(() {
      if (!firstResult.isCompleted &&
          store.routes.any((r) => r.checkedAt != null)) {
        published = true;
        firstResult.complete();
      }
    });
    final refresh = store.syncShuttles();
    await firstResult.future.timeout(const Duration(seconds: 2));
    expect(published, isTrue);
    expect(metadata.isCompleted, isFalse);
    expect(peak, 6);
    metadata.complete(http.Response('', 503));
    await refresh;
    expect(store.shuttleSyncCompleted, 6);
    expect(store.shuttleSyncTotal, 6);
  });

  test('fresh routes skip downloads; recent tab discovery is reused; force rediscovers', () async {
    var discovery = 0, sheets = 0;
    final store = await create(
      MockClient((r) async {
        if (r.url.path.endsWith('/sheet')) {
          sheets++;
          return http.Response(sheet, 200);
        }
        discovery++;
        return http.Response(tabs, 200);
      }),
    );
    addTearDown(store.dispose);
    store.routes = [store.routes[1]];
    store.content.guides.clear();
    store.content.profile = '349';
    store.content.updatedAt = DateTime.now();
    await store.syncShuttles();
    expect(discovery, 1);
    expect(sheets, 1);
    await store.syncShuttles();
    expect(sheets, 1);
    final current = store.routes.single;
    store.routes = [
      ShuttleRoute(
        id: current.id,
        number: current.number,
        name: current.name,
        notice: current.notice,
        sourceUrl: current.sourceUrl,
        tabs: current.tabs,
        checkedAt: DateTime.now().subtract(const Duration(minutes: 6)),
      ),
    ];
    await store.syncShuttles();
    expect(discovery, 1);
    expect(sheets, 2);
    await store.refreshRoute(store.routes.single, discoverTabs: true);
    expect(discovery, 2);
  });

  test('boarding stop preference survives a fresh store', () async {
    final store = await create(MockClient((_) async => http.Response('', 503)));
    await store.setBoardingStop('1', 'ROSCOMMON HOUSE');
    final restored = CampusStore(store.preferences);
    expect(restored.boardingStop('1'), 'ROSCOMMON HOUSE');
    store.dispose();
    restored.dispose();
  });

  test(
    'a refreshed timetable survives reload over a saved catalogue',
    () async {
      final store = await create(
        MockClient((_) async => http.Response(sheet, 200)),
      );
      addTearDown(store.dispose);
      final route = store.routes[1];
      final inventory = '[${route.encode()}]';
      await store.preferences.setString('shuttleInventory', inventory);
      final updated = await store.refreshRoute(route);
      expect(store.preferences.getString('shuttleInventory'), inventory);

      final restored = CampusStore(store.preferences);
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.routes.single.encode(), updated.encode());
    },
  );
}
