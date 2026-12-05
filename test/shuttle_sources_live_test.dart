import 'package:ridge/api/shuttles/place_search.dart';

// Opt in: flutter test test/shuttle_sources_live_test.dart \
//   --dart-define=VERIFY_LIVE_SHUTTLES=true
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ridge/app/campus_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Cape Town place search resolves a real destination', () async {
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    final search = ShuttlePlaceSearch(
      client: IOClient(
        HttpClient()..findProxy = HttpClient.findProxyFromEnvironment,
      ),
    );
    try {
      final results = await search.search('Cavendish Square');
      expect(
        results.any(
          (p) => p.name == 'Cavendish Square' && p.point!.latitude < -33.97,
        ),
        isTrue,
      );
    } finally {
      search.dispose();
      HttpOverrides.global = overrides;
    }
  }, skip: !const bool.fromEnvironment('VERIFY_LIVE_SHUTTLES'));
  test(
    'all published UCT workbooks import their current service-day tabs',
    () async {
      // This isolate only runs the explicitly opted-in public-source audit.
      final overrides = HttpOverrides.current;
      HttpOverrides.global = null;
      SharedPreferences.setMockInitialValues({});
      final store = CampusStore(await SharedPreferences.getInstance());
      try {
        await store.load();
        await store.refreshShuttleCatalogue();
        final pending = store.routes.toList();
        expect(
          pending,
          isNotEmpty,
          reason: 'Supply an authorised local timetable snapshot before this audit.',
        );
        var cursor = 0;
        await Future.wait(
          List.generate(3, (_) async {
            while (cursor < pending.length) {
              final route = pending[cursor++];
              final updated = await store.refreshRoute(
                route,
                discoverTabs: true,
              );
              expect(updated.checkedAt, isNotNull, reason: route.name);
              expect(updated.tabs, isNotEmpty, reason: route.name);
              expect(
                updated.tabs.every((t) => t.sections.isNotEmpty),
                isTrue,
                reason: route.name,
              );
            }
          }),
        );
        expect(store.routes.length, pending.length);
      } finally {
        store.dispose();
        HttpOverrides.global = overrides;
      }
    },
    skip: !const bool.fromEnvironment('VERIFY_LIVE_SHUTTLES'),
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
