import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/features/student/results_view.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

import '../support/campus_info_fixtures.dart' show StoppedClock;
import '../support/results_years.dart';
import 'gallery.dart';

Widget _page(String year) => ClockScope(
  clock: StoppedClock(DateTime.utc(2026, 12, 28, 11, 10)),
  child: RidgePage(
    title: 'Course results',
    maxWidth: RidgeSpace.maxWide,
    children: [
      Builder(
        builder: (context) => resultsContent(context, resultYears[year]!),
      ),
    ],
  ),
);

void main() {
  setUpAll(loadGalleryFonts);

  galleryTest('one year', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      _page('seven'),
      brightness: brightness,
      size: const Size(412, 1240),
    );
    await shoot(tester, 'results-page-$look');

    // A row brings its peak forward.
    await tester.tap(find.text('Digital graphics').last);
    await tester.pumpAndSettle();
    await shoot(tester, 'results-page-chosen-$look');
  });

  galleryTest('on a tablet', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      _page('seven'),
      brightness: brightness,
      size: tablet,
    );
    await shoot(tester, 'results-page-tablet-$look');
  });

  for (final width in [320.0, 360.0]) {
    galleryTest('$width wide', (tester, brightness, look) async {
      await pumpGallery(
        tester,
        _page('twelve'),
        brightness: brightness,
        size: Size(width, 1700),
      );
      await shoot(tester, 'results-page-${width.round()}-$look');
    });
  }

  galleryTest('large text on a small phone', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      _page('low'),
      brightness: brightness,
      size: const Size(320, 1900),
      textScale: 2,
    );
    await shoot(tester, 'results-page-large-$look');
  });
}
