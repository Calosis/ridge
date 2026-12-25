import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/features/today/tiles/tile_weather.dart';
import 'package:ridge/features/today/today_forecast.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/campus_weather.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'support/weather_fixtures.dart';

void main() {
  setUpAll(loadGalleryFonts);

  group('The words', () {
    List<CampusHour> hours(
      int from, {
      Map<int, double> rain = const {},
      double low = 14,
      double high = 24,
      int wind = 18,
    }) {
      final now = DateTime.utc(2026, 12, 22, from, 10);
      return CampusWeatherReading.fromJson(
        jsonDecode(
          jsonEncode(
            forecastReply(now, rain: rain, low: low, high: high, wind: wind),
          ),
        ) as Map<String, dynamic>,
      ).ahead(now, count: 13);
    }

    test('never claim that it rains, only that it is likely', () {
      expect(
        forecastWords(hours(12, rain: {12: 2, 13: 1, 14: .2})),
        'Rain likely until about 15:00',
      );
      expect(
        forecastWords(hours(12, rain: {12: .1, 13: .3})),
        'Maybe a little rain until about 14:00',
      );
      expect(
        forecastWords(hours(12, rain: {for (var i = 12; i < 30; i++) i: 1})),
        'Rain likely until after 00:00',
      );
    });

    test('tell the rain that matters most, and when', () {
      expect(
        forecastWords(hours(9, rain: {11: .1, 14: 2, 15: 2})),
        'Rain likely from about 14:00',
      );
      expect(
        forecastWords(hours(9, rain: {14: .2})),
        'Maybe a little rain around 14:00',
      );
      expect(
        forecastWords(hours(20, rain: {31: 2, 32: 1})),
        'Rain likely from about 07:00 tomorrow',
      );
    });

    test('then the wind, then the warmth', () {
      expect(forecastWords(hours(9, wind: 47)), 'Strong wind, about 45 km/h');
      expect(forecastWords(hours(9)), 'Dry, up to 24° at 14:00');
      expect(forecastWords(hours(16)), 'Dry, down to 14° by 04:00');
      expect(
        forecastWords(hours(9, low: 20, high: 21)),
        'Dry, staying about 20°',
      );
      expect(forecastWords(hours(22)), 'Dry, down to 14° by 05:00');
      expect(forecastWords(hours(23)), 'Dry, warming to 22° by 11:00 tomorrow');
    });

    test('do not promise a dry day when nobody spoke of the sky', () {
      expect(
        forecastWords([
          for (final hour in hours(9))
            CampusHour(time: hour.time, temperature: hour.temperature),
        ]),
        'Up to 24° at 14:00',
      );
    });
  });

  test('An hour names the wind only when it changes', () {
    List<String?> changes(List<int?> winds) => windChanges([
      for (final (i, wind) in winds.indexed)
        CampusHour(
          time: DateTime.utc(2026, 12, 22, 8 + i),
          temperature: 20,
          wind: wind,
        ),
    ]);

    // Strong all day: the words above the hours say it once.
    expect(changes([45, 46, 44, 45]), everyElement(isNull));
    expect(changes([20, 40, 42, 30]), [null, 'strong wind', null, 'less wind']);
    expect(changes([45, 54, 55, 60]), [null, null, 'stronger wind', null]);
    // Around the limit, or unknown, it is no news.
    expect(changes([20, 40, 37, 40, null, 40]), [
      null,
      'strong wind',
      null,
      null,
      null,
      null,
    ]);
  });

  test('A sky without clouds is sunny by day and clear at night', () {
    String? words(int hour) =>
        skyWords(CampusWeatherKind.clear, DateTime.utc(2026, 12, 22, hour));
    expect(words(18), 'Sunny');
    expect(words(19), 'Sunny');
    expect(words(20), 'Clear');
    expect(words(4), 'Clear');
  });

  testWidgets('A choice on the tile changes the page and the sheet', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 12, 22, 14);
    final weather = CampusWeatherController(
      client: forecastClient(
        (campus) => forecastReply(
          now,
          low: 10.0 + campus.index,
          high: 20.0 + campus.index,
        ),
      ),
    );
    addTearDown(weather.dispose);
    await weather.refresh();
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: [
              ListenableBuilder(
                listenable: weather,
                builder: (context, _) =>
                    CampusWeather(controller: weather, color: Colors.black),
              ),
              CampusWeatherTile(weather: weather, now: now),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('20°C'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp('Weather on Upper Campus. Now 20 degrees. Dry, down to'),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.bySemanticsLabel('Upper Campus. Choose another campus'),
    );
    await tester.pumpAndSettle();
    for (final campus in Campus.values) {
      expect(
        find.descendant(
          of: find.widgetWithText(RidgeRow, campus.title),
          matching: find.text('${20 + campus.index}°'),
        ),
        findsOneWidget,
      );
    }
    await tester.tap(find.text('Breakwater Campus'));
    await tester.pumpAndSettle();
    expect(find.text('Which campus?'), findsNothing);
    expect(find.text('Breakwater Campus'), findsOneWidget);
    expect(find.text('25°C'), findsOneWidget);

    await tester.tap(find.textContaining('Dry, down to'));
    await tester.pumpAndSettle();
    expect(find.text('25°'), findsWidgets);
    expect(find.text('Partly cloudy'), findsWidgets);
    // In the sky of now, and where tonight begins.
    expect(find.text('Sunset 19:57'), findsNWidgets(2));
    await tester.scrollUntilVisible(
      find.text('Weather by Open-Meteo'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    semantics.dispose();
  });

  testWidgets('Without an answer the tile says so and asks again', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 12, 22, 14);
    var asked = 0;
    final weather = CampusWeatherController(
      client: MockClient(
        (_) async => ++asked == 2
            ? http.Response('', 503)
            : http.Response(jsonEncode(forecastReply(now)), 200),
      ),
    );
    addTearDown(weather.dispose);
    await weather.refresh();
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: [CampusWeatherTile(weather: weather, now: now)],
          ),
        ),
      ),
    );
    weather.choose(Campus.hiddingh);
    await tester.pumpAndSettle();
    expect(find.text('Hiddingh Campus'), findsOneWidget);
    await tester.tap(find.text('Couldn’t load the weather'));
    await tester.pumpAndSettle();
    expect(asked, 3);
    expect(find.textContaining('Dry, '), findsOneWidget);
  });
}
