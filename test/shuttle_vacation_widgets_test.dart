import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/shuttles/place_search.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/shuttles/shuttle_departures.dart';
import 'package:ridge/data/shuttles/shuttle_journeys.dart';
import 'package:ridge/data/shuttles/shuttle_places.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/profile/saved_page.dart';
import 'package:ridge/features/shuttles/departure_board.dart';
import 'package:ridge/features/shuttles/journeys/shuttle_journey_page.dart';
import 'package:ridge/features/shuttles/next_jammie.dart';
import 'package:ridge/features/shuttles/shuttle_components.dart';
import 'package:ridge/features/shuttles/shuttles_page.dart';
import 'package:ridge/features/shuttles/stop_day_page.dart';
import 'package:ridge/features/today/pins/pin_face.dart';
import 'package:ridge/features/today/pins/today_shelf.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'support/shuttle_pdf.dart';
import 'support/shuttle_vacation.dart';
import 'support/spoken.dart';
import 'support/uct_vacation.dart';

/// What the clocks at UCT show.
final _at = DateTime.utc(2026, 12, 23, 9, 30);

void main() {
  late VacationUct uct;
  setUp(() => uct = VacationUct());

  Future<VacationStore> open(
    WidgetTester tester, {
    List<ShuttleRoute>? sheets,
    DateTime? at,
    String stop = 'UC NORTH',
    List<String> favorites = const ['route:0', 'route:uct-1'],
  }) async => (await tester.runAsync(() async {
    final store = await VacationStore.open(
      uct,
      now: () => (at ?? _at).subtract(const Duration(hours: 2)),
      sheets: sheets,
      saved: {
        'favorites': favorites,
        'jammieStops': [stop],
      },
    );
    await store.syncShuttles();
    return store;
  }))!;

  Future<void> show(WidgetTester tester, Widget page, {DateTime? at}) async {
    final clock = (await tester.runAsync(() async => CampusClock()))!
      ..value = at ?? _at;
    await tester.pumpWidget(
      ClockScope(
        clock: clock,
        child: MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: KeyedSubtree(key: UniqueKey(), child: page),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      clock.dispose();
    });
  }

  for (final (name, sheets, id) in [
    ('with a sheet', null, 'route:0'),
    ('without one', const <ShuttleRoute>[], 'route:uct-1'),
  ]) {
    group('Route 1 $name', () {
      testWidgets('shows its next time where it is saved and pinned', (
        tester,
      ) async {
        final store = await open(tester, sheets: sheets);
        await show(tester, SavedPage(store: store));
        expect(find.text('Claremont'), findsOneWidget);
        expect(find.text('09:46'), findsOneWidget);
        final face = PinFaces(store, _at).of(TodayPin(PinKind.route, id));
        expect(face?.fact?.text, 'Next 09:46');
      });

      testWidgets('stays saved and pinned when its PDF is refused', (
        tester,
      ) async {
        uct.files['1'] = pdfFile('q Q');
        final store = await open(tester, sheets: sheets);
        expect(store.isFavorite(id), isTrue);

        final face = PinFaces(store, _at).of(TodayPin(PinKind.route, id));
        expect(face?.title, 'Claremont');
        expect(face?.fact?.text, 'Times in UCT’s PDF');

        await show(tester, SavedPage(store: store));
        expect(find.text('Claremont'), findsOneWidget);
        expect(find.text('Today’s times are in UCT’s PDF'), findsOneWidget);
        expect(find.textContaining(RegExp(r'\d\d:\d\d')), findsNothing);

        // One tap to the route, and one more to the PDF.
        await tester.tap(find.text('Claremont'));
        await tester.pumpAndSettle();
        expect(find.text('The times are in UCT’s PDF'), findsOneWidget);
        expect(find.text('Open the PDF'), findsOneWidget);
        expect(find.textContaining(RegExp(r'^\d\d:\d\d$')), findsNothing);
      });
    });
  }

  group('On 26 December, a Saturday and a public holiday,', () {
    // Only Routes 13 and 14 stop here on a weekend, and their PDF says
    // "Saturday & Sunday" where Route 1 says "Weekend & Public Holiday".
    final at = DateTime.utc(2026, 12, 26, 9);
    const stop = 'KRAMER';
    const unsaid =
        'UCT doesn’t say whether Route 13/14 runs on public holidays.';

    testWidgets('the board leaves open what UCT leaves open', (tester) async {
      final store = await open(tester, at: at, stop: stop);
      final look = jammieLook(store, at);
      expect(look.standing, JammieStanding.none);
      expect(look.unsaid.map((route) => route.number), ['13/14']);
      expect(look.day, DateTime.utc(2026, 12, 27));

      await show(tester, ShuttlesPage(store: store), at: at);
      expect(
        find.text(
          'Today is a public holiday. This is tomorrow’s first. $unsaid',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('lists no times'), findsNothing);
    });

    testWidgets('so do the route, the day and Saved', (tester) async {
      final store = await open(
        tester,
        at: at,
        stop: stop,
        favorites: ['route:6'],
      );
      final loops = store.routes.firstWhere((route) => route.id == '6');
      await show(
        tester,
        TimetablePage(route: loops, store: store),
        at: at,
      );
      expect(find.text('UCT doesn’t say if it runs'), findsOneWidget);
      expect(
        find.textContaining('It doesn’t mention public holidays.'),
        findsOneWidget,
      );
      expect(find.textContaining('No times for this day'), findsNothing);

      await show(
        tester,
        StopDayPage(
          store: store,
          stopId: stop,
          day: DateTime.utc(2026, 12, 26),
          onOpen: (_, _) {},
        ),
        at: at,
      );
      expect(find.text(unsaid), findsOneWidget);

      await show(tester, SavedPage(store: store), at: at);
      expect(find.text('UCT doesn’t say if it runs today'), findsOneWidget);
    });

    testWidgets('and the last bus is the last one UCT lists', (tester) async {
      final evening = DateTime.utc(2026, 12, 26, 20);
      final store = await open(tester, at: evening);
      await show(tester, ShuttlesPage(store: store), at: evening);
      expect(
        find.textContaining('The last bus that UCT lists for today has gone.'),
        findsOneWidget,
      );
    });
  });

  group('The other end of Upper Campus', () {
    /// Route 1 only leaves from the South on a weekday, and Route 5 only ends
    /// there. Route 7 is of another day.
    List<ShuttleRoute> routes({bool north = false}) => [
      for (final (number, days, rows) in [
        (
          '1',
          'Mon - Fri',
          [
            ['UC SOUTH', 'CLAREMONT'],
            ['11:45', '12:05'],
            ['12:45', '13:10'],
          ],
        ),
        (
          '5',
          'Mon - Fri',
          [
            ['TUGWELL', 'UC SOUTH'],
            ['11:20', '11:35'],
          ],
        ),
        (
          '7',
          north ? 'Mon - Fri' : 'Sunday',
          [
            ['UC NORTH', 'CLAREMONT', 'UC NORTH'],
            ['14:00', '14:20', '14:40'],
          ],
        ),
      ])
        ShuttleRoute(
          id: number,
          number: number,
          name: 'Route $number',
          notice: '',
          sourceUrl: 'https://docs.google.com/spreadsheets/d/e/$number/pubhtml',
          checkedAt: _at,
          tabs: [Timetable(label: days, gid: '0', rows: rows)],
        ),
    ];

    JourneyPlace place(String id) => JourneyPlace(
      id: 'stop:$id',
      name: shuttleStopName(id),
      detail: '',
      stopId: id,
    );

    Future<VacationStore> plan(
      WidgetTester tester,
      String from,
      String? to, {
      bool north = false,
    }) async {
      uct.page = '';
      final store = await open(
        tester,
        sheets: routes(north: north),
        stop: from,
      );
      await show(
        tester,
        ShuttleJourneyPage(
          store: store,
          mappedStops: const [],
          initialOriginStop: from,
          initialDestination: to == null ? null : place(to),
          placeSearch: ShuttlePlaceSearch(client: uct.client),
        ),
      );
      return store;
    }

    test('is the only one that Ridge knows about', () {
      expect(shuttleStopsBeside('UC NORTH'), {'UC SOUTH'});
      expect(shuttleStopsBeside('UC SOUTH'), {'UC NORTH'});
      expect(shuttleStopsBeside('TUGWELL'), isEmpty);
      expect(shuttleStopsBeside(null), isEmpty);
    });

    testWidgets('is offered as the start of a trip', (tester) async {
      await plan(tester, 'UC NORTH', 'CLAREMONT');
      expect(find.text('From Upper Campus South at 11:45'), findsOneWidget);
      expect(
        find.text(
          'Route 1, at Claremont by 12:05. Ridge found no bus from Upper '
          'Campus North after 09:30.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(RegExp('No bus found|No more buses')),
        findsNothing,
      );

      await tester.tap(find.text('Change to Upper Campus South'));
      await tester.pumpAndSettle();
      expect(find.text('11:45 → 12:05'), findsOneWidget);
      expect(find.text('From Upper Campus South at 11:45'), findsNothing);
    });

    testWidgets('is offered as the end of a trip', (tester) async {
      await plan(tester, 'TUGWELL', 'UC NORTH');
      expect(find.text('To Upper Campus South at 11:20'), findsOneWidget);
      await tester.tap(find.text('Change to Upper Campus South'));
      await tester.pumpAndSettle();
      expect(find.text('11:20 → 11:35'), findsOneWidget);
    });

    testWidgets('is offered before a destination is chosen', (tester) async {
      await plan(tester, 'UC NORTH', null);
      expect(find.text('From Upper Campus South at 11:45'), findsOneWidget);
      await tester.tap(find.text('Change to Upper Campus South'));
      await tester.pumpAndSettle();
      expect(find.text('Direct from Upper Campus South'), findsOneWidget);
    });

    testWidgets('is not offered where a trip is found, or for itself', (
      tester,
    ) async {
      await plan(tester, 'UC NORTH', 'CLAREMONT', north: true);
      expect(find.text('14:00 → 14:20'), findsOneWidget);
      expect(find.textContaining('Change to'), findsNothing);

      await plan(tester, 'UC NORTH', 'UC SOUTH');
      expect(find.textContaining('Change to'), findsNothing);
      expect(find.text('No bus found after 09:30'), findsOneWidget);
      expect(
        find.text(
          'Ridge looked for direct buses and for trips with one change.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('is one tap away when none leave from here today', (
      tester,
    ) async {
      uct.page = '';
      final store = await open(tester, sheets: routes());
      final look = jammieLook(store, _at);
      expect(look.standing, JammieStanding.none);
      // At 11:35 Route 5 only arrives there.
      expect(look.beside?.stopId, 'UC SOUTH');
      expect(look.beside?.time, '11:45');
      expect(jammieLook(store, DateTime.utc(2026, 12, 23, 13)).beside, null);

      await show(tester, ShuttlesPage(store: store));
      expect(
        find.textContaining(
          'From Upper Campus South the next one leaves at 11:45 today.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Change to Upper Campus South'));
      await tester.pumpAndSettle();
      expect(jammieStop(store), 'UC SOUTH');
      expect(find.text('11:45'), findsWidgets);
      expect(find.textContaining('Change to'), findsNothing);
      expect(jammieLook(store, _at).beside, null);
    });
  });

  group('After the last stop of UCT’s tables', () {
    final noon = DateTime.utc(2026, 12, 24, 12, 5);

    Future<VacationStore> real(
      WidgetTester tester, {
      String stop = 'TUGWELL',
      DateTime? at,
    }) {
      uct.page = vacationPage(const {});
      return open(
        tester,
        sheets: uctVacation,
        stop: stop,
        at: at ?? noon,
        favorites: const [],
      );
    }

    Widget planner(VacationStore store, String from, [String? to]) =>
        ShuttleJourneyPage(
          store: store,
          mappedStops: const [],
          initialOriginStop: from,
          initialDestination: to == null
              ? null
              : JourneyPlace(
                  id: 'stop:$to',
                  name: shuttleStopName(to),
                  detail: '',
                  stopId: to,
                ),
          placeSearch: ShuttlePlaceSearch(client: uct.client),
        );

    /// Below the board is the list of routes, with their names.
    Finder onBoard(String text) => find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is NextBusCover || widget is DepartureRow,
      ),
      matching: find.text(text),
    );

    testWidgets('the board says where a bus goes, never its route’s name', (
      tester,
    ) async {
      final store = await real(tester);
      await show(tester, ShuttlesPage(store: store), at: noon);
      // 12:20 on Route 1 is the next one, and on Route 5 the one after it.
      expect(find.text('To Upper Campus South'), findsOneWidget);
      expect(
        find.text('No arrival time from UCT. It leaves there again at 12:45.'),
        findsWidgets,
      );
      expect(find.text('To Upper Campus North'), findsWidgets);
      expect(find.text('To Forest Hill'), findsOneWidget);
      expect(find.text('via Mowbray'), findsOneWidget);
      expect(onBoard('Claremont'), findsNothing);
      expect(onBoard('Forest Hill via Mowbray'), findsNothing);
    });

    testWidgets('a stop’s day has the trip of two routes under both', (
      tester,
    ) async {
      final store = await real(tester, stop: 'UC NORTH');
      await show(
        tester,
        StopDayPage(
          store: store,
          stopId: 'UC NORTH',
          day: DateTime.utc(2026, 12, 24),
          onOpen: (_, _) {},
        ),
        at: DateTime.utc(2026, 12, 24, 9, 30),
      );
      expect(find.text('09:45'), findsOneWidget);
      expect(find.text('1/5'), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('Routes 1 and 5')), findsWidgets);
      for (final route in ['1 Claremont', '5 Forest Hill via Mowbray']) {
        await tester.ensureVisible(find.text(route));
        await tester.pumpAndSettle();
        await tester.tap(find.text(route));
        await tester.pumpAndSettle();
        expect(find.text('09:45'), findsOneWidget, reason: route);
      }
    });

    testWidgets('the route’s page follows the bus to campus', (tester) async {
      final store = await real(tester);
      await show(
        tester,
        TimetablePage(route: store.routes[1], store: store),
        at: noon,
      );
      expect(find.text('From Tugwell to Upper Campus North'), findsOneWidget);
      expect(find.text('To Forest Hill'), findsOneWidget);
      // At the end of the line, without a time.
      expect(find.text('Upper Campus North'), findsWidgets);
      expect(
        find.text('No arrival time from UCT. It leaves there again at 12:45.'),
        findsOneWidget,
      );
    });

    testWidgets('the planner takes it, and says what is not known', (
      tester,
    ) async {
      final store = await real(tester);
      await show(tester, planner(store, 'TUGWELL', 'UC NORTH'), at: noon);
      expect(
        find.textContaining(RegExp('No bus found|No more buses')),
        findsNothing,
      );
      expect(find.text('6 ways there, the next one first'), findsOneWidget);
      expect(find.text('12:20'), findsOneWidget);
      expect(find.text('Direct · no arrival time'), findsWidgets);
      expect(find.text('Tugwell to Upper Campus North'), findsWidgets);
      await tester.tap(find.text('12:20'));
      await tester.pumpAndSettle();
      expect(find.text('Get off at Upper Campus North'), findsOneWidget);
      expect(
        find.text('No arrival time from UCT. It leaves there again at 12:45.'),
        findsOneWidget,
      );
      // The words say it, so nothing stands in the place of a time.
      expect(find.text('–'), findsNothing);
    });

    testWidgets('and offers it before a destination is chosen', (tester) async {
      final store = await real(tester);
      await show(tester, planner(store, 'TUGWELL'), at: noon);
      final campus = find.ancestor(
        of: find.text('Upper Campus North'),
        matching: find.byType(RidgeRow),
      );
      expect(
        find.descendant(
          of: campus,
          matching: find.text('Leaves 12:20, no arrival time'),
        ),
        findsOneWidget,
      );
      await tester.tap(campus);
      await tester.pumpAndSettle();
      expect(find.text('Direct · no arrival time'), findsWidgets);
    });

    testWidgets('where UCT leaves it open, so does Ridge', (tester) async {
      final sunday = DateTime.utc(2026, 12, 27, 9, 12);
      final store = await real(tester, at: sunday);
      await show(tester, ShuttlesPage(store: store), at: sunday);
      expect(find.text('Route 13/14'), findsOneWidget);
      expect(find.text('UCT gives no times after Tugwell'), findsOneWidget);
      expect(onBoard('Residence loops'), findsNothing);
    });

    testWidgets('each thing to press is one stop for a screen reader', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final store = await real(tester);
      Future<void> phone(Widget page) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = const Size(412, 1600);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const SizedBox());
        await show(tester, page, at: noon);
        await tester.pumpAndSettle();
      }

      await phone(ShuttlesPage(store: store));
      expectApart(
        tester,
        buttons: [
          RegExp(
            r'Route 1\nTo Upper Campus South\n12:20\n[^]*No arrival time from '
            r'UCT\. It leaves there again at 12:45\.',
          ),
          '12:20\nRoute 5\nTo Upper Campus North\n'
              'No arrival time\n15 min',
          '12:50\nRoute 5\nTo Forest Hill\nvia Mowbray\n45 min',
        ],
      );
      await tester.tap(find.text('Tugwell').first);
      await tester.pumpAndSettle();
      expectApart(
        tester,
        headings: ['Your stop'],
        buttons: [RegExp('Tugwell\nRoute 1\n[^]*'), 'Hiddingh\nRoute 10'],
      );

      await phone(TimetablePage(route: store.routes[1], store: store));
      expectApart(
        tester,
        headings: ['Afternoon'],
        buttons: ['12:20, next bus, in 15 minutes', '13:25', '14:05'],
      );

      await phone(planner(store, 'TUGWELL', 'UC NORTH'));
      expectApart(tester, buttons: ['From\nTugwell', 'To\nUpper Campus North']);
      expectApart(
        tester,
        text: ['6 ways there, the next one first'],
        buttons: [
          RegExp(
            r'12:20\n15 min\nDirect · no arrival time\nTugwell to Upper '
            r'Campus North\n[^]*',
          ),
          RegExp(r'13:00\nDirect · no arrival time\n[^]*'),
        ],
      );
      await tester.tap(find.text('12:20'));
      await tester.pumpAndSettle();
      expectApart(
        tester,
        text: [
          '6 ways there, the next one first',
          '12:20\nBoard at Tugwell\nRoute 5, Forest Hill via Mowbray',
          'Get off at Upper Campus North\n'
              'No arrival time from UCT. It leaves there again at 12:45.',
          'Not checked with UCT yet · Monday – Friday',
        ],
        buttons: ['Route 5 timetable', 'Copy trip'],
      );
      await tester.tap(find.text('Tugwell').first);
      await tester.pumpAndSettle();
      expectApart(
        tester,
        buttons: ['Claremont\nJammie stop', 'Forest Hill\nJammie stop'],
      );
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });

    test('after its last round a bus is not one that leaves', () async {
      final store = await VacationStore.open(
        uct..page = '',
        now: () => DateTime.utc(2026, 12, 24, 15, 45),
        sheets: uctVacation,
        saved: {
          'jammieStops': ['TUGWELL'],
        },
      );
      addTearDown(store.dispose);
      final evening = DateTime.utc(2026, 12, 24, 17, 45);
      final look = jammieLook(store, evening);
      // Route 5 ends here at 18:00.
      expect(look.standing, JammieStanding.gone);
      expect(look.beside, isNull);
      expect(jammieLook(store, noon).trips.first.destination, isNotNull);
    });
  });

  testWidgets('removing a saved route is a button of its own', (tester) async {
    final store = await open(tester);
    await show(tester, SavedPage(store: store));
    final remove = find.bySemanticsLabel('Remove Claremont');
    expect(tester.getSize(remove).width, lessThan(60));
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(store.isFavorite('route:0'), isFalse);
  });
}
