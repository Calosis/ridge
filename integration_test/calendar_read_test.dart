// Read-only audit using this Flutter app's own session; never logs event bodies.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'published October timetable can be fetched with historical bounds',
    (tester) async {
      final portal = StudentPortal();
      addTearDown(portal.dispose);
      expect(
        await portal.restore(),
        isTrue,
        reason:
            'Sign into this Flutter app before running the read-only audit.',
      );
      final feed = await portal.timetable(
        DateTime.utc(2026, 10, 18, 22),
        DateTime.utc(2026, 10, 25, 22),
      );
      // Counts only, so no personal timetable information is printed to logs.
      // ignore: avoid_print
      print(
        'CALENDAR_AUDIT calendars=${feed.calendars.length} events=${feed.events.length} errors=${feed.errors.length}',
      );
      expect(feed.errors, isEmpty);
      final friday = feed.events.where((event) {
        final start = uctTime(event.start!);
        return start.year == 2026 && start.month == 10 && start.day == 23;
      }).toList();
      expect(
        friday.any(
          (e) => e.title.contains('CSC2002S') && uctTime(e.start!).hour == 9,
        ),
        isTrue,
        reason: 'The 23 October 09:00 lecture shown in the supplied screenshot is returned.',
      );
      expect(
        friday.any(
          (e) => e.title.contains('INF2011S') && uctTime(e.start!).hour == 14,
        ),
        isTrue,
        reason: 'The 23 October 14:00 workshop shown in the supplied screenshot is returned.',
      );
      // ignore: avoid_print
      print('CALENDAR_AUDIT screenshot_entries_verified=true');
    },
  );
}
