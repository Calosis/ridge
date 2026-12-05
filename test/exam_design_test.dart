import 'dart:io';
import 'dart:ui' as ui;

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/exams/exam_details.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/features/exams/exam_widgets.dart';
import 'package:ridge/features/exams/exams_page.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/features/today/today_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Synthetic examinations for layout QA; never records a student's timetable.
StudentEvent exam({
  int day = 13,
  String course = 'ABC1234S',
  bool seat = true,
}) => StudentEvent.fromJson({
  'description1': '$course Exam',
  'description2': '$course Paper 1',
  'description3':
      'Research Methods\nReading time: 0hrs 15min\nWriting time: 2hrs\nTotal duration: 2hrs 15min\nExample Hall\nSeat#: ${seat ? '42' : 'N/A'}',
  'courseCode': course,
  'start': '2027-12-${day.toString().padLeft(2, '0')}T09:00:00+02:00',
  'end': '2027-12-${day.toString().padLeft(2, '0')}T11:15:00+02:00',
}, calendar: 'Examinations');

class DesignPortal extends StudentPortal {
  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async =>
      const CalendarFeed(events: [], errors: []);
}

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  if (!const bool.fromEnvironment('RIDGE_SCREENSHOTS')) return;

  await tester.runAsync(() async {
    final image =
        await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('/tmp/exams-$name.png').writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (!const bool.fromEnvironment('RIDGE_SCREENSHOTS')) return;
    for (final font in ['Geist', 'GeistMono', 'Fraunces']) {
      await (FontLoader(
        font,
      )..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    for (final style in ['Regular', 'Duotone']) {
      await (FontLoader('packages/phosphor_icons/Phosphor$style')..addFont(
            rootBundle.load(
              'packages/phosphor_icons/lib/fonts/${style == 'Regular' ? 'Phosphor' : 'Phosphor-$style'}.ttf',
            ),
          ))
          .load();
    }
  });
  test(
    'exam fields and countdown retain UCT details without fabricating a seat',
    () {
      final info = ExamDetails(exam(seat: false));
      expect(info.subject, 'Research Methods');
      expect(info.venue, 'Example Hall');
      expect(info.paper, 'Paper 1');
      expect(info.readingMinutes, 15);
      expect(info.writingMinutes, 120);
      expect(info.seat, isNull);
      expect(
        examCountdown(exam(), DateTime.utc(2027, 12, 10, 10)),
        'In 3 days',
      );
      expect(
        examCountdown(exam(), DateTime.utc(2027, 12, 13, 9, 30)),
        'In progress',
      );
      expect(
        upcomingExams([exam(day: 8), exam()], DateTime.utc(2027, 12, 10)),
        hasLength(1),
      );
    },
  );
  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('calendar completes exams at their finish time; $brightness', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final portal = DesignPortal()..authenticated = true;
      final afternoon = StudentEvent.fromJson({
        'description1': 'DEF2345S Exam',
        'courseCode': 'DEF2345S',
        'description2': 'DEF2345S Paper 1',
        'description3': 'Example subject\nWriting time: 2hrs\nTotal duration: 2hrs\nExample Hall\nSeat#: N/A',
        'start': '2027-12-13T14:00:00+02:00',
        'end': '2027-12-13T16:00:00+02:00',
      }, calendar: 'Examinations');
      portal.updateExams([
        exam(),
        afternoon,
        exam(day: 17, course: 'GHI3456S'),
      ]);
      final briefing = CampusBriefing(portal), scroll = ScrollController();
      final sync = ExamSync(portal, () => throw StateError('Not requested'));
      final clock = CampusClock()..value = DateTime.utc(2027, 12, 13, 10);
      final boundary = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(brightness),
          home: ClockScope(
            clock: clock,
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(390, 844),
                disableAnimations: true,
              ),
              child: Scaffold(
                body: RepaintBoundary(
                  key: boundary,
                  child: SchedulePage(
                    briefing: briefing,
                    scrollController: scroll,
                    onSignIn: () {},
                    examSync: sync,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final c = brightness == Brightness.light
          ? RidgeColors.day
          : RidgeColors.night;
      final day = find.byKey(const ValueKey('calendar-day-2027-12-13'));
      Color borderColor(Finder finder) =>
          ((tester.widget<AnimatedContainer>(finder).decoration!
                          as BoxDecoration)
                      .border!
                  as Border)
              .top
              .color;
      // An in-progress paper keeps its upcoming treatment.
      expect(find.text('COMPLETED'), findsNothing);
      expect(borderColor(day), c.amber.withValues(alpha: .55));
      clock.value = DateTime.utc(2027, 12, 13, 11, 15);
      await tester.pumpAndSettle();
      expect(find.text('COMPLETED'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsNothing);
      // A day with another paper still ahead keeps its amber marker.
      expect(borderColor(day), c.amber.withValues(alpha: .55));
      clock.value = DateTime.utc(2027, 12, 13, 16);
      await tester.pumpAndSettle();
      expect(find.text('COMPLETED'), findsNWidgets(2));
      expect(borderColor(day), c.fynbos.withValues(alpha: .55));
      expect(
        find.descendant(of: day, matching: find.byIcon(Icons.check_circle)),
        findsNothing,
      );
      final future = find.byKey(const ValueKey('calendar-day-2027-12-17'));
      expect(borderColor(future), c.amber.withValues(alpha: .55));
      expect(tester.takeException(), isNull);
      await capture(
        tester,
        boundary,
        'completed-${brightness == Brightness.light ? 'day' : 'night'}',
      );
      await tester.pumpWidget(const SizedBox());
      clock.dispose();
      scroll.dispose();
      briefing.dispose();
      sync.dispose();
      portal.dispose();
    });
  }
  for (final variant in [
    ('day', const Size(390, 844), 1.0, Brightness.light),
    ('night', const Size(390, 844), 1.0, Brightness.dark),
    ('large', const Size(320, 900), 1.6, Brightness.light),
  ]) {
    testWidgets('exam surfaces ${variant.$1} fit and open structured details', (
      tester,
    ) async {
      tester.view.physicalSize = variant.$2;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final portal = DesignPortal()..authenticated = true;
      portal.updateExams([
        exam(),
        exam(day: 17, course: 'DEF2345S'),
        exam(day: 8, course: 'GHI3456S'),
      ]);
      portal.examsUpdated = DateTime.utc(2027, 12, 10, 7, 59);
      final sync = ExamSync(portal, () => throw StateError('Not requested'));
      final clock = CampusClock()..value = DateTime.utc(2027, 12, 10, 10);
      final boundary = GlobalKey();
      Future<void> render(Widget child) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ridgeTheme(variant.$4),
            home: MediaQuery(
              data: MediaQueryData(
                size: variant.$2,
                textScaler: TextScaler.linear(variant.$3),
                disableAnimations: true,
              ),
              child: ClockScope(
                clock: clock,
                child: RepaintBoundary(key: boundary, child: child),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await render(ExamsPage(sync: sync));
      expect(find.text('Up to date'), findsOneWidget);
      await capture(tester, boundary, 'plan-${variant.$1}');
      await tester.scrollUntilVisible(
        find.text('Coming up'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Coming up'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Past exams'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Past exams'), findsOneWidget);
      expect(find.text('GHI3456S'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('ABC1234S'),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('ABC1234S'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ABC1234S'));
      await tester.pumpAndSettle();
      expect(find.text('WHERE TO BE'), findsOneWidget);
      expect(find.text('YOUR EXAM TIME'), findsOneWidget);
      expect(find.text('15 min'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Close exam details'));
      await tester.pumpAndSettle();
      await render(
        Scaffold(
          body: SingleChildScrollView(child: ExamDetailSheet(event: exam())),
        ),
      );
      final paper = find.text('Paper 1');
      expect(tester.widget<Text>(paper).style?.fontSize, 14);
      expect(tester.widget<Text>(paper).style?.fontWeight, FontWeight.w700);
      await capture(tester, boundary, 'detail-${variant.$1}');
      final hasSeat = variant.$1 != 'night';
      await render(
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: ExamHomeCard(
                event: exam(seat: hasSeat),
                remaining: 2,
                onTap: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('Next exam'), findsOneWidget);
      expect(find.text('Mon, 13 Dec'), findsOneWidget);
      expect(find.text('09:00–11:15'), findsOneWidget);
      expect(tester.widget<Text>(paper).style?.fontWeight, FontWeight.w700);
      expect(find.text('Example Hall'), findsOneWidget);
      expect(
        find.text(hasSeat ? 'Seat 42' : 'Seat not specified'),
        findsOneWidget,
      );
      await capture(tester, boundary, 'hero-${variant.$1}');
      final briefing = CampusBriefing(portal), scroll = ScrollController();
      await render(
        Scaffold(
          body: SchedulePage(
            briefing: briefing,
            scrollController: scroll,
            onSignIn: () {},
            examSync: sync,
          ),
        ),
      );
      await tester.tap(find.byTooltip('Next week'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('13'));
      await tester.pumpAndSettle();
      await capture(tester, boundary, 'calendar-${variant.$1}');
      expect(find.byKey(const ValueKey('exam-connection-card')), findsNothing);
      expect(find.text('All exams'), findsOneWidget);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      await tester.tap(find.text('Exams'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('All exams'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All exams'));
      await tester.pumpAndSettle();
      expect(find.byType(ExamsPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
      briefing.dispose();
      sync.dispose();
      portal.dispose();
      clock.dispose();
    });
  }
  for (final connected in [true, false]) {
    testWidgets('calendar stays quiet with no exams, connected=$connected', (
      tester,
    ) async {
      final portal = DesignPortal()..authenticated = true;
      if (connected) portal.updateExams([]);
      final sync = ExamSync(portal, () => throw StateError('Not requested'));
      final briefing = CampusBriefing(portal), scroll = ScrollController();
      final clock = CampusClock()..value = DateTime.utc(2027, 12, 10, 10);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: ClockScope(
            clock: clock,
            child: Scaffold(
              body: SchedulePage(
                briefing: briefing,
                scrollController: scroll,
                onSignIn: () {},
                examSync: sync,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('exam-connection-card')), findsNothing);
      expect(find.text('Exams'), findsNothing);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      if (connected) {
        expect(find.text('All exams'), findsNothing);
      } else {
        expect(find.text('All exams'), findsOneWidget);
        await tester.tap(find.text('All exams'));
        await tester.pumpAndSettle();
        expect(find.byType(ExamsPage), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      clock.dispose();
      scroll.dispose();
      briefing.dispose();
      sync.dispose();
      portal.dispose();
    });
  }
  testWidgets(
    'connection status never reports stale or failed data as up to date',
    (tester) async {
      final portal = DesignPortal()..authenticated = true;
      final sync = ExamSync(portal, () => throw StateError('Not requested'));
      final clock = CampusClock()..value = DateTime.utc(2027, 12, 10, 10);
      final boundary = GlobalKey();
      Future<void> render() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ridgeTheme(Brightness.light),
            home: ClockScope(
              clock: clock,
              child: Scaffold(
                body: RepaintBoundary(
                  key: boundary,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: ExamSyncPanel(sync: sync),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await render();
      expect(find.text('Timetable hasn’t been checked'), findsOneWidget);
      await capture(tester, boundary, 'connect');
      portal.updateExams([exam()]);
      portal.examsUpdated = DateTime.utc(2027, 12, 10, 7, 59);
      sync.needsInteraction = true;
      await render();
      expect(find.text('UCT confirmation needed'), findsOneWidget);
      expect(find.text('Up to date'), findsNothing);
      sync.needsInteraction = false;
      sync.error = 'Offline';
      await render();
      expect(find.text('Exam updates need attention'), findsOneWidget);
      sync.error = null;
      sync.loading = true;
      await render();
      expect(find.text('Checking for updates'), findsOneWidget);
      sync.loading = false;
      portal.examsUpdated = DateTime.utc(2027, 12, 10, 7);
      await render();
      expect(find.text('Check for exam updates'), findsOneWidget);
      expect(find.text('Up to date'), findsNothing);
      portal.examsUpdated = DateTime.utc(2027, 12, 8, 7, 59);
      sync.loading = true;
      await render();
      expect(find.text(staleExamTimetableWarning), findsOneWidget);
      expect(find.text('Official UCT timetable'), findsOneWidget);
      portal.examsUpdated = DateTime.utc(2027, 12, 10, 7, 59);
      await render();
      expect(find.text(staleExamTimetableWarning), findsNothing);
      await tester.pumpWidget(const SizedBox());
      sync.dispose();
      portal.dispose();
      clock.dispose();
    },
  );
  testWidgets('home has no exam promotion when the timetable is empty', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'ridgeWelcomed': true});
    final portal = DesignPortal()..authenticated = true;
    portal.updateExams([]);
    final store = CampusStore(
      await SharedPreferences.getInstance(),
      portal: portal,
    );
    final briefing = CampusBriefing(portal), scroll = ScrollController();
    final clock = CampusClock()..value = DateTime.utc(2027, 12, 10, 10);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: ClockScope(
          clock: clock,
          child: Scaffold(
            body: TodayPage(
              store: store,
              briefing: briefing,
              scrollController: scroll,
              onNavigate: (_) {},
              onProfile: () {},
              onSafety: () {},
              onSignIn: () {},
              onShuttle: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ExamSyncPanel), findsNothing);
    expect(find.byType(ExamHomeCard), findsNothing);
    expect(find.text('You’re all caught up.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    clock.dispose();
    scroll.dispose();
    briefing.dispose();
    store.dispose();
  });
  testWidgets(
    'home prioritizes the next exam above the empty schedule message',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'ridgeWelcomed': true});
      final portal = DesignPortal()..authenticated = true;
      portal.updateExams([exam(), exam(day: 8)]);
      portal.examsUpdated = DateTime.utc(2027, 12, 10, 7, 59);
      final store = CampusStore(
        await SharedPreferences.getInstance(),
        portal: portal,
      );
      final briefing = CampusBriefing(portal), scroll = ScrollController();
      final clock = CampusClock()..value = DateTime.utc(2027, 12, 10, 10);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              disableAnimations: true,
            ),
            child: ClockScope(
              clock: clock,
              child: Scaffold(
                body: RepaintBoundary(
                  key: key,
                  child: ColoredBox(
                    color: RidgeColors.day.canvas,
                    child: TodayPage(
                      store: store,
                      briefing: briefing,
                      scrollController: scroll,
                      onNavigate: (_) {},
                      onProfile: () {},
                      onSafety: () {},
                      onSignIn: () {},
                      onShuttle: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Next exam'), findsOneWidget);
      expect(find.text('You’re all caught up.'), findsNothing);
      expect(tester.takeException(), isNull);
      await capture(tester, key, 'home');
      await tester.pumpWidget(const SizedBox());
      briefing.dispose();
      scroll.dispose();
      clock.dispose();
      store.dispose();
    },
  );
}
