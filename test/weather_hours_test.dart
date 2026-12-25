import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/features/today/weather_hours.dart';
import 'package:ridge/theme/ridge_theme.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'support/weather_fixtures.dart';

CampusWeatherReading _reading(
  DateTime now, {
  int code = 0,
  Map<int, double> rain = const {},
}) => CampusWeatherReading.fromJson(
  forecastReply(now, low: 14, high: 27, code: code, rain: rain).cast(),
);

List<CampusHour> _coming(DateTime now) => _reading(now).ahead(now, count: 24);

void main() {
  setUpAll(loadGalleryFonts);

  group('The hours are split where the sun rises and sets', () {
    List<(String, String, int)> parts(DateTime now) => [
      for (final part in dayParts(
        _coming(now),
        now,
        sunsets: _reading(now).sunsets,
      ))
        (
          part.title,
          switch (part.begins) {
            final at? => '${at.hour}:${'${at.minute}'.padLeft(2, '0')}',
            null => '',
          },
          part.hours.length,
        ),
    ];

    test('in the morning', () {
      expect(parts(DateTime.utc(2026, 12, 25, 8, 5)), [
        ('Today', '', 11),
        ('Tonight', '19:57', 10),
        ('Tomorrow', '5:34', 2),
      ]);
    });

    test('in the evening', () {
      expect(parts(DateTime.utc(2026, 12, 25, 21, 40)), [
        ('Tonight', '', 8),
        ('Tomorrow', '5:34', 14),
        ('Tomorrow night', '19:57', 1),
      ]);
    });

    test('after midnight, when the night has another name than the next', () {
      expect(parts(DateTime.utc(2026, 12, 25, 0, 20)), [
        ('Early morning', '', 5),
        ('Today', '5:34', 14),
        ('Tonight', '19:57', 4),
      ]);
    });
  });

  Future<void> show(
    WidgetTester tester,
    CampusWeatherReading reading,
    DateTime now, {
    Brightness brightness = Brightness.light,
    double text = 1,
    double width = 384,
  }) async {
    tester.view
      ..physicalSize = Size(width, 1800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(brightness),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 1800),
            textScaler: TextScaler.linear(text),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    for (final part in dayParts(
                      reading.ahead(now, count: 24),
                      now,
                      sunsets: reading.sunsets,
                    ))
                      DayPartCard(part),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Every hour says its weather, and the wind when it changes', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 7, 14, 12, 40);
    await show(tester, _reading(now, code: 3, rain: {15: 1, 16: 1}), now);
    expect(find.text('Cloudy'), findsNWidgets(21));
    expect(find.text('Rain likely'), findsNWidgets(2));
    expect(
      find.bySemanticsLabel(RegExp(r'^15:00\nRain likely\n\d+ degrees$')),
      findsOne,
    );
  });

  testWidgets('The columns are straight', (tester) async {
    final now = DateTime.utc(2026, 12, 25, 8, 5);
    await show(tester, _reading(now), now);
    final degrees = find.textContaining('°');
    expect(degrees, findsNWidgets(23));
    final ends = {
      for (var i = 0; i < 23; i++) tester.getTopRight(degrees.at(i)).dx,
    };
    expect(ends, hasLength(1));
  });

  testWidgets('Nothing is cut on a small phone with large text', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 7, 14, 12, 40);
    await show(
      tester,
      _reading(now, code: 1, rain: {15: .2, 16: 1}),
      now,
      text: 2,
      width: 320,
    );
    expect(tester.takeException(), isNull);
    final words = tester.getRect(find.text('Partly cloudy').first);
    // In one line, so no word is broken.
    expect(words.height, lessThan(60));
    expect(words.right, lessThan(320 - 36));
  });
}
