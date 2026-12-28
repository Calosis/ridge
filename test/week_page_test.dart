import 'package:flutter/foundation.dart';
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
import 'package:ridge/features/today/tiles/tile_week.dart';
import 'package:ridge/features/week/week_page.dart';
import 'package:ridge/theme/ridge_theme.dart';

import 'academic_year_fixture.dart';
import 'support/week_fixtures.dart';
import 'support/week_phone.dart';

class _Clock extends CampusClock {
  _Clock(this._now);

  final DateTime _now;

  @override
  DateTime get value => _now;
}

void main() {
  late CampusStore store;
  late CampusBriefing briefing;
  late CalendarReminders reminders;
  late WeekPhone phone;

  final instant = campusInstant(weekSunday);

  Future<void> open(
    WidgetTester tester, {
    String? student = 'student-1',
    List<StudentEvent>? events,
    List<AmathubaActivity>? work,
    List<PersonalEntry> entries = const [],
    bool fails = false,
    Map<String, Object> saved = const {},
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view
      ..physicalSize = const Size(412, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    phone = WeekPhone()..clock = () => instant;
    final feed = CourseworkFeed.instance;
    await tester.runAsync(() async {
      final live = await academicYearLive(at: instant);
      await live.openAcademicYear();
      store = await weekStore(
        now: () => instant,
        student: student,
        events: events ?? fullWeek(weekMonday),
        fails: fails,
        live: live,
        entries: entries,
        saved: saved,
      );
      briefing = await weekBriefing(store, () => instant);
      work == null ? feed.clear() : feed.publish(work, instant, later: []);
      reminders = CalendarReminders(
        store.preferences,
        briefing,
        personal: store.personal,
        week: WeekSource(
          briefing: briefing,
          personal: store.personal,
          live: live,
        ),
        plugin: phone,
        now: () => instant,
      );
      await reminders.initialize();
      await pumpEventQueue(times: 60);
    });
    addTearDown(() {
      reminders.dispose();
      briefing.dispose();
      store.dispose();
      feed.clear();
    });
  }

  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    bool still = false,
  }) async {
    final clock = _Clock(weekSunday);
    addTearDown(clock.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: page,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: ClockScope(clock: clock, child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget page({CourseworkFeed? coursework}) => WeekPage(
    store: store,
    briefing: briefing,
    reminders: reminders,
    coursework: coursework,
  );

  /// Lets the reminders plan, and what was said about it go away.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => pumpEventQueue(times: 60));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();
  }

  /// The platform must be itself again before the test ends.
  void done() => debugDefaultTargetPlatformOverride = null;

  group('The offer', () {
    testWidgets('yes plans it, and it is not offered again', (tester) async {
      await open(tester, work: weekWork);
      await pump(tester, page());
      expect(phone.waiting, isEmpty);

      await tester.tap(find.text('Turn on'));
      await settle(tester);
      expect(reminders.weekHour, 18);
      expect(phone.asked, 1);
      // This Sunday at 18:00 is over, so the next one is the first.
      expect(phone.waiting.values.map((item) => item.at).toSet(), {
        DateTime.utc(2026, 10, 25, 16),
        DateTime.utc(2026, 11, 1, 16),
      });
      expect(find.text('Hear this on Sunday evening'), findsNothing);
      done();
    });

    testWidgets('no is no', (tester) async {
      await open(tester, work: weekWork);
      await pump(tester, page());
      await tester.tap(find.text('No thanks'));
      await settle(tester);
      expect(phone.asked, 0);
      expect(phone.waiting, isEmpty);
      expect(find.text('Hear this on Sunday evening'), findsNothing);

      await pump(tester, const SizedBox());
      await pump(tester, page());
      expect(find.text('Hear this on Sunday evening'), findsNothing);
      done();
    });

    testWidgets('a phone that refuses is told about', (tester) async {
      await open(tester, work: weekWork);
      phone.allows = false;
      await pump(tester, page());
      await tester.tap(find.text('Turn on'));
      await tester.runAsync(() => pumpEventQueue(times: 60));
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.textContaining('Allow notifications for Ridge'),
        findsOneWidget,
      );
      await settle(tester);
      expect(reminders.weekHour, isNull);
      expect(phone.waiting, isEmpty);
      done();
    });

    testWidgets('nobody is asked about an empty week', (tester) async {
      await open(tester, events: const [], work: const []);
      await pump(tester, page());
      expect(find.text('Hear this on Sunday evening'), findsNothing);
      done();
    });
  });

  group('What isn’t known is not called nothing', () {
    testWidgets('Amathuba', (tester) async {
      await open(tester);
      final feed = CourseworkFeed();
      addTearDown(feed.dispose);
      await pump(tester, page(coursework: feed));
      expect(find.textContaining('Amathuba'), findsWidgets);
      expect(find.textContaining('Nothing due'), findsNothing);
      done();
    });

    testWidgets('the timetable', (tester) async {
      await open(tester, fails: true, work: const [], entries: [hockey]);
      await pump(tester, page());
      expect(find.text('Hockey practice'), findsWidgets);
      expect(find.textContaining('Nothing on'), findsNothing);
      expect(find.textContaining('Nothing here yet'), findsWidgets);
      expect(find.textContaining('free'), findsNothing);
      done();
    });
  });

  testWidgets('signing out takes the week off the page', (tester) async {
    await open(tester, work: weekWork);
    await pump(tester, page());
    expect(find.textContaining('Class test 2'), findsWidgets);

    await tester.runAsync(() async {
      await store.signOut();
      CourseworkFeed.instance.clear();
      await pumpEventQueue(times: 60);
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Class test 2'), findsNothing);
    expect(find.textContaining('Assignment 4'), findsNothing);
    expect(find.textContaining('classes'), findsNWidgets(1));
    expect(find.text('Add something'), findsOneWidget);
    done();
  });

  testWidgets('another student sees nothing of the one before', (tester) async {
    await open(tester, work: weekWork, entries: [hockey]);
    await pump(tester, page());
    await tester.runAsync(() async {
      (store.studentPortal as WeekPortal)
        ..events = const []
        ..become(StudentSession.active, 'student-2');
      CourseworkFeed.instance.clear();
      await pumpEventQueue(times: 60);
    });
    await tester.pumpAndSettle();
    for (final words in ['Class test 2', 'Assignment 4', 'Hockey']) {
      expect(find.textContaining(words), findsNothing, reason: words);
    }
    done();
  });

  testWidgets('the days can be heard, and a tap opens one', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, work: weekWork);
    await pump(tester, page(), still: true);
    final thursday = find.bySemanticsLabel(
      RegExp('Thursday.*3 classes and 1 test.*Test'),
    );
    expect(thursday, findsOneWidget);
    expect(find.textContaining('Tutorial', findRichText: true), findsNothing);
    await tester.tap(thursday);
    // Nothing moves, so one picture is enough.
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Tutorial', findRichText: true), findsWidgets);
    expect(tester.binding.hasScheduledFrame, isFalse);
    semantics.dispose();
    done();
  });

  group('The setting', () {
    testWidgets('has its hour, and can be switched off', (tester) async {
      await open(tester, work: weekWork, saved: {'weekAhead.hour.v1': 18});
      await pump(tester, RemindersPage(reminders: reminders));
      await tester.tap(find.text('Sunday, 18:00'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sunday, 20:00').last);
      await settle(tester);
      expect(reminders.weekHour, 20);
      // 20:00 this evening is still to come.
      expect(
        phone.waiting.values.map((item) => item.at),
        contains(DateTime.utc(2026, 10, 18, 18)),
      );

      await tester.tap(find.bySemanticsLabel('Your week ahead').last);
      await settle(tester);
      expect(reminders.weekHour, isNull);
      expect(phone.waiting, isEmpty);
      done();
    });

    testWidgets('goes on once the phone allows it', (tester) async {
      await open(tester, work: weekWork);
      phone.allows = false;
      await pump(tester, RemindersPage(reminders: reminders));
      await tester.tap(find.bySemanticsLabel('Your week ahead').last);
      await settle(tester);
      expect(find.textContaining('your week ahead stays off'), findsOneWidget);

      // Back from the phone's settings.
      phone.allows = true;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect(reminders.weekHour, 18);
      expect(find.textContaining('stays off'), findsNothing);
      done();
    });
  });

  testWidgets('Home has it from Sunday afternoon until Monday morning', (
    tester,
  ) async {
    await open(tester, work: weekWork);
    bool at(DateTime time) => WeekTile.of(store, briefing, time) != null;
    expect(at(DateTime.utc(2026, 10, 18, 14, 59)), isFalse);
    expect(at(DateTime.utc(2026, 10, 18, 15)), isTrue);
    expect(at(DateTime.utc(2026, 10, 19, 9, 59)), isTrue);
    expect(at(DateTime.utc(2026, 10, 19, 10)), isFalse);
    expect(at(DateTime.utc(2026, 10, 17, 18)), isFalse);
    done();
  });

  testWidgets('Home has nothing about a week with nothing in it', (
    tester,
  ) async {
    await open(tester, student: null, events: const []);
    expect(WeekTile.of(store, briefing, weekSunday), isNull);
    done();
  });
}
