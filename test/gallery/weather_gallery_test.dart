import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/features/today/tiles/tile_frame.dart';
import 'package:ridge/features/today/tiles/tile_weather.dart';

import '../support/weather_fixtures.dart';
import 'gallery.dart';

typedef _Sky = ({
  DateTime now,
  double low,
  double high,
  int code,
  int wind,
  Map<int, double> rain,
});

/// One sky for each thing the tile can say.
final _skies = <String, _Sky>{
  'morning': (
    now: DateTime.utc(2026, 10, 20, 9, 10),
    low: 13,
    high: 24,
    code: 1,
    wind: 14,
    rain: const {},
  ),
  'rain': (
    now: DateTime.utc(2026, 7, 14, 12, 40),
    low: 9,
    high: 14,
    code: 3,
    wind: 26,
    rain: const {12: 1.8, 13: 2.4, 14: 1.1, 15: .7, 16: .2},
  ),
  'drizzle': (
    now: DateTime.utc(2026, 12, 22, 14, 30),
    low: 16,
    high: 21,
    code: 3,
    wind: 25,
    rain: const {16: .1, 17: .3},
  ),
  'evening': (
    now: DateTime.utc(2026, 12, 22, 17, 40),
    low: 17,
    high: 31,
    code: 0,
    wind: 46,
    rain: const {},
  ),
  'night': (
    now: DateTime.utc(2026, 12, 22, 22, 5),
    low: 15,
    high: 26,
    code: 0,
    wind: 12,
    rain: const {},
  ),
};

/// The campuses differ by as much as the real ones do.
Future<CampusWeatherController> _weather(_Sky sky) async {
  final weather = CampusWeatherController(
    client: forecastClient(
      (campus) => forecastReply(
        sky.now,
        low: sky.low + campus.index * .5,
        high: sky.high + campus.index * .5,
        code: sky.code,
        wind: sky.wind,
        rain: sky.rain,
      ),
    ),
  );
  addTearDown(weather.dispose);
  await weather.refresh();
  return weather;
}

void main() {
  setUpAll(loadGalleryFonts);

  galleryTest('Weather tiles', (tester, brightness, look) async {
    final all = [
      for (final sky in _skies.values) (await _weather(sky), sky.now),
    ];
    await pumpGallery(
      tester,
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            for (final (weather, now) in all)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: CampusWeatherTile(weather: weather, now: now),
              ),
            TileFrame(
              name: 'Jammie',
              spoken: '',
              onTap: () {},
              child: const TileWords(
                'No times now',
                detail: 'The timetable ended on 20 December',
              ),
            ),
          ],
        ),
      ),
      brightness: brightness,
      size: const Size(412, 1260),
    );
    await shoot(tester, 'weather-tiles-$look');
  });

  galleryTest('Weather sheets', (tester, brightness, look) async {
    final sky = _skies['drizzle']!;
    await pumpGallery(
      tester,
      _tile(await _weather(sky), sky.now),
      brightness: brightness,
    );
    await tester.tap(find.text('Upper Campus'));
    await tester.pumpAndSettle();
    await shoot(tester, 'weather-campuses-$look');
    await tester.tap(find.text('Hiddingh Campus'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Maybe a little rain'));
    await tester.pumpAndSettle();
    await shoot(tester, 'weather-hours-$look');
    await tester.drag(find.text('20:00').last, const Offset(0, -1200));
    await tester.pumpAndSettle();
    await shoot(tester, 'weather-hours-end-$look');
  });

  // Chosen, and nothing there yet; and chosen without a connection.
  galleryTest('Weather that is not there', (tester, brightness, look) async {
    final sky = _skies['drizzle']!;
    var answers = 0;
    final weather = CampusWeatherController(
      client: MockClient((request) async {
        if (answers++ == 0) {
          return http.Response(jsonEncode(forecastReply(sky.now)), 200);
        }
        await Future<void>.delayed(const Duration(seconds: 5));
        return http.Response('', 503);
      }),
    );
    addTearDown(weather.dispose);
    await weather.refresh();
    await pumpGallery(
      tester,
      _tile(weather, sky.now),
      brightness: brightness,
      size: const Size(412, 300),
    );
    weather.choose(Campus.breakwater);
    await tester.pump(const Duration(milliseconds: 600));
    await shoot(tester, 'weather-waiting-$look');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await shoot(tester, 'weather-failed-$look');
  });

  final sky = _skies['evening']!;
  late CampusWeatherController weather;
  setUp(() async => weather = await _weather(sky));
  galleryDeviceTest('weather-tile', () => _tile(weather, sky.now));
  galleryDeviceTest(
    'weather-sheet',
    () => _tile(weather, sky.now),
    visit: (tester, _) async {
      await tester.tap(find.textContaining('Strong wind'));
      await tester.pumpAndSettle();
    },
  );
  galleryDeviceTest(
    'weather-choice',
    () => _tile(weather, sky.now),
    visit: (tester, _) async {
      await tester.tap(find.text('Upper Campus'));
      await tester.pumpAndSettle();
    },
  );
}

Widget _tile(CampusWeatherController weather, DateTime now) => Scaffold(
  body: SafeArea(
    child: ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      children: [CampusWeatherTile(weather: weather, now: now)],
    ),
  ),
);
