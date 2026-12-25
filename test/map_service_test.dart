import 'dart:convert';
import 'dart:io';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/maps/map_service.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/features/campus/campus_tiles.dart';
import 'package:ridge/theme/ridge_theme.dart';

/// The rules of OpenStreetMap's map pictures, as far as code can keep them:
/// https://operations.osmfoundation.org/policies/tiles/
void main() {
  Map<String, Object?> written() =>
      jsonDecode(File('config/map.json').readAsStringSync())
          as Map<String, Object?>;
  MapService read(Object? data) =>
      parseMapService(LiveReply.text(jsonEncode(data)));

  test('the file that installed versions read is in order', () {
    final service = read(written());
    expect(service.credit, contains('©'));
    if (service.tiles.contains('openstreetmap.org')) {
      expect(service, MapService.openStreetMap);
      expect(
        service.tiles,
        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        reason: 'the only address they allow',
      );
    }
  });

  test('another map can take over, with its own credit', () {
    final service = read({
      'tiles': 'https://maps.example.org/{z}/{x}/{y}.png',
      'credit': '© Example Maps',
      'licence': 'https://maps.example.org/terms',
    });
    expect(service.credit, '© Example Maps');
    expect(service.report, isNull);
  });

  test('a file that is broken or not safe is refused', () {
    for (final wrong in [
      {'tiles': 'http://tile.openstreetmap.org/{z}/{x}/{y}.png'},
      {'tiles': 'https://tile.openstreetmap.org/map.png'},
      {'tiles': null},
      {'credit': ' '},
      {'licence': 'javascript:alert(1)'},
      {'report': 'somewhere'},
    ]) {
      expect(
        () => read({...written(), ...wrong}),
        throwsFormatException,
        reason: '$wrong',
      );
    }
    expect(() => read(<String>[]), throwsFormatException);
  });

  test('Ridge gives its own name and version', () {
    final version = RegExp(
      r'^version: (\d+\.\d+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())![1];
    expect(mapUserAgent, startsWith('Ridge/$version (+https://'));
  });

  // One pixel.
  final picture = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
    '60e6kgAAAABJRU5ErkJggg==',
  );

  testWidgets('a request names Ridge, skips no cache and loads one zoom', (
    tester,
  ) async {
    final asked = <Map<String, String>>[];
    final paths = <String>[];
    var open = 0;
    var most = 0;
    await tester.runAsync(() async {
      final before = HttpOverrides.current;
      HttpOverrides.global = null;
      final kept = await Directory.systemTemp.createTemp('ridge_map');
      BuiltInMapCachingProvider.getOrCreateInstance(cacheDirectory: kept.path);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        paths.add(request.uri.path);
        final headers = <String, String>{};
        request.headers.forEach((name, values) => headers[name] = values.first);
        asked.add(headers);
        open++;
        if (open > most) most = open;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        open--;
        request.response.headers.set('cache-control', 'max-age=60');
        request.response.headers.set('age', '0');
        request.response.add(picture);
        await request.response.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: FlutterMap(
            options: const MapOptions(
              initialCenter: LatLng(-33.9576, 18.4607),
              initialZoom: 16,
            ),
            children: [
              CampusTiles(
                onError: () {},
                service: MapService(
                  tiles: 'http://127.0.0.1:${server.port}/{z}/{x}/{y}.png',
                  credit: '© Example',
                  licence: 'https://example.org',
                ),
              ),
            ],
          ),
        ),
      );
      // Until every picture of the first view is there.
      for (var quiet = 0, before = 0; quiet < 10; before = asked.length) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        quiet = asked.isEmpty || asked.length > before || open > 0
            ? 0
            : quiet + 1;
      }
      await tester.pumpWidget(const SizedBox());
      await server.close(force: true);
      await BuiltInMapCachingProvider.getOrCreateInstance().destroy();
      await kept.delete(recursive: true);
      HttpOverrides.global = before;
    });

    expect(asked, isNotEmpty);
    for (final headers in asked) {
      expect(headers['user-agent'], mapUserAgent);
      expect(headers.keys, isNot(contains('referer')));
      expect(headers.keys, isNot(contains('cache-control')));
      expect(headers.keys, isNot(contains('pragma')));
    }
    expect({for (final path in paths) path.split('/')[1]}, {'16'});
    expect(most, lessThanOrEqualTo(6));
  });
}
