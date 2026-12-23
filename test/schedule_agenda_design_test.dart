import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final events = [
    for (final row in [
      ('CSC2002S/LEC', 9, 10, ''),
      ('CSC2042S/LEC', 10, 11, ''),
      ('INF2011S/WKS', 14, 16, 'Leslie Social Sciences, room 2A'),
    ])
      StudentEvent.fromJson({
        'desc1': row.$1,
        'start': '2026-10-23T${row.$2.toString().padLeft(2, '0')}:00:00+02:00',
        'end': '2026-10-23T${row.$3.toString().padLeft(2, '0')}:00:00+02:00',
        'locCode': row.$4,
      }, calendar: 'Timetable PI'),
  ];
  for (final variant in [
    ('day', const Size(390, 540), 1.0, Brightness.light),
    ('night', const Size(390, 540), 1.0, Brightness.dark),
    ('large-text', const Size(320, 740), 1.5, Brightness.light),
  ]) {
    testWidgets(
      'compact agenda ${variant.$1} keeps times, duration and details readable',
      (tester) async {
        tester.view.physicalSize = variant.$2;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: ridgeTheme(variant.$4),
            home: MediaQuery(
              data: MediaQueryData(
                size: variant.$2,
                textScaler: TextScaler.linear(variant.$3),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: ScheduleTimeline(
                    events: events,
                    date: DateTime.utc(2026, 10, 23),
                    now: DateTime.utc(2026, 11, 15),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('CSC2002S'), findsOneWidget);
        expect(find.text('Lecture · 1 hr'), findsNWidgets(2));
        expect(find.text('Workshop · 2 hr'), findsOneWidget);
        // Its time comes first: beside the words, or above them.
        expect(find.textContaining('09:00'), findsOneWidget);
        expect(
          tester.getTopLeft(find.textContaining('09:00')).dx,
          lessThanOrEqualTo(tester.getTopLeft(find.text('CSC2002S')).dx),
        );
        expect(find.text('Leslie Social Sciences, room 2A'), findsOneWidget);
        expect(find.text('No venue listed'), findsNWidgets(2));
        // Back to back needs no word; the three hours after it are free.
        expect(find.text('3 hr free'), findsOneWidget);

        Rect row(StudentEvent event) => tester.getRect(
          find.byKey(ValueKey('schedule-row-${event.title}-${event.start}')),
        );
        for (final (before, after) in [(0, 1), (1, 2)]) {
          expect(
            row(events[before]).bottom,
            lessThanOrEqualTo(row(events[after]).top),
          );
        }
        // Every class stands on a sheet of its own. Back to back they follow
        // each other closely, and free time takes more room.
        expect(find.byType(RidgeDaySheet), findsNWidgets(3));
        double between(int index) =>
            row(events[index + 1]).top - row(events[index]).bottom;
        expect(between(1), greaterThan(between(0)));
        if (variant.$3 == 1) {
          expect(
            tester.getSize(find.byType(ScheduleTimeline)).height,
            lessThan(480),
          );
        }

        await tester.tap(find.text('CSC2002S'));
        await tester.pumpAndSettle();
        Finder inSheet(Finder finder) =>
            find.descendant(of: find.byType(RidgeSheet), matching: finder);
        expect(inSheet(find.text('CSC2002S')), findsOneWidget);
        expect(inSheet(find.text('Lecture')), findsOneWidget);
        expect(inSheet(find.text('09:00')), findsOneWidget);
        expect(inSheet(find.text('10:00')), findsOneWidget);
        // The code and the kind are all that UCT's own title says.
        expect(inSheet(find.textContaining('/LEC')), findsNothing);
        expect(inSheet(find.textContaining('CSC2042S')), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
