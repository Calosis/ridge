import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/features/schedule/schedule_week_strip.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

class OctoberPortal extends StudentPortal {
  final starts = <DateTime>[];

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async {
    starts.add(start);
    final events = [
      StudentEvent.fromJson({
        'desc1': 'CSC2002S/LEC',
        'start': '2026-10-23T09:00:00+02:00',
        'end': '2026-10-23T10:00:00+02:00',
      }, calendar: 'Timetable PI'),
      StudentEvent.fromJson({
        'desc1': 'INF2011S/WKS',
        'start': '2026-10-23T14:00:00+02:00',
        'end': '2026-10-23T16:00:00+02:00',
      }, calendar: 'Timetable PI'),
      StudentEvent.fromJson({
        'desc1': 'Orientation market',
        'start': '2026-10-23T12:00:00+02:00',
        'end': '2026-10-23T13:00:00+02:00',
      }, calendar: 'Campus life'),
    ];
    return CalendarFeed(
      events: events
          .where((e) => !e.start!.isBefore(start) && e.start!.isBefore(end))
          .toList(),
      errors: [],
    );
  }
}

void main() {
  testWidgets(
    'October lectures load when navigating back and remain visible under Classes',
    (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final portal = OctoberPortal()..authenticated = true;
      final briefing = CampusBriefing(portal);
      final scroll = ScrollController();
      final clock = CampusClock()..value = DateTime.utc(2026, 11, 15, 12);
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
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.drag(
          find.byKey(const ValueKey('schedule-weeks')),
          const Offset(400, 0),
        );
        await tester.pumpAndSettle();
      }
      expect(
        find.byKey(const ValueKey('calendar-day-2026-11-15')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-10-23')));
      await tester.pumpAndSettle();
      expect(portal.starts, contains(DateTime.utc(2026, 10, 18, 22)));
      expect(find.text('October'), findsOneWidget);
      expect(find.text('Orientation market'), findsOneWidget);
      await tester.tap(find.byTooltip('Filter, showing everything'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Classes'));
      await tester.pumpAndSettle();
      expect(find.text('Only classes'), findsOneWidget);
      expect(find.text('Orientation market'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('CSC2002S'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('CSC2002S'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('INF2011S'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('INF2011S'), findsOneWidget);
      expect(
        briefing.events,
        isEmpty,
      ); // Historical browsing cannot replace Today.
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      clock.dispose();
      scroll.dispose();
      briefing.dispose();
      portal.dispose();
    },
  );

  testWidgets('a link opens its day, and its event once the week has loaded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final portal = OctoberPortal()..authenticated = true;
    final briefing = CampusBriefing(portal);
    final scroll = ScrollController();
    final clock = CampusClock()..value = DateTime.utc(2026, 11, 15, 12);
    // Asked for before the page exists, as when a widget starts the app.
    final link = ScheduleLink()..show(DateTime.utc(2026, 10, 23));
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
              link: link,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Friday 23'), findsOneWidget);
    expect(find.text('CSC2002S'), findsOneWidget);
    expect(find.byType(RidgeSheet), findsNothing);

    link.show(DateTime.utc(2026, 11, 16));
    await tester.pumpAndSettle();
    expect(find.text('Tomorrow'), findsOneWidget);

    final start = DateTime.utc(2026, 10, 23, 12);
    link.show(DateTime.utc(2026, 10, 23), id: 'INF2011S/WKS-$start');
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(RidgeSheet),
        matching: find.text('INF2011S'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // A home-screen widget names a class by its start.
    void showAt(DateTime start) => link.show(
      DateTime.utc(2026, 10, 23),
      id: 'at-${start.millisecondsSinceEpoch}',
    );
    showAt(DateTime.utc(2026, 10, 23, 7));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(RidgeSheet),
        matching: find.text('CSC2002S'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    showAt(DateTime.utc(2026, 10, 23, 6));
    await tester.pumpAndSettle();
    expect(find.text('Friday 23'), findsOneWidget);
    expect(find.byType(RidgeSheet), findsNothing);
    await tester.pumpWidget(const SizedBox());
    link.dispose();
    clock.dispose();
    scroll.dispose();
    briefing.dispose();
    portal.dispose();
  });

  testWidgets('a swipe builds one day, and the title follows into a month', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final portal = OctoberPortal()..authenticated = true;
    final briefing = CampusBriefing(portal);
    final scroll = ScrollController();
    final clock = CampusClock()..value = DateTime.utc(2026, 10, 29, 12);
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
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> swipe() async {
      await tester.timedDragFrom(
        const Offset(360, 600),
        const Offset(-300, 0),
        const Duration(milliseconds: 200),
      );
      await tester.pumpAndSettle();
    }

    ScheduleWeekStrip strip() => tester.widget(find.byType(ScheduleWeekStrip));
    final before = strip();
    await swipe();
    expect(find.text('Tomorrow'), findsOneWidget);
    expect(strip(), same(before), reason: 'The page was built again.');
    await swipe();
    expect(find.text('Saturday 31'), findsOneWidget);
    expect(find.text('October'), findsOneWidget);
    await swipe();
    expect(find.text('Sunday 1'), findsOneWidget);
    expect(find.text('November'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    clock.dispose();
    scroll.dispose();
    briefing.dispose();
    portal.dispose();
  });
}
