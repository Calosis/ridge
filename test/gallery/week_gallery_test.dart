import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/core/week/week_source.dart';
import 'package:ridge/data/amathuba/amathuba_activity.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/personal/personal_models.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/features/profile/reminders_page.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/features/today/today_page.dart';
import 'package:ridge/features/week/week_page.dart';

import '../academic_year_fixture.dart';
import '../support/week_fixtures.dart';
import 'gallery.dart';

class _Clock extends CampusClock {
  _Clock(this._now);

  final DateTime _now;

  @override
  DateTime get value => _now;
}

/// A week as somebody opens it at [now], in campus time.
class _Scene {
  _Scene(
    this.name, {
    DateTime? now,
    this.student = 'student-1',
    List<StudentEvent>? events,
    this.exams = const [],
    this.work = const [],
    this.entries = const [],
    this.tasks = const [],
    this.later = const [],
    this.missing = false,
    this.session,
  }) : now = now ?? weekSunday,
       events = events ?? fullWeek(weekMonday);

  final String name;
  final DateTime now;
  final String? student;
  final List<StudentEvent> events, exams;

  /// Null when Amathuba could not be read.
  final List<AmathubaActivity>? work;

  /// Null when Amathuba left out the week after.
  final List<AmathubaActivity>? later;
  final List<PersonalEntry> entries;
  final List<PersonalTask> tasks;
  final bool missing;
  final StudentSession? session;

  Future<Widget> page(WidgetTester tester) async {
    final (store, briefing, reminders) = await open(tester);
    return WeekPage(
      store: store,
      briefing: briefing,
      reminders: reminders,
      // One that has not been read is not the same as one that has ended.
      coursework: work == null ? CourseworkFeed() : null,
    );
  }

  Future<(CampusStore, CampusBriefing, CalendarReminders)> open(
    WidgetTester tester, {
    Map<String, Object> saved = const {},
  }) async {
    final instant = campusInstant(now);
    late CampusStore store;
    late CampusBriefing briefing;
    await tester.runAsync(() async {
      final live = await academicYearLive(at: instant);
      await live.openAcademicYear();
      store = await weekStore(
        now: () => instant,
        student: student,
        events: events,
        missing: missing,
        live: live,
        entries: entries,
        tasks: tasks,
        saved: saved,
      );
      if (exams.isNotEmpty) {
        (store.studentPortal as WeekPortal).giveExams(exams, instant);
      }
      briefing = await weekBriefing(store, () => instant);
      if (session case final session?) {
        (store.studentPortal as WeekPortal).become(session, student);
      }
    });
    final feed = CourseworkFeed.instance;
    work == null || student == null
        ? feed.clear()
        : feed.publish(work!, instant, later: later);
    final reminders = CalendarReminders(
      store.preferences,
      briefing,
      personal: store.personal,
      week: WeekSource(
        briefing: briefing,
        personal: store.personal,
        live: store.live,
      ),
      now: () => instant,
    );
    addTearDown(() {
      reminders.dispose();
      briefing.dispose();
      store.dispose();
      feed.clear();
    });
    return (store, briefing, reminders);
  }
}

final _normal = _Scene(
  'normal',
  work: weekWork,
  entries: [hockey],
  tasks: [fundingForm],
);

final _scenes = [
  _normal,
  _Scene(
    'exams',
    now: DateTime.utc(2026, 11, 1, 18, 5),
    events: const [],
    exams: examWeek,
    work: const [],
  ),
  _Scene('light', events: [fullWeek(weekMonday)[8]], work: const []),
  _Scene(
    'visitor',
    student: null,
    events: const [],
    entries: [hockey],
    tasks: [fundingForm],
  ),
  _Scene('visitor-empty', student: null, events: const []),
  _Scene('unknown', work: null, entries: [hockey]),
  _Scene('so-far', work: weekWork, later: null),
  // Heritage Day is on the Thursday.
  _Scene(
    'holiday',
    now: DateTime.utc(2026, 9, 20, 18, 5),
    events: [
      for (final event in fullWeek(DateTime.utc(2026, 9, 21)))
        if (uctTime(event.start!).weekday != 4) event,
    ],
    work: [
      work(
        'Lab report 3: Caches',
        'CSC2002S 2026 | Computer Science 2B',
        DateTime.utc(2026, 9, 25, 17),
      ),
    ],
  ),
  _Scene('partly', missing: true, work: weekWork),
  _Scene('ended', session: StudentSession.ended, work: null, entries: [hockey]),
  _Scene(
    'midweek',
    now: DateTime.utc(2026, 10, 21, 10, 18),
    work: weekWork,
    entries: [hockey],
    tasks: [fundingForm],
  ),
];

void main() {
  setUpAll(loadGalleryFonts);

  Future<void> show(
    WidgetTester tester,
    _Scene scene,
    Brightness brightness, {
    Size size = phone,
    double textScale = 1,
    EdgeInsets insets = const EdgeInsets.only(top: 36, bottom: 24),
  }) async {
    final page = await scene.page(tester);
    final clock = _Clock(scene.now);
    addTearDown(clock.dispose);
    await pumpGallery(
      tester,
      page,
      brightness: brightness,
      size: size,
      textScale: textScale,
      insets: insets,
      builder: (context, child) => ClockScope(clock: clock, child: child!),
    );
  }

  for (final scene in _scenes) {
    galleryTest('Week, ${scene.name}', (tester, brightness, look) async {
      // Long enough for the whole page.
      await show(tester, scene, brightness, size: const Size(412, 1700));
      await shoot(tester, 'week-${scene.name}-$look');
    });
  }

  Future<void> pump(
    WidgetTester tester,
    Widget page,
    DateTime now,
    Brightness brightness, {
    Size size = phone,
    double textScale = 1,
  }) async {
    final clock = _Clock(now);
    addTearDown(clock.dispose);
    await pumpGallery(
      tester,
      page,
      brightness: brightness,
      size: size,
      textScale: textScale,
      builder: (context, child) => ClockScope(clock: clock, child: child!),
    );
  }

  galleryTest('Home on Sunday evening', (tester, brightness, look) async {
    final (store, briefing, _) = await _normal.open(tester);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    Widget home() => TodayPage(
      store: store,
      briefing: briefing,
      scrollController: scroll,
      onNavigate: (_) {},
      onProfile: () {},
      onSafety: () {},
      onSignIn: () {},
      onShuttle: () {},
      onWeek: () {},
    );
    await pump(
      tester,
      Scaffold(body: home()),
      weekSunday,
      brightness,
      size: const Size(412, 1500),
    );
    expect(find.text('Your week ahead'), findsOneWidget);
    await shoot(tester, 'week-home-$look');

    // On a small phone with large text.
    await pump(
      tester,
      Scaffold(key: const ValueKey('small'), body: home()),
      weekSunday,
      brightness,
      size: const Size(320, 1900),
      textScale: 1.5,
    );
    await shoot(tester, 'week-home-small-$look');
  });

  galleryTest('The way there from Schedule', (tester, brightness, look) async {
    final (store, briefing, reminders) = await _normal.open(tester);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await pump(
      tester,
      Scaffold(
        body: SchedulePage(
          store: store,
          briefing: briefing,
          reminders: reminders,
          scrollController: scroll,
          onSignIn: () {},
        ),
      ),
      weekMonday.add(const Duration(hours: 9)),
      brightness,
      size: const Size(412, 1000),
    );
    await shoot(tester, 'week-schedule-$look');
    await tester.ensureVisible(find.text('This week at a glance'));
    await tester.tap(find.text('This week at a glance'));
    await tester.pumpAndSettle();
    expect(find.byType(WeekPage), findsOneWidget);
    expect(find.text('Next week'), findsOneWidget);
  });

  galleryTest('The setting', (tester, brightness, look) async {
    final (_, _, reminders) = await _normal.open(
      tester,
      saved: {
        'calendarReminderSettings': '{"Class timetable":10}',
        'weekAhead.hour.v1': 18,
      },
    );
    reminders.onOpenWeek = () {};
    await pump(
      tester,
      RemindersPage(reminders: reminders),
      weekSunday.subtract(const Duration(hours: 8)),
      brightness,
      size: const Size(412, 1700),
    );
    expect(find.text('What the next week holds'), findsOneWidget);
    await shoot(tester, 'week-setting-$look');
  });

  galleryTest('The setting for a visitor', (tester, brightness, look) async {
    final (_, _, reminders) = await _scenes[3].open(tester);
    await pump(
      tester,
      RemindersPage(reminders: reminders),
      weekSunday,
      brightness,
      size: const Size(412, 900),
    );
    await shoot(tester, 'week-setting-visitor-$look');
  });

  // A tap on a swell opens its day.
  galleryTest('Week, a day that was tapped', (tester, brightness, look) async {
    await show(tester, _normal, brightness);
    final water = tester.getRect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && '${widget.painter}'.contains('_Bay'),
      ),
    );
    await tester.tapAt(Offset(412 * 2 / 7, water.top + 60));
    await tester.pumpAndSettle();
    // One of its classes, which was folded away before.
    expect(find.textContaining('Lecture', findRichText: true), findsWidgets);
    await shoot(tester, 'week-tapped-$look');
  });

  for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
    galleryTest('Week on $device', (tester, brightness, look) async {
      // Whoever sets large text may well have turned off motion too.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: spec.text > 1);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await show(
        tester,
        _normal,
        brightness,
        size: spec.size,
        insets: spec.insets,
        textScale: spec.text,
      );
      await shoot(tester, 'week-on-$device-$look');
      await tester.drag(
        find.byType(CustomScrollView),
        Offset(0, -spec.size.height * .7),
      );
      await tester.pumpAndSettle();
      await shoot(tester, 'week-on-$device-$look-2');
    });
  }
}
