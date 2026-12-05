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
import 'package:ridge/ui/ridge_components.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String forecast(int code, [double temperature = 22.3]) => jsonEncode({
  'current': {
    'temperature_2m': temperature,
    'weather_code': code,
    'time': '2026-11-15T10:00',
  },
});

void main() {
  test('Only partial sun or moon visibility requires an offscreen layer', () {
    for (final weather in [null, ...CampusWeatherKind.values]) {
      final painter = CampusLandscapePainter(
        sky: CampusSky.brand,
        date: DateTime.utc(2026, 11, 18, 13),
        canvas: RidgeColors.day.canvas,
        parallax: 20,
        rise: 1,
        pull: 0,
        weather: weather,
      );

      final fade =
          weather == CampusWeatherKind.partlyCloudy ||
          weather == CampusWeatherKind.fog;
      expect(
        (Canvas canvas) => painter.paint(canvas, const Size(390, 340)),
        paintsExactlyCountTimes(#saveLayer, fade ? 1 : 0),
        reason: '$weather',
      );
    }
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
      await tester.pump(const Duration(minutes: 15));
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
    for (final font in ['Geist', 'Fraunces']) {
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
      find.bySemanticsLabel(RegExp('Upper Campus, 22 degrees Celsius, Rain')),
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
                                  backgroundColor: RidgeColors.peakNavy,
                                  child: Text(
                                    'M',
                                    style: TextStyle(color: RidgeColors.cream),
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
                                  'Good morning,\nMathew.',
                                  style: RidgeType.display(38, color: sky.text),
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
