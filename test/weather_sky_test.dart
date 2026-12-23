import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/features/today/tiles/tile_weather.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/landscape_clock.dart';
import 'package:ridge/ui/landscape/weather_sky.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'support/weather_fixtures.dart';

CampusHour _hour(
  CampusWeatherKind? kind, {
  HourRain rain = HourRain.dry,
  int wind = 15,
  bool mostlyClear = false,
  double? millimetres,
}) => CampusHour(
  time: DateTime.utc(2026, 12, 22, 12),
  temperature: 20,
  kind: kind,
  rain: rain,
  wind: wind,
  mostlyClear: mostlyClear,
  millimetres: millimetres,
);

/// Every sky the forecast can ask for.
final _hours = <String, CampusHour>{
  'unknown': _hour(null),
  'clear': _hour(CampusWeatherKind.clear),
  'clear, strong wind': _hour(CampusWeatherKind.clear, wind: 55),
  'mostly clear': _hour(CampusWeatherKind.partlyCloudy, mostlyClear: true),
  'partly cloudy': _hour(CampusWeatherKind.partlyCloudy),
  'partly cloudy, strong wind': _hour(CampusWeatherKind.partlyCloudy, wind: 55),
  'cloudy': _hour(CampusWeatherKind.overcast),
  'fog': _hour(CampusWeatherKind.fog),
  'a little rain': _hour(CampusWeatherKind.drizzle, rain: HourRain.little),
  'rain': _hour(CampusWeatherKind.rain, rain: HourRain.rain, millimetres: 1),
  'heavy rain': _hour(
    CampusWeatherKind.rain,
    rain: HourRain.rain,
    millimetres: 5,
  ),
  'rain, strong wind': _hour(
    CampusWeatherKind.rain,
    rain: HourRain.rain,
    wind: 55,
  ),
  'thunderstorm': _hour(CampusWeatherKind.thunderstorm, rain: HourRain.rain),
  'snow': _hour(CampusWeatherKind.snow, rain: HourRain.rain),
};

Future<Uint8List> _pixels(
  SkyScene scene,
  Size size,
  double lane,
  double seconds,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  SkyBackPainter(scene, lane).paint(canvas, size);
  SkyAirPainter(
    scene,
    lane,
    clock: LandscapeClock.at(seconds),
  ).paint(canvas, size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.ceil(), size.height.ceil());
  final bytes = await image.toByteData();
  picture.dispose();
  image.dispose();
  return bytes!.buffer.asUint8List();
}

final _linear = Float64List.fromList([
  for (var i = 0; i < 256; i++)
    i / 255 <= .03928
        ? i / 255 / 12.92
        : math.pow((i / 255 + .055) / 1.055, 2.4).toDouble(),
]);

/// The lowest contrast between [ink] and any pixel from [top] down.
double _worst(Uint8List pixels, Size size, double top, Color ink) {
  final own = ink.computeLuminance();
  var low = 1.0, high = 0.0;
  for (var i = top.ceil() * size.width.ceil() * 4; i < pixels.length; i += 4) {
    final light =
        .2126 * _linear[pixels[i]] +
        .7152 * _linear[pixels[i + 1]] +
        .0722 * _linear[pixels[i + 2]];
    if (light < low) low = light;
    if (light > high) high = light;
  }
  return own > .5 ? (own + .05) / (high + .05) : (low + .05) / (own + .05);
}

/// The mean light of every row of pixels.
List<double> _rows(Uint8List pixels, Size size) {
  final width = size.width.ceil() * 4;
  return [
    for (var row = 0; row < pixels.length; row += width)
      () {
        var sum = 0.0;
        for (var i = row; i < row + width; i += 4) {
          sum +=
              .2126 * _linear[pixels[i]] +
              .7152 * _linear[pixels[i + 1]] +
              .0722 * _linear[pixels[i + 2]];
        }
        return sum * 4 / width;
      }(),
  ];
}

void main() {
  setUpAll(loadGalleryFonts);

  test('Words can be read on every pixel of every sky', () async {
    // The tile on a phone of 360, also with text twice as large, and the head
    // of the sheet. Behind the words means everywhere below the open sky.
    const places = [
      (Size(318, 138), SkyHours.lane),
      (Size(318, 184), SkyHours.lane),
      (Size(320, 132), 60.0),
    ];
    final worst = <String, (double, String)>{};
    var n = 0;
    for (final MapEntry(key: name, value: hour) in _hours.entries) {
      for (final brightness in Brightness.values) {
        for (final month in const [6, 12]) {
          // Every twenty minutes while the light changes, else every two hours.
          for (var minute = 0; minute < 24 * 60; minute += 20) {
            final h = minute / 60;
            final turning = month == 6
                ? h > 6.4 && h < 9.4 || h > 15 && h < 19.8
                : h > 4 && h < 7 || h > 17.4 && h < 22;
            if (!turning && minute % 120 != 0) continue;

            final time = DateTime.utc(2026, month, 22, 0, minute);
            final (size, lane) = places[n % places.length];
            final scene = SkyScene(hour, time, brightness);
            final value = _worst(
              await _pixels(scene, size, lane, n * 7.3),
              size,
              lane,
              scene.ink,
            );
            n++;
            final key = '$name, ${brightness.name}';
            if (value < (worst[key]?.$1 ?? 99)) {
              worst[key] = (value, '$time on $size');
            }
          }
        }
      }
    }
    for (final MapEntry(:key, value: (contrast, where)) in worst.entries) {
      expect(contrast, greaterThanOrEqualTo(4.5), reason: '$key, $where');
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('The sky has what the forecast has, and nothing else', () {
    final at = DateTime.utc(2026, 12, 22, 12, 20);
    SkyScene sky(String name) => SkyScene(_hours[name]!, at, Brightness.light);

    expect(
      {for (final name in _hours.keys) name: sky(name).clouds},
      {
        'unknown': SkyClouds.unknown,
        'clear': SkyClouds.wisps,
        'clear, strong wind': SkyClouds.wisps,
        'mostly clear': SkyClouds.few,
        'partly cloudy': SkyClouds.some,
        'partly cloudy, strong wind': SkyClouds.some,
        'cloudy': SkyClouds.full,
        'fog': SkyClouds.mist,
        'a little rain': SkyClouds.full,
        'rain': SkyClouds.full,
        'heavy rain': SkyClouds.full,
        'rain, strong wind': SkyClouds.full,
        'thunderstorm': SkyClouds.full,
        'snow': SkyClouds.full,
      },
    );
    expect(
      {
        for (final name in _hours.keys)
          if (sky(name).rain != SkyRain.none) name: sky(name).rain,
      },
      {
        'a little rain': SkyRain.little,
        'rain': SkyRain.steady,
        'heavy rain': SkyRain.heavy,
        'rain, strong wind': SkyRain.steady,
        'thunderstorm': SkyRain.steady,
        'snow': SkyRain.steady,
      },
    );
    // The sun only where it can be seen, and never when nobody speaks of it.
    expect(sky('unknown').isOpen, isFalse);
    expect(sky('clear').isOpen, isTrue);
    expect(sky('partly cloudy').isOpen, isTrue);
    expect(sky('cloudy').isOpen, isFalse);
    expect(sky('clear').wind, SkyWind.calm);
    expect(sky('clear, strong wind').wind, SkyWind.strong);
    expect(sky('thunderstorm').storm, isTrue);
    expect(sky('rain, strong wind').storm, isFalse);
  });

  test('Rain falls through a sky only when it is forecast', () async {
    // Two moments of rain differ below the clouds. Without rain nothing moves
    // there.
    const size = Size(318, 138);
    final at = DateTime.utc(2026, 12, 22, 12, 20);
    Future<bool> moves(String name) async {
      final scene = SkyScene(_hours[name]!, at, Brightness.light);
      final a = await _pixels(scene, size, SkyHours.lane, 10);
      final b = await _pixels(scene, size, SkyHours.lane, 10.4);
      for (var i = 110 * 318 * 4; i < a.length; i++) {
        if ((a[i] - b[i]).abs() > 3) return true;
      }
      return false;
    }

    for (final name in _hours.keys) {
      expect(await moves(name), switch (name) {
        'a little rain' || 'rain' || 'heavy rain' => isTrue,
        'rain, strong wind' || 'thunderstorm' || 'snow' => isTrue,
        _ => isFalse,
      }, reason: name);
    }
  });

  test('The more it rains, the heavier the sky, and never black', () async {
    const size = Size(318, 138);
    for (final hour in const [2, 13]) {
      for (final brightness in Brightness.values) {
        // The light of the open strip, where the clouds are.
        final light = <double>[];
        for (final name in ['cloudy', 'a little rain', 'rain', 'heavy rain']) {
          final pixels = await _pixels(
            SkyScene(
              _hours[name]!,
              DateTime.utc(2026, 12, 22, hour),
              brightness,
            ),
            size,
            SkyHours.lane,
            3,
          );
          light.add(_rows(pixels, size).take(40).reduce((a, b) => a + b) / 40);
        }
        final where = '$hour h, ${brightness.name}: $light';
        for (var i = 1; i < light.length; i++) {
          expect(light[i], lessThan(light[i - 1]), reason: where);
        }
        // Dry and rain can be told apart at a glance.
        expect(
          (light[0] + .05) / (light[2] + .05),
          greaterThan(hour == 2 ? 1.12 : 1.35),
          reason: where,
        );
        expect(light.last, greaterThan(.012), reason: where);
      }
    }
  });

  test('Snow does not fall out of rain clouds', () async {
    const size = Size(318, 138);
    final at = DateTime.utc(2026, 7, 14, 12);
    Future<double> light(String name) async => _rows(
      await _pixels(
        SkyScene(_hours[name]!, at, Brightness.light),
        size,
        SkyHours.lane,
        3,
      ),
      size,
    ).take(20).reduce((a, b) => a + b);

    // One after the other, as both keep their painted clouds.
    final rain = await light('rain');
    final snow = await light('snow');
    expect(snow, greaterThan(rain * 1.2));
  });

  test('Under a closed sky the light runs out one way', () async {
    const size = Size(318, 138);
    for (final hour in const [2, 8, 13, 19]) {
      for (final brightness in Brightness.values) {
        final scene = SkyScene(
          _hours['cloudy']!,
          DateTime.utc(2026, 12, 22, hour),
          brightness,
        );
        final rows = _rows(
          await _pixels(scene, size, SkyHours.lane, 3),
          size,
        ).skip(56).toList();
        final down = rows.last < rows.first;
        for (var i = 1; i < rows.length; i++) {
          final step = down ? rows[i] - rows[i - 1] : rows[i - 1] - rows[i];
          expect(step, lessThan(.004), reason: '$hour h, ${brightness.name}');
        }
      }
    }
  });

  test('The sun crosses the sky from left to right', () {
    Offset sun(int hour, [int minute = 0]) => SkyBackPainter(
      SkyScene(
        _hours['clear']!,
        DateTime.utc(2026, 12, 22, hour, minute),
        Brightness.light,
      ),
      SkyHours.lane,
    ).place(const Size(320, 138));

    expect(sun(6).dx, lessThan(60));
    expect(sun(12, 45).dx, closeTo(160, 8));
    expect(sun(19, 30).dx, greaterThan(260));
    expect(sun(12, 45).dy, lessThan(sun(8).dy));
    expect(sun(17).dy, lessThan(sun(19, 30).dy));
    // It never stands behind the words.
    for (var hour = 0; hour < 24; hour++) {
      expect(sun(hour).dy, lessThanOrEqualTo(SkyHours.lane - 11));
    }
  });

  test('Only an open sky turns red, and only in the hour before sunset', () {
    // Sunset is at 19:57.
    double red(CampusWeatherKind kind, [int hour = 19]) {
      final color = SkyScene(
        _hour(kind),
        DateTime.utc(2026, 12, 22, hour, 30),
        Brightness.light,
      ).pale;
      return color.r - color.b;
    }

    expect(red(CampusWeatherKind.clear), greaterThan(0));
    expect(red(CampusWeatherKind.clear, 18), lessThan(0));
    expect(red(CampusWeatherKind.overcast), lessThan(0));
    expect(red(CampusWeatherKind.rain), lessThan(0));
  });

  test('The night is lighter than the page it stands on', () {
    final page = ridgeTheme(Brightness.dark).scaffoldBackgroundColor;
    for (final name in ['clear', 'partly cloudy', 'cloudy']) {
      final scene = SkyScene(
        _hours[name]!,
        DateTime.utc(2026, 12, 22, 1),
        Brightness.dark,
      );
      expect(
        scene.zenith.computeLuminance(),
        greaterThan(page.computeLuminance()),
        reason: name,
      );
    }
  });

  group('The clouds', () {
    final now = DateTime.utc(2026, 12, 22, 14);

    Future<ScrollController> page(
      WidgetTester tester, {
      bool still = false,
      bool shown = true,
    }) async {
      final weather = CampusWeatherController(
        client: forecastClient((_) => forecastReply(now, code: 2)),
      );
      addTearDown(weather.dispose);
      await weather.refresh();
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(800, 600),
              disableAnimations: still,
            ),
            child: TickerMode(
              enabled: shown,
              child: Scaffold(
                body: SingleChildScrollView(
                  controller: scroll,
                  child: Column(
                    children: [
                      CampusWeatherTile(weather: weather, now: now),
                      const SizedBox(height: 2000),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return scroll;
    }

    bool drifts(WidgetTester tester) =>
        tester.state<WeatherSkyState>(find.byType(WeatherSky)).drifts;

    testWidgets('drift slowly, and rest while nobody can see them', (
      tester,
    ) async {
      final scroll = await page(tester);
      expect(drifts(tester), isTrue);

      scroll.jumpTo(900);
      await tester.pump();
      expect(drifts(tester), isFalse);
      final before = LandscapeClock.instance.seconds;
      await tester.pump(const Duration(seconds: 3));
      expect(LandscapeClock.instance.seconds, before);

      scroll.jumpTo(0);
      await tester.pump();
      expect(drifts(tester), isTrue);

      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(drifts(tester), isFalse);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(drifts(tester), isTrue);
    });

    testWidgets('stand still with reduced motion and on a covered page', (
      tester,
    ) async {
      await page(tester, still: true);
      expect(drifts(tester), isFalse);
      await page(tester, shown: false);
      expect(drifts(tester), isFalse);
    });
  });

  testWidgets('Another sky fades in, the same one a minute later does not', (
    tester,
  ) async {
    Future<void> show(CampusHour hour, int minute, {bool still = false}) =>
        tester.pumpWidget(
          MaterialApp(
            theme: ridgeTheme(Brightness.light),
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: still),
              child: Center(
                child: SizedBox(
                  width: 320,
                  height: 138,
                  child: WeatherSky(
                    scene: SkyScene(
                      hour,
                      DateTime.utc(2026, 12, 22, 12, minute),
                      Brightness.light,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    int skies() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .where((paint) => paint.painter is SkyBackPainter)
        .length;

    await show(_hours['clear']!, 20);
    expect(skies(), 1);
    await show(_hours['clear']!, 21);
    expect(skies(), 1);
    await show(_hours['cloudy']!, 21);
    expect(skies(), 2);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(skies(), 1);
    await show(_hours['clear']!, 21, still: true);
    expect(skies(), 1);
  });
}
