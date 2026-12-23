import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final hasSnapshots = manifest.listAssets().any(
      (asset) => asset.startsWith('assets/data/') && asset.endsWith('.json'),
    );
    if (!hasSnapshots) return;

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (_) async => null);
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
  });

  test('Missing snapshots allow startup and a later content refresh', () async {
    var online = false;
    final portal = StudentPortal(
      cookieReader: () async => '',
      client: MockClient((request) async {
        if (!online) return http.Response('', 503);
        final body = switch (request.url.pathSegments[1]) {
          'startupmep' => {
            'menu': [
              {'code': 'test-guide', 'desc': 'Example service'},
            ],
          },
          'pg' => {
            'content': [
              {'menuCode': 'test-guide', 'items': []},
            ],
          },
          'mapsdata' => {
            'maps': [
              {'code': 'test-campus', 'desc': 'Example campus'},
            ],
            'positions': {
              'test-place': {'desc': 'Example library'},
            },
          },
          _ => throw StateError('Unexpected request: ${request.url}'),
        };
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    portal.authenticated = true;
    final store = CampusStore(
      await SharedPreferences.getInstance(),
      portal: portal,
    );
    addTearDown(store.dispose);

    await store.load();
    expect(store.content.features, isEmpty);
    expect(store.buildings, isEmpty);
    expect(store.routes, isEmpty);

    await store.content.refresh();
    expect(store.content.error, startsWith('UCT isn’t answering right now.'));

    online = true;
    await store.content.refresh(force: true);
    expect(store.content.error, isNull);
    expect(store.content.features.single.title, 'Example service');
    expect(store.content.positions['test-place']?.name, 'Example library');
  });

  test('Saved shuttle routes work without the bundled timetable', () async {
    final route = ShuttleRoute.fromJson({
      'id': 'sample-route',
      'number': '1',
      'name': 'Example shuttle',
      'notice': '',
      'sourceUrl': 'https://docs.google.com/spreadsheets/d/e/example/pubhtml',
      'tabs': [
        {
          'label': 'Weekday',
          'gid': '1',
          'rows': [
            ['Stop A', 'Stop B'],
            ['08:00', '08:10'],
          ],
        },
      ],
    });
    SharedPreferences.setMockInitialValues({
      'shuttleInventory': jsonEncode([route.toJson()]),
    });
    final store = CampusStore(await SharedPreferences.getInstance());
    addTearDown(store.dispose);

    await store.load();

    expect(store.routes.single.name, 'Example shuttle');
  });
}
