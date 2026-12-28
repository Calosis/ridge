import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/course_names.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../academic_year_fixture.dart';
import '../support/summer_year.dart';
import 'gallery.dart';

/// Days without anything on them, with a made-up student.
void main() {
  setUpAll(loadGalleryFonts);

  /// The phone of the student who asked for this page.
  const usual = Size(384, 832);

  for (final (name, now, state) in _states) {
    galleryTest(name, (tester, brightness, look) async {
      await _show(tester, brightness, now: now, state: state, size: usual);
      await shoot(tester, 'free-$name-$look');
    });
  }

  for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
    galleryTest('free days on $device', (tester, brightness, look) async {
      for (final (name, now, state) in [_states[0], _states[4]]) {
        await _show(
          tester,
          brightness,
          now: now,
          state: state,
          size: spec.size,
          insets: spec.insets,
          textScale: spec.text,
        );
        await shoot(tester, 'free-$device-$name-$look');
        await tester.drag(
          find.byType(CustomScrollView).first,
          const Offset(0, -900),
        );
        await tester.pumpAndSettle();
        await shoot(tester, 'free-$device-$name-end-$look');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  galleryTest('swiping from day to day', (tester, brightness, look) async {
    Future<void> swipe(String name, List<double> steps) async {
      final finger = await tester.startGesture(const Offset(350, 400));
      await finger.moveBy(const Offset(-24, 0));
      for (final (i, step) in steps.indexed) {
        await finger.moveBy(Offset(-step, 0));
        await tester.pump();
        await shoot(tester, 'swipe-$name-$i-$look');
      }
      await finger.up();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 90));
        await shoot(tester, 'swipe-$name-up$i-$look');
      }
      await tester.pumpAndSettle();
      await shoot(tester, 'swipe-$name-z-$look');
    }

    await _show(tester, brightness, now: _december, size: usual);
    await swipe('vacation', [110, 90]);
    await tester.pumpWidget(const SizedBox());
    await _show(
      tester,
      brightness,
      now: DateTime.utc(2026, 10, 23, 10, 5),
      size: usual,
    );
    await swipe('friday', [110, 90]);
    await swipe('saturday', [110, 90]);
    await swipe('sunday', [110, 90]);
  });

  galleryTest('the land draws itself', (tester, brightness, look) async {
    await _show(
      tester,
      brightness,
      now: DateTime.utc(2026, 10, 21, 10, 5),
      size: usual,
    );
    await tester.tap(find.byKey(const ValueKey('calendar-day-2026-10-24')));
    for (var i = 0; i < 9; i++) {
      await tester.pump(Duration(milliseconds: i == 0 ? 0 : 140));
      await shoot(tester, 'draw-$i-$look');
    }
    await tester.pumpAndSettle();
  });
}

final _december = DateTime.utc(2026, 12, 28, 17, 24);

final _states = <(String, DateTime, _State)>[
  ('vacation', _december, _State.signedIn),
  ('christmas', DateTime.utc(2026, 12, 25, 10, 5), _State.signedIn),
  ('supplementary', DateTime.utc(2027, 1, 13, 10, 5), _State.signedIn),
  ('sunday', DateTime.utc(2026, 10, 25, 10, 5), _State.signedIn),
  ('wednesday', DateTime.utc(2026, 9, 30, 10, 5), _State.signedIn),
  ('exams', DateTime.utc(2026, 11, 11, 10, 5), _State.signedIn),
  ('autumn', DateTime.utc(2027, 3, 25, 10, 5), _State.signedIn),
  ('winter', DateTime.utc(2027, 6, 24, 10, 5), _State.signedIn),
  ('spring', DateTime.utc(2027, 8, 24, 10, 5), _State.signedIn),
  ('term-summer', DateTime.utc(2027, 2, 13, 10, 5), _State.signedIn),
  ('term-autumn', DateTime.utc(2027, 4, 27, 10, 5), _State.signedIn),
  ('term-winter', DateTime.utc(2027, 7, 18, 10, 5), _State.signedIn),
  ('visitor', DateTime.utc(2026, 10, 21, 10, 5), _State.visitor),
  ('visitor-vacation', _december, _State.visitor),
];

enum _State { signedIn, visitor }

/// Two weeks of October with a class on every weekday, and nothing on
/// Wednesday 30 September.
final _classes = [
  for (final (month, day) in [
    (9, 28), (9, 29), (10, 1), (10, 2), //
    (10, 19), (10, 20), (10, 21), (10, 22), (10, 23), (10, 26), (10, 27),
  ])
    StudentEvent.fromJson({
      'desc1': 'CSC2002S/LEC',
      'desc2': 'CSC2002S',
      'desc3': 'LEC',
      'locationDescription': 'Leslie Social 2A',
      'start':
          '2026-${'$month'.padLeft(2, '0')}-${'$day'.padLeft(2, '0')}T09:00:00+02:00',
      'end':
          '2026-${'$month'.padLeft(2, '0')}-${'$day'.padLeft(2, '0')}T09:45:00+02:00',
    }, calendar: 'Timetable PI'),
];

class _Portal extends StudentPortal {
  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async =>
      CalendarFeed(
        events: [
          for (final event in _classes)
            if (!event.start!.isBefore(start) && event.start!.isBefore(end))
              event,
        ],
        errors: const [],
        calendars: const ['Timetable PI'],
      );
}

Future<void> _show(
  WidgetTester tester,
  Brightness brightness, {
  required DateTime now,
  _State state = _State.signedIn,
  required Size size,
  double textScale = 1,
  EdgeInsets insets = const EdgeInsets.only(top: 36, bottom: 24),
}) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  FlutterSecureStorage.setMockInitialValues({});
  final instant = now.subtract(const Duration(hours: 2));
  final LiveData live = now.isBefore(DateTime.utc(2026, 12))
      ? await academicYearLive(at: instant)
      : await summerYearLive(at: now);
  await tester.runAsync(live.openAcademicYear);
  final portal = _Portal()..authenticated = state == _State.signedIn;
  final store = CampusStore(
    preferences,
    portal: portal,
    live: live,
    now: () => instant,
  );
  CourseNames.instance.fromAmathuba(const {
    'CSC2002S': 'Parallel and Concurrent Programming',
  });
  addTearDown(CourseNames.instance.clear);
  final classes = store.classes;
  await classes.open();
  final briefing = CampusBriefing(portal, classes: classes);
  if (portal.authenticated) await briefing.refresh();
  final sync = ExamSync(portal, () => throw StateError('Not requested'));
  final reminders = CalendarReminders(preferences, briefing);
  final clock = CampusClock()..value = now;
  final scroll = ScrollController();
  addTearDown(() {
    clock.dispose();
    scroll.dispose();
    reminders.dispose();
    sync.dispose();
    briefing.dispose();
    store.dispose();
  });
  await pumpGallery(
    tester,
    Scaffold(
      body: RidgeDockLayout(
        index: 1,
        onSelect: (_) {},
        onSearch: () {},
        child: SchedulePage(
          store: store,
          briefing: briefing,
          examSync: sync,
          reminders: reminders,
          scrollController: scroll,
          onSignIn: () {},
        ),
      ),
    ),
    brightness: brightness,
    size: size,
    insets: insets,
    textScale: textScale,
    builder: (context, child) => ClockScope(
      clock: clock,
      child: RidgeSkyScope(
        weather: CampusWeatherKind.clear,
        campusLight: true,
        child: child!,
      ),
    ),
  );
}
