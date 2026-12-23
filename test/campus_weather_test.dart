import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/campus_weather.dart';
import 'package:ridge/ui/landscape/campus_landscape_painter.dart';
import 'package:ridge/ui/landscape/landscape_look.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/weather_fixtures.dart';

String forecast(int code, [double temperature = 22.3]) => jsonEncode({
  'current': {
    'temperature_2m': temperature,
    'weather_code': code,
    'time': '2026-11-15T10:00',
  },
});

void main() {
  test('No weather needs an offscreen layer', () {
    for (final weather in [null, ...CampusWeatherKind.values]) {
      for (final hour in [13, 22]) {
        final date = DateTime.utc(2026, 11, 18, hour);
        final scene = LandscapeScene(
          look: LandscapeLook(
            sky: CampusSky.at(date).forWeather(weather),
            light: MountainLight.at(date, weather),
            canvas: RidgeColors.day.canvas,
            weather: weather,
          ),
          date: date,
          height: 340,
          pan: const LandscapePan.still(LandscapeView.today),
          parallax: 20,
        );
        for (final painter in [
          SkyPainter(scene),
          CloudPainter(scene),
          MountainPainter(scene),
          ForegroundPainter(scene),
        ]) {
          expect(
            (Canvas canvas) => painter.paint(canvas, const Size(390, 340)),
            paintsExactlyCountTimes(#saveLayer, 0),
            reason: '$painter $weather',
          );
        }
      }
    }
  });

  group('The hours ahead', () {
    Map<String, dynamic> reply({Object? hourly, Object? daily}) => {
      ...jsonDecode(forecast(63)) as Map<String, dynamic>,
      'hourly': ?hourly,
      'daily': ?daily,
    };
    final hourly = {
      'time': [
        for (final day in ['15', '16'])
          for (var hour = 0; hour < 24; hour++)
            '2026-11-${day}T${'$hour'.padLeft(2, '0')}:00',
      ],
      'temperature_2m': [for (var i = 0; i < 48; i++) 14 + i % 24 / 2],
      'precipitation_probability': [for (var i = 0; i < 48; i++) i],
      'weather_code': [for (var i = 0; i < 48; i++) 61],
      'wind_speed_10m': [for (var i = 0; i < 48; i++) 20.6],
    };
    const daily = {
      'sunset': ['2026-11-15T19:33', '2026-11-16T19:34'],
    };

    test('start with the one that is running, in campus time', () {
      final reading = CampusWeatherReading.fromJson(
        reply(hourly: hourly, daily: daily),
      );
      final ahead = reading.ahead(DateTime.utc(2026, 11, 15, 14, 59));
      expect(ahead, hasLength(12));
      // Marked as UTC like the campus clock, whatever the phone is set to.
      expect(ahead.first.time, DateTime.utc(2026, 11, 15, 14));
      expect(ahead.first.temperature, 21);
      // Fifteen in a hundred is a cloud, whatever the code says.
      expect(ahead.first.rain, HourRain.dry);
      expect(ahead.first.wind, 21);
      expect(ahead.first.kind, CampusWeatherKind.overcast);
      expect(ahead.last.time, DateTime.utc(2026, 11, 16, 1));
      expect(reading.ahead(DateTime.utc(2026, 11, 15, 15)).first.time.hour, 15);
      expect(reading.observedAt, DateTime.utc(2026, 11, 15, 10));
      expect(reading.sunsets.first, DateTime.utc(2026, 11, 15, 19, 33));
    });

    test('are read as they stand where the phone changes its clocks', () {
      // 02:30 does not exist on this night in New York, and does here.
      final reading = CampusWeatherReading.fromJson({
        'current': {
          'temperature_2m': 20,
          'weather_code': 0,
          'time': '2026-03-08T02:30',
        },
      });
      expect(reading.observedAt, DateTime.utc(2026, 3, 8, 2, 30));
    });

    test('are gone when the reading is a day old', () {
      final reading = CampusWeatherReading.fromJson(reply(hourly: hourly));
      expect(reading.ahead(DateTime.utc(2026, 11, 16, 10)), isNotEmpty);
      expect(reading.ahead(DateTime.utc(2026, 11, 16, 10, 1)), isEmpty);
    });

    test('may be missing or broken, and the weather now still stands', () {
      for (final (hourly, daily) in <(Object?, Object?)>[
        (null, null),
        ('none', 3),
        (<String, dynamic>{}, <String, dynamic>{}),
        ({'time': 'soon'}, {'sunset': 'late'}),
        (
          {
            'time': ['soon', null, 7],
            'temperature_2m': ['warm'],
          },
          {
            'sunset': [null, 'late'],
          },
        ),
      ]) {
        final reading = CampusWeatherReading.fromJson(
          reply(hourly: hourly, daily: daily),
        );
        expect(reading.temperature, 22);
        expect(reading.kind, CampusWeatherKind.rain);
        expect(reading.hours, isEmpty);
        expect(reading.sunsets, isEmpty);
      }
    });

    test('leave out only the hour nobody can read', () {
      final reading = CampusWeatherReading.fromJson(
        reply(
          hourly: {
            'time': [
              '2026-11-15T10:00',
              '2026-11-15T11:00',
              '2026-11-15T12:00',
            ],
            'temperature_2m': [20, null, 22],
            'precipitation_probability': [null, 5],
            'wind_speed_10m': 'strong',
          },
        ),
      );
      final ahead = reading.ahead(DateTime.utc(2026, 11, 15, 10));
      expect([for (final hour in ahead) hour.time.hour], [10, 12]);
      expect(ahead.first.rain, HourRain.dry);
      expect(ahead.first.wind, isNull);
      expect(ahead.first.kind, isNull);
    });
  });

  group('Rain', () {
    CampusHour hour({
      double? millimetres,
      num? chance = 90,
      CampusWeatherKind? kind = CampusWeatherKind.drizzle,
    }) => CampusHour.forecast(
      time: DateTime.utc(2026, 12, 22, 14),
      temperature: 20,
      kind: kind,
      millimetres: millimetres,
      chance: chance,
    );

    test('leaves the sky its clouds, as many as there are', () {
      final now = DateTime.utc(2026, 12, 22, 13, 20);
      CampusHour first(int code) => CampusWeatherReading.fromJson(
        jsonDecode(jsonEncode(forecastReply(now, code: code)))
            as Map<String, dynamic>,
      ).ahead(now, count: 1).single;
      expect(first(1).kind, CampusWeatherKind.partlyCloudy);
      expect(first(1).mostlyClear, isTrue);
      expect(first(2).kind, CampusWeatherKind.partlyCloudy);
      expect(first(2).mostlyClear, isFalse);
    });

    test('belongs to the hour in which it falls', () {
      // Open-Meteo writes at 15:00 what fell since 14:00.
      final now = DateTime.utc(2026, 12, 22, 13, 20);
      final reading = CampusWeatherReading.fromJson(
        jsonDecode(jsonEncode(forecastReply(now, rain: {14: 2})))
            as Map<String, dynamic>,
      );
      expect(
        [for (final hour in reading.ahead(now, count: 3)) hour.rain],
        [HourRain.dry, HourRain.rain, HourRain.dry],
      );
    });

    test('is likely, maybe a little, or not worth a word', () {
      expect(hour(millimetres: .5).rain, HourRain.rain);
      expect(hour(millimetres: .4).rain, HourRain.little);
      expect(hour(millimetres: .1, chance: 100).rain, HourRain.little);
      expect(hour(millimetres: 3, chance: 49).rain, HourRain.dry);
      expect(
        hour(millimetres: .1, kind: CampusWeatherKind.thunderstorm).rain,
        HourRain.rain,
      );
    });

    test('needs more than a high chance', () {
      // The card once said "Rain until about 16:00" on a dry afternoon.
      final dry = hour(
        millimetres: 0,
        chance: 100,
        kind: CampusWeatherKind.overcast,
      );
      expect(dry.rain, HourRain.dry);
      expect(dry.kind, CampusWeatherKind.overcast);
    });

    test('goes by the code when nobody says how much', () {
      expect(hour().rain, HourRain.little);
      expect(hour(kind: CampusWeatherKind.rain).rain, HourRain.rain);
      expect(hour(chance: null, millimetres: 1).rain, HourRain.rain);
    });

    test('does not fall over the mountain while the hour stays dry', () {
      final now = DateTime.utc(2026, 12, 22, 14, 10);
      CampusWeatherReading read(int chance) => CampusWeatherReading.fromJson(
        jsonDecode(
          jsonEncode(forecastReply(now, rain: {14: .2}, chance: chance)),
        ) as Map<String, dynamic>,
      );
      expect(read(90).kind, CampusWeatherKind.drizzle);
      expect(read(20).kind, CampusWeatherKind.overcast);
    });
  });

  group('The campus', () {
    final now = DateTime.utc(2026, 12, 22, 14);
    Map<String, Object?> warmer(Campus campus) =>
        forecastReply(now, low: 10.0 + campus.index, high: 20.0 + campus.index);

    setUp(() => SharedPreferences.setMockInitialValues({}));

    test(
      'is Upper Campus until another is chosen, and is remembered',
      () async {
        final preferences = await SharedPreferences.getInstance();
        CampusWeatherController open() {
          final weather = CampusWeatherController(
            client: forecastClient(warmer),
            preferences: preferences,
          );
          addTearDown(weather.dispose);
          return weather;
        }

        final weather = open();
        expect(weather.campus, Campus.upper);
        weather.choose(Campus.hiddingh);
        expect(open().campus, Campus.hiddingh);

        await preferences.setString('weatherCampus', 'a campus of tomorrow');
        expect(open().campus, Campus.upper);
      },
    );

    test('is asked for alone, and all of them in one request', () async {
      final asked = <List<Campus>>[];
      final weather = CampusWeatherController(
        client: MockClient((request) async {
          asked.add(campusesIn(request));
          return forecastAnswer(request, warmer);
        }),
      );
      addTearDown(weather.dispose);
      await weather.refresh();
      await weather.refreshAll();
      expect(asked, [
        [Campus.upper],
        [...Campus.values.skip(1)],
      ]);
      for (final campus in Campus.values) {
        expect(weather.readingAt(campus)!.temperature, 20 + campus.index);
      }

      // Everything is there, so a choice shows at once and asks nobody.
      weather.choose(Campus.breakwater);
      expect(weather.reading!.temperature, 25);
      expect(weather.busy, isFalse);
      await weather.refreshAll();
      expect(asked, hasLength(2));
    });

    test('never shows an answer that was meant for another', () async {
      final slow = <Campus, Completer<http.Response>>{};
      final weather = CampusWeatherController(
        client: MockClient((request) {
          final campus = campusesIn(request).single;
          return (slow[campus] = Completer()).future;
        }),
      );
      addTearDown(weather.dispose);
      http.Response answer(Campus campus) =>
          http.Response(jsonEncode(warmer(campus)), 200);

      unawaited(weather.refresh());
      weather.choose(Campus.health);
      await pumpEventQueue();
      expect(weather.busy, isTrue);

      slow[Campus.upper]!.complete(answer(Campus.upper));
      await pumpEventQueue();
      expect(weather.reading, isNull);
      expect(weather.busy, isTrue);

      slow[Campus.health]!.complete(answer(Campus.health));
      await pumpEventQueue();
      expect(weather.reading!.temperature, 23);
      weather.choose(Campus.upper);
      expect(weather.reading!.temperature, 20);
    });

    test('keeps its place on the page when it has no answer', () async {
      var online = true;
      final weather = CampusWeatherController(
        client: MockClient(
          (request) async =>
              online ? forecastAnswer(request, warmer) : http.Response('', 503),
        ),
      );
      addTearDown(weather.dispose);
      expect(weather.known, isFalse);
      await weather.refresh();
      online = false;
      weather.choose(Campus.lower);
      await pumpEventQueue();
      expect(weather.reading, isNull);
      expect(weather.failed, isTrue);
      expect(weather.known, isTrue);
      // The failure belongs to that campus alone.
      weather.choose(Campus.upper);
      expect(weather.failed, isFalse);
      expect(weather.reading, isNotNull);
    });

    test('gets no numbers from an answer with places missing', () async {
      final weather = CampusWeatherController(
        client: MockClient(
          (_) async => http.Response(jsonEncode([warmer(Campus.upper)]), 200),
        ),
      );
      addTearDown(weather.dispose);
      await weather.refreshAll();
      for (final campus in Campus.values) {
        expect(weather.readingAt(campus), isNull);
      }
    });
  });

  test('An old forecast says what it said about this hour, for a day', () {
    final at = DateTime.utc(2026, 12, 22, 9);
    final reading = CampusWeatherReading.fromJson(
      jsonDecode(jsonEncode(forecastReply(at, low: 10, high: 20)))
          as Map<String, dynamic>,
    );
    final later = reading.openedAt(DateTime.utc(2026, 12, 22, 14, 20))!;
    expect(later.temperature, 20);
    expect(later.observedAt, at);
    expect(reading.openedAt(DateTime.utc(2026, 12, 23, 9, 1)), isNull);
  });

  testWidgets('Weather polling stops until the controller restarts', (
    tester,
  ) async {
    var requests = 0;
    final controller = CampusWeatherController(
      client: MockClient((_) async {
        requests++;
        return http.Response(forecast(63), 200);
      }),
    );
    try {
      controller.start();
      await tester.pump();
      expect(requests, 1);
      expect(controller.reading, isNotNull);

      controller.pause();
      await tester.pump(const Duration(hours: 1));
      expect(requests, 1);

      controller.start();
      await tester.pump(const Duration(minutes: 29));
      expect(requests, 1);
      await tester.pump(const Duration(minutes: 1));
      expect(requests, 2);
    } finally {
      controller.dispose();
    }
  });

  testWidgets('The campus clock pauses and resumes its minute ticks', (
    tester,
  ) async {
    final clock = CampusClock();
    var ticks = 0;
    clock.addListener(() => ticks++);
    try {
      clock.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump(const Duration(minutes: 2));
      final foregroundTicks = ticks;
      expect(foregroundTicks, greaterThanOrEqualTo(2));

      clock.didChangeAppLifecycleState(AppLifecycleState.paused);
      await tester.pump(const Duration(hours: 1));
      expect(ticks, foregroundTicks);

      clock.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(ticks, foregroundTicks + 1);
      await tester.pump(const Duration(minutes: 1));
      expect(ticks, foregroundTicks + 2);
    } finally {
      clock.dispose();
    }
  });

  test('Forecast codes select the scene, including freezing rain and hail', () {
    for (final entry in {
      0: CampusWeatherKind.clear,
      2: CampusWeatherKind.partlyCloudy,
      3: CampusWeatherKind.overcast,
      48: CampusWeatherKind.fog,
      56: CampusWeatherKind.drizzle,
      66: CampusWeatherKind.rain,
      82: CampusWeatherKind.rain,
      77: CampusWeatherKind.snow,
      86: CampusWeatherKind.snow,
      99: CampusWeatherKind.thunderstorm,
    }.entries) {
      expect(CampusWeatherKind.fromCode(entry.key), entry.value);
    }
    expect(CampusWeatherKind.fromCode(-1), isNull);
  });

  test(
    'One forecast supplies both temperature and conditions; outages retain it',
    () async {
      var calls = 0;
      final controller = CampusWeatherController(
        client: MockClient((request) async {
          expect(
            request.url.queryParameters['current'],
            'temperature_2m,weather_code',
          );
          expect(
            request.url.queryParameters['timezone'],
            'Africa/Johannesburg',
          );
          return ++calls == 1
              ? http.Response(forecast(63), 200)
              : http.Response('', 503);
        }),
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      expect(controller.reading!.temperature, 22);
      expect(controller.reading!.kind, CampusWeatherKind.rain);
      final last = controller.reading;
      controller.refreshIfNeeded();
      expect(calls, 1);
      await controller.refresh();
      expect(controller.failed, isTrue);
      expect(controller.reading, same(last));
    },
  );

  test(
    'Initial failure and unknown codes never invent a clear-weather reading',
    () async {
      var calls = 0;
      final controller = CampusWeatherController(
        client: MockClient((_) async {
          return ++calls == 1
              ? http.Response('{}', 200)
              : http.Response(forecast(123), 200);
        }),
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      expect(controller.reading, isNull);
      expect(controller.failed, isTrue);
      await controller.refresh();
      expect(controller.reading!.kind, isNull);
      expect(controller.failed, isFalse);
    },
  );

  test('Disposing during a request prevents late notifications', () async {
    final response = Completer<http.Response>();
    final controller = CampusWeatherController(
      client: MockClient((_) => response.future),
    );
    var notifications = 0;
    controller.addListener(() => notifications++);
    final pending = controller.refresh();
    controller.dispose();
    response.complete(http.Response(forecast(0), 200));
    await pending;
    expect(notifications, 1);
  });

  test('Cloud cover changes the palette and hides stars without changing text polarity', () {
    for (final hour in [0, 10, 18, 22]) {
      final base = CampusSky.at(DateTime.utc(2026, 11, 15, hour));
      final storm = base.forWeather(CampusWeatherKind.thunderstorm);
      expect(storm.top, isNot(base.top));
      expect(storm.text, base.text);
      expect(storm.stars, 0);
    }
  });

  setUpAll(() async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    for (final font in ['HankenGrotesk', 'Literata']) {
      await (FontLoader(
        font,
      )..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });

  testWidgets('Only the temperature is visible; conditions remain accessible', (
    tester,
  ) async {
    final controller = CampusWeatherController(
      client: MockClient((_) async => http.Response(forecast(63), 200)),
    );
    await controller.refresh();
    addTearDown(controller.dispose);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CampusWeather(controller: controller, color: Colors.black),
        ),
      ),
    );
    expect(find.text('22°C'), findsOneWidget);
    expect(find.textContaining('Rain'), findsNothing);
    expect(find.textContaining('Wind'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('Upper Campus, 22 degrees, Rain')),
      findsOneWidget,
    );
    semantics.dispose();
  });

  for (final code in [0, 2, 3, 45, 53, 63, 73, 95]) {
    testWidgets('Scene $code stays compact at phone sizes and large text', (
      tester,
    ) async {
      final controller = CampusWeatherController(
        client: MockClient((_) async => http.Response(forecast(code), 200)),
      );
      await controller.refresh();
      addTearDown(controller.dispose);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      for (final scale in [1.0, 2.0]) {
        tester.view.physicalSize = Size(scale == 1 ? 390 : 320, 600);
        final date = DateTime.utc(2026, 11, 15, 10);
        final sky = CampusSky.at(date).forAppearance(Brightness.dark);
        final key = GlobalKey();
        var taps = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: ridgeTheme(Brightness.dark),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: RepaintBoundary(
                  key: key,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: CampusLandscape(
                      date: date,
                      height: 304 + (scale - 1) * 100,
                      weather: controller.reading!.kind,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 36, 20, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Sunday, 15 November',
                                    style: TextStyle(
                                      color: sky.text,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                RidgeRoundButton(
                                  icon: Icons.shield_outlined,
                                  label: 'Safety',
                                  onTap: () => taps++,
                                  color: sky.text,
                                  background: Colors.white.withValues(
                                    alpha: .38,
                                  ),
                                  glass: true,
                                ),
                                const SizedBox(width: 8),
                                const CircleAvatar(
                                  radius: 21,
                                  backgroundColor: Color(0xFF0B2A4A),
                                  child: Text(
                                    'M',
                                    style: TextStyle(color: Color(0xFFF8F3EA)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 22),
                            SizedBox(
                              width: double.infinity,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'Good morning,\nThandi.',
                                  style: RidgeType.title.copyWith(
                                    fontSize: 38,
                                    color: sky.text,
                                  ),
                                  textScaler: TextScaler.linear(
                                    scale.clamp(1.0, 1.35),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            CampusWeather(
                              controller: controller,
                              color: sky.text,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('22°C'), findsOneWidget);
        await tester.tap(find.byTooltip('Safety'));
        await tester.pumpAndSettle();
        expect(taps, 1);
        if (scale == 1 && const bool.fromEnvironment('RIDGE_SCREENSHOTS')) {
          await tester.runAsync(() async {
            final boundary =
                key.currentContext!.findRenderObject() as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 2);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await File('/tmp/ridge-weather-$code.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
