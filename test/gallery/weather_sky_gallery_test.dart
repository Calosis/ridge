import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/features/today/tiles/tile_weather.dart';

import '../support/weather_fixtures.dart';
import 'gallery.dart';

/// The weather on a day in summer, by what the student looks out at.
final skies =
    <
      String,
      ({int hour, int minute, int code, int wind, double rain, int? wet})
    >{
      'dawn': (hour: 5, minute: 50, code: 0, wind: 8, rain: 0, wet: null),
      'morning': (hour: 9, minute: 10, code: 1, wind: 12, rain: 0, wet: null),
      'clear': (hour: 13, minute: 20, code: 0, wind: 14, rain: 0, wet: null),
      'part cloud': (
        hour: 15,
        minute: 5,
        code: 2,
        wind: 18,
        rain: 0,
        wet: null,
      ),
      'wind': (hour: 11, minute: 30, code: 2, wind: 52, rain: 0, wet: null),
      'overcast': (hour: 12, minute: 10, code: 3, wind: 20, rain: 0, wet: null),
      'little rain': (
        hour: 14,
        minute: 0,
        code: 3,
        wind: 20,
        rain: .2,
        wet: null,
      ),
      'rain': (hour: 12, minute: 40, code: 3, wind: 30, rain: 1.4, wet: null),
      'storm': (hour: 16, minute: 20, code: 3, wind: 45, rain: 5, wet: 95),
      'mist': (hour: 8, minute: 15, code: 45, wind: 4, rain: 0, wet: null),
      'snow': (hour: 10, minute: 15, code: 3, wind: 10, rain: 1, wet: 73),
      'evening': (hour: 19, minute: 25, code: 1, wind: 16, rain: 0, wet: null),
      'dusk': (hour: 20, minute: 20, code: 2, wind: 16, rain: 0, wet: null),
      'night': (hour: 23, minute: 5, code: 0, wind: 9, rain: 0, wet: null),
      'night cloud': (
        hour: 1,
        minute: 30,
        code: 2,
        wind: 24,
        rain: 0,
        wet: null,
      ),
      'night rain': (
        hour: 22,
        minute: 30,
        code: 3,
        wind: 30,
        rain: 2,
        wet: null,
      ),
    };

void main() {
  setUpAll(loadGalleryFonts);

  galleryTest('Weather skies', (tester, brightness, look) async {
    final all = <(CampusWeatherController, DateTime)>[];
    for (final sky in skies.values) {
      final now = DateTime.utc(2026, 12, 22, sky.hour, sky.minute);
      final weather = CampusWeatherController(
        client: forecastClient(
          (_) => forecastReply(
            now,
            low: 15,
            high: 24,
            code: sky.code,
            wind: sky.wind,
            wet: sky.wet,
            rain: {
              if (sky.rain > 0)
                for (var i = 0; i < 4; i++) sky.hour + i: sky.rain,
            },
          ),
        ),
      );
      addTearDown(weather.dispose);
      await weather.refresh();
      all.add((weather, now));
    }
    for (final (part, from) in const [('a', 0), ('b', 8)]) {
      await pumpGallery(
        tester,
        Scaffold(
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            children: [
              for (final (weather, now) in all.skip(from).take(8))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: CampusWeatherTile(weather: weather, now: now),
                ),
            ],
          ),
        ),
        brightness: brightness,
        size: const Size(360, 1990),
      );
      await shoot(tester, 'skies-$part-$look');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
