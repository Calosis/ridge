import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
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
        await tester.tap(find.byTooltip('Previous week'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('23'));
      await tester.pumpAndSettle();
      expect(portal.starts, contains(DateTime.utc(2026, 10, 18, 22)));
      expect(find.text('October'), findsOneWidget);
      await tester.tap(find.text('Classes'));
      await tester.pumpAndSettle();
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
}
