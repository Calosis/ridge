import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/features/amathuba/courses/amathuba_course_page.dart';
import 'package:ridge/features/today/pins/today_pins.dart';
import 'package:ridge/features/today/pins/today_shelf.dart';
import 'package:ridge/theme/ridge_theme.dart';

import '../support/pins_fixtures.dart';
import 'gallery.dart';

final _now = DateTime.utc(2026, 10, 20, 10, 18);

final _long = [
  pinCourse('CSC2002S', 'Computer Science 2002'),
  pinCourse('CSC2042S', 'AI: Machine Learning'),
  pinCourse('PHI1024F', 'Introduction to Philosophy'),
  pinCourse('MAM2000W', 'Mathematics 2'),
  pinCourse('ACC2012W', 'Financial Accounting and Reporting for Business'),
];

Widget _onPage(CampusClock clock, List<Widget> shelves) => ClockScope(
  clock: clock,
  child: Scaffold(
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(RidgeSpace.gutter),
        child: Column(spacing: RidgeSpace.m, children: shelves),
      ),
    ),
  ),
);

void main() {
  setUpAll(loadGalleryFonts);

  // How many courses, and how many of everything else.
  const mixes = {
    'pages': [(0, 1), (0, 2), (0, 3), (0, 4), (0, 5), (0, 6), (0, 7), (0, 8)],
    'courses': [(1, 0), (2, 0), (3, 0), (1, 1), (1, 2), (3, 4), (5, 5)],
  };
  for (final MapEntry(key: kind, value: mix) in mixes.entries) {
    galleryTest('Every number of $kind', (tester, brightness, look) async {
      for (final (name, size, text) in [
        ('phone', const Size(384, 1900), 1.0),
        ('small', const Size(320, 1900), 1.0),
        ('large', const Size(360, 5000), 2.0),
        ('wide', const Size(680, 1700), 1.0),
      ]) {
        final clock = CampusClock()..value = _now;
        final shelves = <Widget>[];
        for (final (courses, others) in mix) {
          final (store, portal) = await pinsStore(courses: _long);
          setUnread(portal, others == 7 ? 120 : 3);
          final shelf = TodayShelf.of(store);
          await shelf.arrange([
            for (final course in _long.take(courses)) shelf.courseOf(course),
            for (final id in [
              'Mail', 'Results', 'Jammie', 'library', //
              'campus-protection', 'academic-dates', 'fees', 'wellness-gym',
            ].take(others))
              TodayPin.page(id),
            if (courses == 3)
              const TodayPin(PinKind.route, 'route:9A', title: 'Obs Square'),
          ]);
          shelves.add(TodayPins(store: store));
        }
        CourseworkFeed.instance.publish([
          pinWork('Assignment 3', 'CSC2042S2026', '2026-10-20T21:59:00Z'),
          pinWork('Tutorial 8', 'PHI1024F2026', '2026-10-22T21:59:00Z'),
        ], _now);
        await pumpGallery(
          tester,
          _onPage(clock, shelves),
          brightness: brightness,
          size: size,
          textScale: text,
        );
        await shoot(tester, 'pins-$kind-$name-$look');
        await tester.pumpWidget(const SizedBox());
        clock.dispose();
      }
    });
  }

  galleryTest('Editing the pins', (tester, brightness, look) async {
    for (final (name, size, text) in [
      ('phone', const Size(384, 832), 1.0),
      ('small', const Size(320, 640), 1.0),
      ('large', const Size(360, 780), 2.0),
      ('tablet', const Size(1100, 800), 1.0),
    ]) {
      final clock = CampusClock()..value = _now;
      final (store, portal) = await pinsStore(courses: _long);
      setUnread(portal, 3);
      await pumpGallery(
        tester,
        _onPage(clock, [TodayPins(store: store)]),
        brightness: brightness,
        size: size,
        textScale: text,
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await shoot(tester, 'pins-edit-$name-$look');
      await tester.tap(find.text('Mail').hitTestable().first);
      await tester.pumpAndSettle();
      await shoot(tester, 'pins-chosen-$name-$look');
      if (name == 'phone') {
        final from = tester.getCenter(
          find.text('CSC2002S').hitTestable().first,
        );
        final finger = await tester.startGesture(from);
        for (var step = 1; step <= 8; step++) {
          await finger.moveTo(from + Offset(9.0 * step, 5.0 * step));
          await tester.pump(const Duration(milliseconds: 60));
        }
        await tester.pump(const Duration(milliseconds: 400));
        await shoot(tester, 'pins-dragged-$look');
        await finger.up();
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox());
      clock.dispose();
    }
  });

  group('The course page', () {
    late CampusStore store;
    setUp(() async {
      (store, _) = await pinsStore(courses: pinCourses);
      await TodayShelf.of(store)
          .remove(TodayShelf.of(store).courseOf(pinCourses.last));
    });
    for (final (name, course) in [
      ('pinned', pinCourses.first),
      ('long', pinCourses[3]),
    ]) {
      galleryDeviceTest(
        'pins-course-$name',
        () => AmathubaCoursePage(course: course, store: store),
      );
    }
  });
}
