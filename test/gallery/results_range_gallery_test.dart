import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/features/student/results_range.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/campus_info_fixtures.dart' show StoppedClock;
import '../support/results_years.dart';
import 'gallery.dart';

final _noon = DateTime.utc(2026, 12, 28, 11, 10);

Widget _page(
  List<Widget> children, {
  DateTime? at,
  CampusWeatherKind? weather,
}) => ClockScope(
  clock: StoppedClock(at ?? _noon),
  child: RidgeSkyScope(
    weather: weather,
    campusLight: true,
    child: Scaffold(
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            spacing: 20,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  setUpAll(loadGalleryFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  galleryTest('years', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      _page([
        for (final year in resultYears.values) ResultsRange(results: year),
      ]),
      brightness: brightness,
      size: const Size(384, 2400),
    );
    await shoot(tester, 'range-years-$look');
  });

  galleryTest('on its way', (tester, brightness, look) async {
    Future<void> frame(String year, String name, int after) async {
      await tester.pump(Duration(milliseconds: after));
      await shoot(tester, 'range-way-$name-$look');
    }

    Widget page(String year, [String? chosen]) => _page([
      ResultsRange(
        results: resultYears[year]!,
        chosen: chosen,
        onChosen: (_) {},
      ),
      const ResultsRangeSkeleton(),
    ]);
    // The skeleton never rests, so nothing here settles.
    Future<void> show(Widget page) => tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ridgeTheme(brightness),
        home: page,
      ),
    );
    if (galleryShots) debugDisableShadows = false;
    tester.view.physicalSize = const Size(768, 1560);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await show(page('seven'));
    await frame('seven', '1', 220);
    await frame('seven', '2', 220);
    await frame('seven', '3', 1200);
    await show(page('seven', 'CSC2002S'));
    await tester.pump();
    await frame('seven', '4', 90);
    await show(page('low'));
    await tester.pump();
    await frame('low', '5', 150);
    await frame('low', '6', 300);
  });

  galleryTest('chosen', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      _page([
        for (final (year, code) in const [
          ('seven', null),
          ('seven', 'INF2008F'),
          ('seven', 'CSC2002S'),
          ('seven', 'PHI2043S'),
          ('low', 'MAM1000W'),
          ('none', 'INF3011F'),
        ])
          ResultsRange(
            results: resultYears[year]!,
            chosen: code,
            onChosen: (_) {},
          ),
      ]),
      brightness: brightness,
      size: const Size(384, 2500),
    );
    await shoot(tester, 'range-chosen-$look');
  });

  galleryTest('small and large', (tester, brightness, look) async {
    for (final (name, width, text) in const [
      ('small', 320.0, 1.0),
      ('text', 384.0, 1.5),
      ('text2', 360.0, 2.0),
      ('wide', 680.0, 1.0),
    ]) {
      await pumpGallery(
        tester,
        _page([
          for (final year in ['seven', 'low', 'one', 'twelve'])
            ResultsRange(results: resultYears[year]!),
          ResultsRange(
            results: resultYears['seven']!,
            chosen: 'CSC2002S',
            onChosen: (_) {},
          ),
        ]),
        brightness: brightness,
        size: Size(width, 2400),
        textScale: text,
      );
      await shoot(tester, 'range-$name-$look');
    }
  });

  galleryTest('the chart', (tester, brightness, look) async {
    SharedPreferences.setMockInitialValues({'results.chart': true});
    for (final (name, width, text) in const [
      ('normal', 384.0, 1.0),
      ('small', 320.0, 1.0),
      ('text', 384.0, 1.5),
      ('text2', 360.0, 2.0),
      ('wide', 680.0, 1.0),
    ]) {
      await pumpGallery(
        tester,
        _page([
          for (final (year, code) in const [
            ('seven', null),
            ('seven', 'CSC2002S'),
            ('low', null),
            ('one', null),
            ('twelve', null),
          ])
            ResultsRange(
              results: resultYears[year]!,
              chosen: code,
              onChosen: (_) {},
            ),
        ]),
        brightness: brightness,
        size: Size(width, 2400),
        textScale: text,
      );
      await shoot(tester, 'range-chart-$name-$look');
    }
  });

  galleryTest('turning', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      _page([ResultsRange(results: resultYears['seven']!)]),
      brightness: brightness,
      size: const Size(384, 420),
    );
    await tester.tap(find.byType(RidgeRoundButton));
    await tester.pump();
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 80));
      await shoot(tester, 'range-turn-$i-$look');
    }
    await tester.pumpAndSettle();
  });

  galleryTest('hours', (tester, brightness, look) async {
    for (final (i, (hour, weather)) in const [
      (5.8, null),
      (8.0, null),
      (17.0, CampusWeatherKind.partlyCloudy),
      (19.6, null),
      (22.0, null),
      (12.0, CampusWeatherKind.rain),
    ].indexed) {
      await pumpGallery(
        tester,
        _page(
          [ResultsRange(results: resultYears['seven']!)],
          at: DateTime.utc(2026, 12, 28, 0, (hour * 60).round()),
          weather: weather,
        ),
        brightness: brightness,
        size: const Size(384, 400),
      );
      await shoot(tester, 'range-hour-$i-$look');
    }
  });
}
