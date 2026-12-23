import 'package:ridge/api/exams/exam_http_session.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/exams/exam_changes.dart';
import 'package:ridge/data/exams/exam_details.dart';
import 'package:ridge/data/exams/exam_entry.dart';
import 'package:ridge/data/exams/exam_outlook.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/features/exams/exam_agreement_card.dart';
import 'package:ridge/features/exams/exam_stage.dart';
import 'package:ridge/features/exams/exam_widgets.dart' hide examNote;
import 'package:ridge/features/exams/exams_page.dart';
import 'package:ridge/features/schedule/schedule_exam_entry.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/features/study/plan/study_plan_page.dart';
import 'package:ridge/features/today/today_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'exam_site_fixture.dart';
import 'exam_year_fixture.dart';

Finder inSheet(Finder finder) =>
    find.descendant(of: find.byType(RidgeSheet), matching: finder);

Finder calendarDay(int day) =>
    find.byKey(ValueKey('calendar-day-2027-12-$day'));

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
                body: SchedulePage(
                  briefing: briefing,
                  scrollController: scroll,
                  onSignIn: () {},
                  examSync: sync,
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
      String marked(int day) => tester.getSemantics(calendarDay(day)).label;
      final done = find.descendant(
        of: calendarDay(13),
        matching: find.byIcon(PhosphorIconsFill.checkCircle),
      );
      // An in-progress paper is not over yet.
      expect(find.text('Done'), findsNothing);
      expect(find.text('Exam now · 1 hr 15 min left'), findsOneWidget);
      expect(marked(13), contains('exam'));
      expect(done, findsNothing);
      clock.value = DateTime.utc(2027, 12, 13, 11, 15);
      await tester.pumpAndSettle();
      expect(find.text('Done'), findsOneWidget);
      // A day with another paper still ahead keeps its marker.
      expect(marked(13), contains('exam'));
      expect(done, findsNothing);
      clock.value = DateTime.utc(2027, 12, 13, 16);
      await tester.pumpAndSettle();
      expect(find.text('Done'), findsNWidgets(2));
      expect(marked(13), contains('exams done'));
      expect(tester.widget<Icon>(done).color, c.fynbos);
      expect(marked(17), contains('exam'));
      expect(tester.takeException(), isNull);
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
              child: ClockScope(clock: clock, child: child),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await render(ExamsPage(sync: sync));
      expect(find.byType(RidgeNote), findsNothing);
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
      // Folded away until asked for.
      expect(find.textContaining('GHI3456S'), findsNothing);
      final next = find.text('ABC1234S · Paper 1');
      await tester.scrollUntilVisible(
        next,
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(next);
      await tester.pumpAndSettle();
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(inSheet(find.text('ABC1234S · Paper 1')), findsOneWidget);
      expect(inSheet(find.text('Monday 13 December 2027')), findsOneWidget);
      expect(inSheet(find.text('09:00')), findsOneWidget);
      expect(inSheet(find.text('11:15')), findsOneWidget);
      expect(inSheet(find.text('Example Hall')), findsOneWidget);
      expect(inSheet(find.text('42')), findsOneWidget);
      expect(inSheet(find.text('15 min')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      final hasSeat = variant.$1 != 'night';
      await render(
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: ExamCard(event: exam(seat: hasSeat)),
            ),
          ),
        ),
      );
      expect(find.text('Exam in 3 days · Mon 13 Dec'), findsOneWidget);
      expect(find.text('ABC1234S · Paper 1'), findsOneWidget);
      expect(find.text('09:00 to 11:15'), findsOneWidget);
      expect(find.text('Example Hall'), findsOneWidget);
      if (hasSeat) {
        // Readable at arm's length, also in the smallest card.
        expect(tester.getSize(find.text('42')).height, greaterThan(28));
      } else {
        expect(find.text('No seat listed'), findsOneWidget);
        expect(find.text('42'), findsNothing);
      }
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
      await tester.drag(
        find.byKey(const ValueKey('schedule-weeks')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(calendarDay(13));
      await tester.pumpAndSettle();
      expect(find.byType(ExamSyncPanel), findsNothing);
      final entry = find.byKey(const ValueKey('calendar-all-exams'));
      for (final text in ['2 exams', 'First in 3 days']) {
        expect(
          find.descendant(of: entry, matching: find.text(text)),
          findsOneWidget,
        );
      }
      await tester.tap(find.byTooltip('Filter, showing everything'));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(find.text('Exams')));
      await tester.pumpAndSettle();
      expect(find.text('Only exams'), findsOneWidget);
      expect(find.byType(ExamCard), findsOneWidget);
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await tester.tap(entry);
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
      expect(find.byType(ExamSyncPanel), findsNothing);
      final entry = find.byKey(const ValueKey('calendar-all-exams'));
      // Without exams there is nothing to filter for.
      await tester.tap(find.byTooltip('Filter, showing everything'));
      await tester.pumpAndSettle();
      expect(inSheet(find.text('Classes')), findsOneWidget);
      expect(inSheet(find.text('Exams')), findsNothing);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(entry, findsNothing);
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
      Future<void> render() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ridgeTheme(Brightness.light),
            home: ClockScope(
              clock: clock,
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      ExamSyncPanel(sync: sync),
                      ExamSource(sync: sync),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      portal.updateExams([exam()]);
      portal.examsUpdated = DateTime.utc(2027, 12, 10, 7, 59);
      // What was read is still good, so nobody has to do anything yet.
      sync.needsInteraction = true;
      await render();
      expect(find.byType(RidgeNote), findsNothing);
      sync.needsInteraction = false;
      sync.error = 'Offline';
      await render();
      expect(find.byType(RidgeNote), findsNothing);
      sync.error = null;
      sync.loading = true;
      await render();
      expect(find.byType(RidgeNote), findsNothing);
      sync.loading = false;
      portal.examsUpdated = DateTime.utc(2027, 12, 10, 7);
      await render();
      expect(find.byType(RidgeNote), findsNothing);
      expect(find.text('Updated 09:00'), findsOneWidget);
      portal.examsUpdated = DateTime.utc(2027, 12, 8, 7, 59);
      sync.loading = true;
      await render();
      // Still there while Ridge asks UCT.
      expect(find.text('Exams last updated 2 days ago'), findsOneWidget);
      expect(find.textContaining('may have changed'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      // The button says what it does.
      sync
        ..loading = false
        ..needsInteraction = true;
      await render();
      expect(find.text('Check at UCT'), findsOneWidget);
      sync.needsSignIn = true;
      await render();
      expect(find.text('Sign in again'), findsOneWidget);
      sync.needsInteraction = sync.needsSignIn = false;
      portal.examsUpdated = DateTime.utc(2027, 12, 10, 7, 59);
      await render();
      expect(find.textContaining('may have changed'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      sync.dispose();
      portal.dispose();
      clock.dispose();
    },
  );
  group('a warning about exams', () {
    // Someone's exam, last checked a minute ago unless a test says otherwise.
    final now = DateTime.utc(2027, 12, 10, 10);
    final checked = DateTime.utc(2027, 12, 10, 7, 59);
    late DesignPortal portal;
    late ExamSync sync;

    setUp(() {
      portal = DesignPortal()..authenticated = true;
      sync = ExamSync(portal, () => throw StateError('Not requested'));
    });

    Future<void> show(WidgetTester tester, Widget child) async {
      final clock = CampusClock()..value = now;
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: ClockScope(clock: clock, child: child),
        ),
      );
      await tester.pumpAndSettle();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        clock.dispose();
      });
    }

    Future<void> expectCalm(
      WidgetTester tester, {
      required String title,
    }) async {
      void check() {
        expect(find.byType(QuietWarning), findsNothing);
        expect(
          find.byWidgetPredicate(
            (w) => w is RidgeNote && w.tone == RidgeTone.caution,
          ),
          findsNothing,
        );
        expect(
          find.textContaining(
            RegExp('confirm|not updated|not checked', caseSensitive: false),
          ),
          findsNothing,
        );
      }

      expect(examTimetableNote(sync, now), isNull);
      expect(ScheduleExamEntry.isNeeded(sync, now), isFalse);
      await show(tester, ExamsPage(sync: sync));
      expect(find.text(title), findsOneWidget);
      check();
      // UCT's own page stays one tap away.
      await tester.scrollUntilVisible(
        find.text('Open UCT’s exam page'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Open UCT’s exam page'), findsOneWidget);
      check();
    }

    testWidgets('is not there before the first answer', (tester) async {
      await expectCalm(tester, title: 'No exams here yet');
    });
    testWidgets('is not there while UCT lists none', (tester) async {
      portal
        ..updateExams([])
        ..examsUpdated = checked;
      await expectCalm(tester, title: 'No exams here yet');

      // Nor after an old answer, or a later failure.
      portal.examsUpdated = DateTime.utc(2027, 11, 20);
      await expectCalm(tester, title: 'No exams here yet');
      portal.examsUpdated = checked;
      sync.error = 'Offline';
      await expectCalm(tester, title: 'No exams here yet');
    });
    testWidgets('is not there when nothing is saved and UCT cannot be read', (
      tester,
    ) async {
      sync.needsInteraction = true;
      await expectCalm(tester, title: 'No exams here yet');
      sync
        ..needsInteraction = false
        ..error = 'The page made no sense';
      await expectCalm(tester, title: 'No exams here yet');
    });
    testWidgets('is not there about past exams', (tester) async {
      portal
        ..updateExams([exam(day: 8)])
        ..examsUpdated = DateTime.utc(2027, 12);
      sync.needsInteraction = true;
      await expectCalm(tester, title: 'All your exams are done');
      sync
        ..needsInteraction = false
        ..error = 'Offline';
      await expectCalm(tester, title: 'All your exams are done');
    });
    testWidgets('is there when an exam ahead may be wrong', (tester) async {
      Future<void> expectWarning(String note, String title) async {
        expect(examTimetableNote(sync, now), note);
        expect(ScheduleExamEntry.isNeeded(sync, now), isTrue);
        await show(
          tester,
          Scaffold(
            body: ScheduleExamEntry(sync: sync, onOpen: () {}),
          ),
        );
        expect(find.text(note), findsOneWidget);
        await show(tester, ExamsPage(sync: sync));
        expect(find.textContaining(title), findsOneWidget);
        expect(find.text('Research Methods'), findsOneWidget);
      }

      portal
        ..updateExams([exam()])
        ..examsUpdated = checked;
      sync
        ..needsInteraction = true
        ..error = 'Offline';
      expect(examTimetableNote(sync, now), isNull);
      sync
        ..needsInteraction = false
        ..error = null
        ..unlisted = true;
      await expectWarning(
        'UCT’s own list is empty right now',
        'UCT’s own list is empty',
      );
      sync.unlisted = false;
      portal.examsUpdated = DateTime.utc(2027, 12, 7);
      await expectWarning(
        'Exam times last updated 3 days ago',
        'Exams last updated 3 days ago',
      );
    });
  });
  testWidgets('an exam ahead offers study time, a finished one does not', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final portal = DesignPortal()..authenticated = true;
    final store = CampusStore(
      await SharedPreferences.getInstance(),
      portal: portal,
    );
    final clock = CampusClock()..value = DateTime.utc(2027, 12, 10, 10);
    addTearDown(() {
      clock.dispose();
      store.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        builder: (context, child) => ClockScope(clock: clock, child: child!),
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                for (final day in [8, 13])
                  TextButton(
                    onPressed: () =>
                        showExamDetail(context, exam(day: day), store: store),
                    child: Text('Exam on $day'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Exam on 8'));
    await tester.pumpAndSettle();
    expect(inSheet(find.text('Your time')), findsOneWidget);
    expect(find.text('Plan study time'), findsNothing);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Exam on 13'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Plan study time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan study time'));
    await tester.pumpAndSettle();
    expect(find.byType(StudyPlanPage), findsOneWidget);
  });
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
    final briefing = CampusBriefing(
      portal,
      now: () => DateTime.utc(2027, 12, 10, 8),
    );
    final scroll = ScrollController();
    final clock = CampusClock()..value = DateTime.utc(2027, 12, 10, 10);
    await tester.runAsync(briefing.refresh);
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
    expect(find.byType(ExamCard), findsNothing);
    expect(find.text('No classes today.'), findsOneWidget);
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
      await tester.runAsync(briefing.refresh);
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
        ),
      );
      await tester.pumpAndSettle();
      // One card, for the exam still ahead: which day, when and where.
      Finder inCard(Finder finder) =>
          find.descendant(of: find.byType(ExamCard), matching: finder);
      expect(find.byType(ExamCard), findsOneWidget);
      expect(inCard(find.text('Exam in 3 days · Mon 13 Dec')), findsOneWidget);
      expect(inCard(find.text('09:00 to 11:15')), findsOneWidget);
      expect(inCard(find.text('Example Hall')), findsOneWidget);
      for (final free in [
        'No classes today.',
        'Your classes haven’t loaded yet.',
      ]) {
        expect(find.text(free), findsNothing);
      }
      const stale = 'Exam times last updated 2 days ago';
      expect(find.text(stale), findsNothing);
      // Two days on without a check, the same card says so.
      portal.examsUpdated = DateTime.utc(2027, 12, 8, 7);
      clock.value = DateTime.utc(2027, 12, 10, 10, 1);
      await tester.pumpAndSettle();
      expect(inCard(find.text(stale)), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      briefing.dispose();
      scroll.dispose();
      clock.dispose();
      store.dispose();
    },
  );

  testWidgets('a card among other things says what can or did change', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final live = await examYearLive(
      site: examSitePage(
        chosen: '2027 Year-end exams',
        notice:
            'The examination cycle is scheduled for 1 - 20 December 2027. The '
            'first provisional timetable has now been published.',
      ),
      calendar: false,
    );
    final store = CampusStore(
      await SharedPreferences.getInstance(),
      portal: DesignPortal()..authenticated = true,
      live: live,
    );
    addTearDown(store.dispose);
    final upcoming = exam();
    store.studentPortal
      ..updateExams([upcoming])
      ..examChanges = [
        ExamChange(
          exam: ExamChange.keyOf(upcoming),
          part: ExamPart.venue,
          before: 'Old Hall',
          noticed: DateTime.utc(2027, 11, 20),
        ).toJson(),
      ];
    final clock = CampusClock()..value = DateTime.utc(2027, 11, 21, 9);
    addTearDown(clock.dispose);
    await live.examNotice.open();
    await tester.pumpWidget(
      ClockScope(
        clock: clock,
        child: MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Scaffold(
            body: ExamCard(
              event: upcoming,
              store: store,
              note: examNote(store.examSync, upcoming, clock.value),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Provisional'), findsOneWidget);
    expect(find.text('Venue changed. It was Old Hall.'), findsOneWidget);
  });

  testWidgets('the seat stays on paper while the exam is on', (tester) async {
    final clock = CampusClock()..value = DateTime.utc(2027, 12, 13, 10);
    addTearDown(clock.dispose);
    const sheet = ValueKey('sheet');
    await tester.pumpWidget(
      ClockScope(
        clock: clock,
        child: MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: RepaintBoundary(
                key: sheet,
                child: ExamCard(event: exam()),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final box = tester.renderObject<RenderRepaintBoundary>(find.byKey(sheet));
    final origin = tester.getTopLeft(find.byKey(sheet));
    final seat = tester.getRect(find.text('42'));
    final title = tester.getRect(find.text('Research Methods'));
    final (:paper, :paint) = (await tester.runAsync(() async {
      final image = await box.toImage();
      final data = (await image.toByteData())!;
      Color at(Offset place) {
        final spot = place - origin;
        final i = (spot.dy.round() * image.width + spot.dx.round()) * 4;
        return Color.fromARGB(
          255,
          data.getUint8(i),
          data.getUint8(i + 1),
          data.getUint8(i + 2),
        );
      }

      final result = (
        paper: at(seat.centerRight + const Offset(40, 0)),
        paint: at(title.centerRight + const Offset(20, 0)),
      );
      image.dispose();
      return result;
    }))!;
    expect(paper, RidgeColors.day.surface);
    expect(paint, isNot(RidgeColors.day.surface));
  });

  testWidgets('UCT’s question is asked in its own words, and nothing is '
      'agreed before the button', (tester) async {
    final portal = DesignPortal()..authenticated = true;
    final sync = ExamSync(portal, _NoSession.new)
      ..agreement = const ExamAgreement('I have read the made-up rules');
    addTearDown(() {
      sync.dispose();
      portal.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: ExamAgreementCard(sync: sync, agreement: sync.agreement!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('“I have read the made-up rules”'), findsOneWidget);
    expect(find.text('Read the manual'), findsOneWidget);
    expect(portal.examAgreement, isNull);
    await tester.tap(find.text('Agree and show my exams'));
    await tester.pumpAndSettle();
    expect(portal.examAgreement, 'I have read the made-up rules');
  });

  testWidgets('UCT’s entry page brings the question to the Exams page, also '
      'over exams that are there', (tester) async {
    for (final saved in [
      <StudentEvent>[],
      [exam()],
    ]) {
      final site = FakeExamSite(list: examListPage());
      final portal = DesignPortal()
        ..authenticated = true
        ..personId = examStudent;
      if (saved.isNotEmpty) portal.updateExams(saved);
      final sync = ExamSync(
        portal,
        () => ExamHttpSession(
          cookieReader: () async => 'exam-session=fake',
          client: site.client,
        ),
        now: () => DateTime.utc(2027, 11, 21, 9),
      );
      final clock = CampusClock()..value = DateTime.utc(2027, 11, 21, 9);
      await tester.pumpWidget(
        ClockScope(
          clock: clock,
          child: MaterialApp(
            theme: ridgeTheme(Brightness.light),
            home: ExamsPage(sync: sync),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ExamAgreementCard), findsNothing);
      await sync.refresh();
      await tester.pumpAndSettle();
      expect(find.text('“$examSentence”'), findsOneWidget);
      expect(site.way, isNot(contains(startsWith('POST'))));
      expect(portal.examEvents, hasLength(saved.length));

      await tester.tap(find.text('Agree and show my exams'));
      await tester.pumpAndSettle();
      expect(site.way.where((step) => step.startsWith('POST')), hasLength(1));
      expect(find.byType(ExamAgreementCard), findsNothing);
      await tester.pumpWidget(const SizedBox());
      sync.dispose();
      portal.dispose();
      clock.dispose();
    }
  });

  test('a change is told with what it was before', () {
    final now = DateTime.utc(2027, 5, 10);
    ExamChange change(ExamPart part, String before) =>
        ExamChange(exam: 'ABC1234S', part: part, before: before, noticed: now);
    expect(changeWords([], now), isNull);
    expect(
      changeWords([change(ExamPart.venue, 'Old Hall')], now),
      'Venue changed. It was Old Hall.',
    );
    expect(changeWords([change(ExamPart.seat, '')], now), 'Seat added.');
    expect(
      changeWords([
        change(ExamPart.venue, 'Old Hall'),
        change(ExamPart.seat, '12'),
      ], now),
      'Venue and seat changed.',
    );
  });
}

class _NoSession implements ExamSession {
  @override
  Future<String> readTimetable() async => throw const PortalException('Off');

  @override
  void close() {}
}
