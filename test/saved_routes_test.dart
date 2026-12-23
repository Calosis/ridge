import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/profile/saved_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Clock extends CampusClock {
  _Clock(this.time);

  final DateTime time;

  @override
  DateTime get value => time;
}

/// Leaves UC South on weekdays at 08:00 and 09:00, on a dated sheet.
final _claremont = ShuttleRoute(
  id: '1',
  number: '1',
  name: 'Claremont',
  notice: '26 OCTOBER - 20 NOVEMBER 2026',
  sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
  tabs: [
    Timetable(
      label: 'Mon - Fri',
      gid: '0',
      rows: [
        ['UC SOUTH', 'CLAREMONT'],
        ['08:00', '08:15'],
        ['09:00', '09:15'],
      ],
    ),
  ],
);

void main() {
  /// Opens Saved at [now], and looks.
  void saved(String name, DateTime now, void Function() check) =>
      testWidgets(name, (tester) async {
        SharedPreferences.setMockInitialValues({
          'favorites': [_claremont.favoriteId],
          'shuttleStop:${_claremont.id}': 'UC SOUTH',
        });
        final offline = MockClient((_) async => http.Response('', 503));
        final store = CampusStore(
          await SharedPreferences.getInstance(),
          client: offline,
          portal: StudentPortal(client: offline, cookieReader: () async => ''),
          live: LiveData(client: offline, storage: LiveStorage.memory()),
        )..routes = [_claremont];
        addTearDown(store.dispose);
        final clock = _Clock(now);
        await tester.pumpWidget(
          ClockScope(
            clock: clock,
            child: MaterialApp(
              theme: ridgeTheme(Brightness.light),
              home: SavedPage(store: store),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        check();
        // The clock ticks every minute until then.
        await tester.pumpWidget(const SizedBox());
        clock.dispose();
      });

  saved(
    'A saved route names its next bus',
    DateTime.utc(2026, 10, 28, 8, 30),
    () {
      expect(find.text('09:00'), findsOneWidget);
      expect(find.textContaining('today'), findsNothing);
    },
  );

  saved(
    'After the last bus there are no more today',
    DateTime.utc(2026, 10, 28, 10),
    () {
      expect(find.textContaining('No more from'), findsOneWidget);
    },
  );

  saved(
    'A day without buses does not sound as if they had run',
    DateTime.utc(2026, 10, 31, 10),
    () {
      expect(find.textContaining('No times from'), findsOneWidget);
      expect(find.textContaining('No more from'), findsNothing);
    },
  );

  saved(
    'A sheet for other dates says so, and shows no time',
    DateTime.utc(2026, 12, 22, 8, 30),
    () {
      expect(
        find.text('These times are for other dates: 26 October to 20 November'),
        findsOneWidget,
      );
      expect(find.textContaining('No more from'), findsNothing);
      expect(find.text('09:00'), findsNothing);
    },
  );
}
