import 'dart:async';
import 'dart:convert';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/shuttles/published_shuttles.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/campus_snapshots.dart';

class _RecordingAssets extends CachingAssetBundle {
  final reads = <String>[];

  @override
  Future<ByteData> load(String key) {
    reads.add(key);
    return rootBundle.load(key);
  }
}

void main() {
  useCampusSnapshots();
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> catalogue, guide, maps;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final data = await Future.wait(
      [
        'services',
        'pocket_guide',
        'campus_maps',
      ].map((n) => rootBundle.loadString('assets/data/$n.json')),
    );
    catalogue = object(jsonDecode(data[0]));
    guide = object(jsonDecode(data[1]));
    maps = object(jsonDecode(data[2]));
  });
  Future<UctContent> make(
    Future<http.Response> Function(http.Request) handler, {
    DateTime Function() now = DateTime.now,
  }) async {
    final portal = StudentPortal(
      client: MockClient(handler),
      cookieReader: () async => 'own-session=test',
      cookieWriter: (_, _) async {},
    );
    addTearDown(portal.dispose);
    final content = UctContent(
      portal,
      await SharedPreferences.getInstance(),
      now: now,
    );
    await content.load();
    addTearDown(content.dispose);
    return content;
  }

  test(
    'Failed content polling backs off while an explicit refresh can retry',
    () async {
      final start = DateTime.utc(2026, 11, 18, 10);
      var now = start;
      var requests = 0;
      var available = false;
      final content = await make((request) async {
        requests++;
        if (!available) return http.Response('', 503);
        final path = request.url.path;
        return http.Response(
          jsonEncode(
            path.contains('startupmep')
                ? catalogue
                : path.contains('/pg/')
                ? guide
                : maps,
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }, now: () => now);

      await content.refresh();
      expect(requests, 3);
      expect(content.error, isNotNull);

      now = start.add(const Duration(minutes: 1));
      await content.refresh();
      expect(requests, 3);

      now = start.add(const Duration(minutes: 2));
      await content.refresh();
      expect(requests, 6);

      now = start.add(const Duration(minutes: 5));
      await content.refresh();
      expect(requests, 6);

      available = true;
      await content.refresh(force: true);
      expect(requests, 9);
      expect(content.error, isNull);
      expect(content.updatedAt, now);

      available = false;
      now = start.add(const Duration(minutes: 20));
      await content.refresh();
      expect(requests, 12);
      now = start.add(const Duration(minutes: 22));
      await content.refresh();
      expect(requests, 15);
    },
  );

  test('Startup reads bundled assets only when the cache needs them', () async {
    final portal = StudentPortal(cookieReader: () async => '');
    addTearDown(portal.dispose);
    final preferences = await SharedPreferences.getInstance();
    final checkedAt = DateTime.utc(2026, 11, 15);

    String cache(Map<String, dynamic> config, Object geography) => jsonEncode({
      'config': config,
      'guide': guide,
      'maps': geography,
      'at': checkedAt.toIso8601String(),
    });

    Future<UctContent> load(String source, _RecordingAssets assets) async {
      await preferences.setString('uct-content:13307', source);
      final content = UctContent(portal, preferences, assets: assets);
      addTearDown(content.dispose);
      await content.load();
      return content;
    }

    final currentAssets = _RecordingAssets();
    final current = await load(cache(catalogue, maps), currentAssets);
    expect(current.features, isNotEmpty);
    expect(current.updatedAt, checkedAt);
    expect(currentAssets.reads, isEmpty);

    final legacyConfig = {...catalogue}..remove('productContent');
    final legacyAssets = _RecordingAssets();
    final legacy = await load(cache(legacyConfig, maps), legacyAssets);
    expect(legacy.config['productContent'], catalogue['productContent']);
    expect(legacyAssets.reads, ['assets/data/services.json']);

    final fallbackAssets = _RecordingAssets();
    final fallback = await load(cache(catalogue, {}), fallbackAssets);
    expect(fallback.maps, isNotEmpty);
    expect(fallback.updatedAt, isNull);
    expect(
      fallbackAssets.reads,
      unorderedEquals([
        'assets/data/services.json',
        'assets/data/pocket_guide.json',
        'assets/data/campus_maps.json',
      ]),
    );
  });

  test('sample services have a native reader or published action', () async {
    final content = await make((_) async => http.Response('', 503));
    expect(content.features, hasLength(4));
    expect(content.visibleFeatures, hasLength(3));
    for (final f in content.visibleFeatures) {
      expect(
        f.action.isNotEmpty ||
            f.feeds.isNotEmpty ||
            f.banners.isNotEmpty ||
            (content.guides[f.id]?.isNotEmpty ?? false) ||
            content.component(f.kind) != null ||
            ['LOC', 'CAL'].contains(f.kind),
        isTrue,
        reason: 'Unrouted: ${f.title}',
      );
    }
    expect(content.maps, hasLength(3));
    expect(content.positions, hasLength(7));
    for (final m in content.maps) {
      for (final id in m.positionIds) {
        expect(
          content.positions.containsKey(id),
          isTrue,
          reason: '${m.name}: $id',
        );
      }
    }
    expect(content.item('sample-link')!.html, contains('campusm://openURL'));
    expect(content.item('sample-child'), isNotNull);
    expect(publishedRoutes(content), hasLength(15));
    expect(
      content.visibleFeatures.map((f) => f.id),
      content.features.where((f) => f.kind != 'CONTAINER').map((f) => f.id),
    );
  });
  test('live additions and changed guides/positions propagate and persist per profile; TTL limits requests', () async {
    var requests = 0;
    final content = await make((r) async {
      requests++;
      final value = r.url.path.contains('startupmep')
          ? {
              ...catalogue,
              'menu': [
                ...records(catalogue['menu']),
                {
                  'code': 'new',
                  'desc': 'New university service',
                  'menuRefCode': 'TILE',
                  'action': 'https://uct.ac.za/new',
                },
              ],
              'products': {
                'product': [
                  {
                    'name': 'OUTLOOK',
                    'instances': {
                      'instance': {
                        'config': jsonEncode({
                          'connection': {'integrationProfileId': 9988},
                          'token': 'never-cache-this',
                        }),
                      },
                    },
                  },
                ],
              },
            }
          : r.url.path.contains('/pg/')
          ? guide
          : maps;
      return http.Response(
        jsonEncode(value),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    await content.refresh(force: true, profileId: '13307');
    expect(content.feature('new')!.title, 'New university service');
    expect(content.portal.outlookIntegrationProfile, '9988');
    expect(requests, 3);
    await content.refresh();
    expect(requests, 3);
    final prefs = await SharedPreferences.getInstance();
    final cache = prefs.getString('uct-content:13307')!;
    expect(cache, contains('9988'));
    expect(cache, isNot(contains('never-cache-this')));
    final restored = UctContent(content.portal, prefs);
    await restored.load();
    addTearDown(restored.dispose);
    expect(restored.feature('new'), isNotNull);
    await content.setHidden('new', true);
    expect(content.visibleFeatures.any((f) => f.id == 'new'), isFalse);
    await content.reorder(['sample-map', 'sample-library']);
    expect(content.visibleFeatures.first.id, 'sample-map');
    expect(content.orderedFeatures[1].id, 'sample-library');
  });
  test('malformed live maps cannot partly replace a catalogue; last valid cache survives', () async {
    final content = await make(
      (r) async => http.Response(
        jsonEncode(
          r.url.path.contains('startupmep')
              ? {
                  ...catalogue,
                  'menu': [
                    {'code': 'broken', 'desc': 'Partial reply'},
                  ],
                }
              : r.url.path.contains('/pg/')
              ? guide
              : {'maps': [], 'positions': {}},
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    await content.refresh(force: true, profileId: '13307');
    expect(content.error, isNotNull);
    expect(content.feature('broken'), isNull);
    expect(content.maps, hasLength(3));
    expect(content.updatedAt, isNull);
  });
  test(
    'in-flight refresh cannot publish after account generation changes',
    () async {
      final responses = Completer<void>();
      final content = await make((r) async {
        await responses.future;
        return http.Response(
          jsonEncode(
            r.url.path.contains('startupmep')
                ? catalogue
                : r.url.path.contains('/pg/')
                ? guide
                : maps,
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final refresh = content.refresh(force: true, profileId: '13307');
      // Changing generation is exercised by the real sign-out path, including clear.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('ridge/session'),
            (_) async => null,
          );
      await content.portal.signOut();
      responses.complete();
      await refresh;
      expect(
        (await SharedPreferences.getInstance()).getString('uct-content:13307'),
        isNull,
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('ridge/session'), null);
    },
  );
  test(
    'published workbook tab discovery handles escaped labels and diagram tabs',
    () {
      final tabs = publishedTabs(
        r'items.push({name: "Mon - Fri", pageUrl:"https:\/\/docs.google.com", gid: "0"});items.push({name: "| Sat \u0026 Sun", pageUrl:"x", gid: "123"});',
      );
      expect(tabs, [
        (label: 'Mon - Fri', gid: '0'),
        (label: 'Sat & Sun', gid: '123'),
      ]);
      expect(
        () => publishedTabs('<html>Sign in</html>'),
        throwsFormatException,
      );
    },
  );
  test('calendar reminder plan honours each calendar, UTC, deduplication and the pending limit', () {
    StudentEvent event(int i, String calendar) => StudentEvent.fromJson({
      'description1': 'Class $i',
      'start': '2026-11-16T09:00:00+02:00',
      'locationDescription': 'Lecture room',
    }, calendar: calendar);
    final events = [
      event(1, 'Classes'),
      event(1, 'Classes'),
      event(2, 'Events'),
    ];
    final plan = planReminders(events, {
      'Classes': 15,
      'Events': -1,
    }, DateTime.utc(2026, 11, 16, 6));
    expect(plan, hasLength(1));
    expect(plan.single.at, DateTime.utc(2026, 11, 16, 6, 45));
    expect(
      planReminders(events, {'Classes': 15}, DateTime.utc(2026, 11, 16, 7)),
      isEmpty,
    );
    expect(
      planReminders(List.generate(80, (i) => event(i, 'Classes')), {
        'Classes': 0,
      }, DateTime.utc(2026, 11, 15)),
      hasLength(60),
    );
  });
}
