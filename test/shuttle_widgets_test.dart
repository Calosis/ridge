import 'dart:async';
import 'dart:convert';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/shuttles/departure_board.dart';
import 'package:ridge/features/shuttles/jammie_maps_page.dart';
import 'package:ridge/features/shuttles/journeys/shuttle_journey_page.dart';
import 'package:ridge/features/shuttles/next_jammie.dart';
import 'package:ridge/features/shuttles/shuttle_components.dart';
import 'package:ridge/features/shuttles/shuttles_page.dart';
import 'package:ridge/features/shuttles/timetables/timetable_departures.dart';
import 'package:ridge/features/shuttles/timetables/timetable_trip.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/ridge_select.dart';
import 'package:ridge/ui/ridge_viewer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shuttle_departures_test.dart' show fixture;

import 'support/campus_snapshots.dart';

/// UCT's shuttle page, made up: be there ten minutes early.
const shuttleNotes = '''
<html><body><p><strong>Please note:</strong></p><ul>
<li>The timetables below remain valid till <strong>4 December 2026</strong>.</li>
<li>All shuttles after 21:00 on weekdays leave from the example gate next to the sample hall.</li>
<li>Claremont<ul>
<li>Evening shuttles on this route stop at the example gate, on request only, and passengers signal the driver to board.</li>
<li>The sample corner is not a scheduled stop.</li>
</ul></li>
<li>Show your sample card before boarding the shuttle.</li>
<li>Be at the boarding point at least 5–10 minutes before departure time.</li>
</ul></body></html>''';

/// A portal that says how the student is signed in. Nobody is, by default.
class _Portal extends StudentPortal {
  _Portal(this._session, {required super.cookieReader, required super.client});

  final StudentSession? _session;

  @override
  StudentSession get session => _session ?? super.session;
}

class ShuttleTestStore extends CampusStore {
  /// [notes] is what UCT's shuttle page says. Null when it does not answer.
  ShuttleTestStore(
    super.preferences, {
    String? notes = shuttleNotes,
    DateTime? notesReadAt,
    StudentSession? session,
  }) : super(
         client: MockClient((_) async => http.Response('', 503)),
         now: () => notesReadAt ?? DateTime.utc(2026, 11, 16, 12),
         live: LiveData(
           client: MockClient(
             (_) async => notes == null
                 ? http.Response('', 503)
                 : http.Response.bytes(
                     utf8.encode(notes),
                     200,
                     headers: {'content-type': 'text/html; charset=utf-8'},
                   ),
           ),
           storage: LiveStorage.memory(),
           now: () => notesReadAt ?? DateTime.utc(2026, 11, 16, 12),
         ),
         portal: _Portal(
           session,
           cookieReader: () async => '',
           client: MockClient((_) async => http.Response('{}', 503)),
         ),
       );

  int refreshes = 0;
  bool fail = false;
  Completer<void>? pendingRefresh;

  void publishRoutes(List<ShuttleRoute> updated) {
    routes = updated;
    notifyListeners();
  }

  @override
  Future<void> refreshShuttleCatalogue() async {}

  @override
  Future<void> syncShuttles({bool force = false}) async {
    refreshes++;
    await pendingRefresh?.future;
    // The real one goes on past a route that fails and keeps the reason.
    trouble = fail ? const FormatException('Offline') : null;
  }

  Object? trouble;

  @override
  Object? get shuttleTrouble => trouble;

  @override
  Future<ShuttleRoute> refreshRoute(
    ShuttleRoute route, {
    bool discoverTabs = false,
    bool asked = false,
  }) async {
    refreshes++;
    await pendingRefresh?.future;
    if (fail) throw const FormatException('Offline');

    return route;
  }
}

/// "06:39", so many minutes after midnight.
String _clock(int minutes) => [
  minutes ~/ 60,
  minutes % 60,
].map((part) => '$part'.padLeft(2, '0')).join(':');

/// Scrolls [finder] to the middle, clear of a page's pinned header.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
  await tester.pumpAndSettle();
}

Future<({ShuttleTestStore store, CampusClock clock})> openBoard(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
  bool overview = false,
  bool bundledRoutes = false,
  DateTime? now,
  String notice = '',
  List<ShuttleRoute>? routes,
  Map<String, Object> saved = const {},
  String? initialStop,
  String? notes = shuttleNotes,
  DateTime? notesReadAt,
  bool still = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({
    'shuttleStop:test': 'TUGWELL',
    if (bundledRoutes) ...{
      'shuttleStop:0': 'UC SOUTH',
      'shuttleStop:1': 'KRAMER',
    },
    ...saved,
  });
  final store = ShuttleTestStore(
    await SharedPreferences.getInstance(),
    notes: notes,
    notesReadAt: notesReadAt,
  );
  await tester.runAsync(store.load);
  if (!bundledRoutes) store.routes = routes ?? [fixture(notice: notice)];
  final clock = (await tester.runAsync(() async => CampusClock()))!
    ..value = now ?? DateTime.utc(2026, 11, 16, 18, 30);
  await tester.pumpWidget(
    ClockScope(
      clock: clock,
      child: MaterialApp(
        theme: ridgeTheme(Brightness.light),
        darkTheme: ridgeTheme(Brightness.dark),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: still,
          ),
          child: child!,
        ),
        home: overview
            ? ShuttlesPage(store: store, initialStop: initialStop)
            : TimetablePage(route: store.routes.first, store: store),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    clock.dispose();
    store.dispose();
  });
  return (store: store, clock: clock);
}

void main() {
  useCampusSnapshots();
  String? copiedTrip;
  setUp(() {
    copiedTrip = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedTrip = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
  });
  for (final overview in [true, false]) {
    testWidgets(
      '${overview ? 'route list' : 'departure board'} uses the mountain for button and pull refresh',
      (tester) async {
        final state = await openBoard(tester, overview: overview);
        state.store.pendingRefresh = Completer<void>();
        final before = state.store.refreshes;
        await tester.tap(find.byTooltip('Refresh timetable'));
        await tester.pump();
        expect(find.byType(RidgeLoader), findsOneWidget);
        expect(find.text('Refreshing Jammie'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(state.store.refreshes, before + 1);
        state.store.pendingRefresh!.complete();
        await tester.pumpAndSettle();
        expect(find.byType(RidgeLoader), findsNothing);

        state.store.pendingRefresh = Completer<void>();
        await tester.drag(
          find.byType(CustomScrollView).first,
          const Offset(0, 250),
        );
        await tester.pump();
        expect(state.store.refreshes, before + 2);
        expect(find.byType(RidgeLoader), findsOneWidget);
        expect(find.text('Refreshing Jammie'), findsOneWidget);
        state.store.pendingRefresh!.complete();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.byType(RidgeLoader), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Jammie opens the place-based journey planner', (tester) async {
    await openBoard(tester, overview: true);
    await tester.tap(find.text('Where do you want to go?'));
    await tester.pumpAndSettle();
    expect(find.byType(ShuttleJourneyPage), findsOneWidget);
    // The field promised a search, so it is already open.
    expect(find.text('Where to?'), findsOneWidget);
    expect(find.byKey(const ValueKey('journey-origin')), findsOneWidget);
    expect(find.byKey(const ValueKey('journey-destination')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'shows next bus across route patterns and retains stop on refresh',
    (tester) async {
      final state = await openBoard(tester);
      expect(find.text('19:20'), findsWidgets);
      expect(find.text('50 min'), findsOneWidget);
      expect(find.text('Be at the stop by 19:10'), findsOneWidget);
      expect(find.text('06:50'), findsNothing);
      await tester.tap(find.byType(RidgeSelect<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Roscommon House').last);
      await tester.pumpAndSettle();
      expect(state.store.boardingStop('test'), 'ROSCOMMON HOUSE');
      expect(find.text('18:55'), findsWidgets);
      final refreshes = state.store.refreshes;
      await tester.tap(find.byTooltip('Refresh timetable'));
      await tester.pumpAndSettle();
      expect(state.store.refreshes, refreshes + 1);
      expect(find.text('From Roscommon House'), findsOneWidget);
    },
  );

  testWidgets('failed refresh leaves departure board readable with retry', (
    tester,
  ) async {
    final state = await openBoard(tester);
    state.store.fail = true;
    await tester.tap(find.byTooltip('Refresh timetable'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not updated.'), findsOneWidget);
    expect(find.text('19:20'), findsWidgets);
    state.store.fail = false;
    final refreshes = state.store.refreshes;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle(const Duration(seconds: 10));
    expect(state.store.refreshes, refreshes + 1);
    expect(find.textContaining('Not updated.'), findsNothing);
    expect(find.text('19:20'), findsWidgets);
  });

  testWidgets('the Jammie page answers when it was asked in vain', (
    tester,
  ) async {
    final state = await openBoard(tester, overview: true);
    state.store.fail = true;
    await tester.tap(find.byTooltip('Refresh timetable'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not updated.'), findsOneWidget);
    state.store.fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle(const Duration(seconds: 10));
    expect(find.textContaining('Not updated.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final overview in [true, false]) {
    testWidgets(
      'a routine check of the ${overview ? 'route list' : 'departure board'} '
      'that fails says nothing',
      (tester) async {
        final state = await openBoard(tester, overview: overview);
        state.store.fail = true;
        final before = state.store.refreshes;
        await tester.pump(const Duration(minutes: 5));
        await tester.pumpAndSettle();
        expect(state.store.refreshes, greaterThan(before));
        expect(find.textContaining('Not updated.'), findsNothing);
      },
    );
  }

  testWidgets(
    'an open board refreshes automatically and pauses in the background',
    (tester) async {
      final state = await openBoard(tester);
      final before = state.store.refreshes;
      await tester.pump(const Duration(minutes: 5));
      await tester.pumpAndSettle();
      expect(state.store.refreshes, before + 1);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(const Duration(minutes: 5));
      await tester.pumpAndSettle();
      expect(state.store.refreshes, before + 1);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(state.store.refreshes, before + 2);
    },
  );

  testWidgets(
    'expired service period suppresses a next-bus promise after refresh',
    (tester) async {
      await openBoard(
        tester,
        notice: '26 OCTOBER - 20 NOVEMBER 2026',
        now: DateTime.utc(2026, 11, 23, 18, 30),
      );
      expect(find.text('These times are for other dates'), findsOneWidget);
      expect(find.byType(JammieWaitTile), findsNothing);
      expect(find.textContaining('Be at the stop'), findsNothing);
      expect(find.textContaining('They’re for'), findsOneWidget);
    },
  );

  group('a sheet that ended before UCT’s page says its timetables do', () {
    const notices = [
      'VACATION TIMETABLE:14 - 20 DECEMBER 2026',
      'NO ACCESS WITHOUT UCT STUDENT/STAFF CARD',
      'ROUTE PATTERN CHANGE: 09:45AM AND 10:45AM TRIPS FROM NORTH STOP '
          'OPERATE VIA CLAREMONT TO MOWBRAY-FOREST HILL',
    ];
    const notes = '''
<html><body><p><strong>Please note:</strong></p><ul>
<li>The timetables below remain valid till 10 January 2027.</li>
<li>Show your card before boarding the shuttle.</li></ul>
<h4>Route 1: Claremont (21 Dec 2026 – 10 Jan 2027)</h4>
<a href="https://uct.ac.za/media/2">Route timetable</a></body></html>''';
    final now = DateTime.utc(2026, 12, 22, 9);
    // The dates stand in the notice, or only in the sheet.
    ShuttleRoute ended({required bool inNotice}) {
      final route = fixture(notice: inNotice ? notices.join('\n') : '');
      return ShuttleRoute(
        id: route.id,
        number: route.number,
        name: route.name,
        notice: route.notice,
        sourceUrl: route.sourceUrl,
        checkedAt: route.checkedAt,
        tabs: [
          for (final table in route.tabs)
            Timetable(
              label: table.label,
              gid: table.gid,
              rows: [
                for (final notice in notices) [notice, '', ''],
                ...table.rows,
              ],
            ),
        ],
      );
    }

    test('is read with its dates', () {
      final period = ShuttleServicePeriod.parse(notices.first)!;
      expect(period.start, DateTime.utc(2026, 12, 14));
      expect(period.end, DateTime.utc(2026, 12, 20));
      expect(ShuttleServicePeriod.parse(notices[1]), isNull);
      expect(ShuttleServicePeriod.parse(notices[2]), isNull);
      for (final inNotice in [true, false]) {
        final route = ended(inNotice: inNotice);
        expect(jammieRunsInPeriod(route, DateTime.utc(2026, 12, 20)), isTrue);
        expect(jammieRunsInPeriod(route, now), isFalse);
      }
    });

    for (final inNotice in [true, false]) {
      testWidgets('leads to the PDF that has them, dates in the '
          '${inNotice ? 'notice' : 'sheet'}', (tester) async {
        await openBoard(
          tester,
          routes: [ended(inNotice: inNotice)],
          now: now,
          notes: notes,
          notesReadAt: DateTime.utc(2026, 12, 22, 7),
        );
        expect(find.text('The times are in UCT’s PDF'), findsOneWidget);
        // The old ones would only be in the way.
        expect(find.byType(JammieWaitTile), findsNothing);
        expect(find.byType(DayTimes), findsNothing);

        await tester.tap(find.text('Open the PDF'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<RidgeViewer>(find.byType(RidgeViewer)).title,
          contains('Route 1'),
        );
      });
    }

    testWidgets('is no next bus on the board, which leads to the current one', (
      tester,
    ) async {
      await openBoard(
        tester,
        overview: true,
        routes: [ended(inNotice: true)],
        now: now,
        notes: notes,
        notesReadAt: DateTime.utc(2026, 12, 22, 7),
        saved: {
          'jammieStops': ['UC SOUTH'],
        },
      );
      expect(find.byType(NextBusCover), findsNothing);
      expect(find.text('Today’s times are in UCT’s PDF'), findsOneWidget);
      expect(find.text('Open the times for Route 1'), findsOneWidget);
      expect(find.text('Its times are in UCT’s PDF'), findsOneWidget);
      expect(find.text('Route 1: Claremont'), findsWidgets);
    });
  });

  group('Route maps', () {
    final page = shuttleNotes.replaceFirst('</ul></body>', '''
</ul><a href="https://uct.ac.za/all.jpg">All route maps</a>
<h4>Route 1: Claremont (21 Dec 2026 – 10 Jan 2027)</h4>
<a href="https://uct.ac.za/media/1">Route map</a></body>''');

    Future<void> opens(WidgetTester tester, String row, String title) async {
      await reveal(tester, find.text(row));
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
      expect(tester.widget<RidgeViewer>(find.byType(RidgeViewer)).title, title);
    }

    testWidgets('a route opens its own', (tester) async {
      await openBoard(tester, notes: page);
      await opens(tester, 'Route map', 'Map of Route 1: Claremont');
    });

    testWidgets('all are one tap from the board', (tester) async {
      await openBoard(tester, notes: page, overview: true);
      await reveal(tester, find.text('Route maps'));
      await tester.tap(find.text('Route maps'));
      await tester.pumpAndSettle();
      expect(find.byType(JammieMapsPage), findsOneWidget);
      await opens(tester, 'All routes', 'Map of all routes');
    });

    testWidgets('say why when UCT does not answer', (tester) async {
      await openBoard(tester, notes: null);
      await reveal(tester, find.text('Route maps'));
      await tester.tap(find.text('Route maps'));
      await tester.pumpAndSettle();
      expect(find.text('Couldn’t load route maps'), findsOneWidget);
      expect(find.text('Open the official page'), findsOneWidget);
    });
  });

  testWidgets(
    'no weekend trips from a weekday stop and manual timetable remains accessible',
    (tester) async {
      await openBoard(tester, now: DateTime.utc(2026, 11, 15, 9));
      expect(find.text('No times from this stop'), findsOneWidget);
      expect(find.byType(JammieWaitTile), findsNothing);
      await reveal(tester, find.text('Timetable for this day'));
      await tester.tap(find.text('Timetable for this day'));
      await tester.pumpAndSettle();
      // On the page, and as the first choice in the sheet over it.
      expect(find.text('Automatic'), findsNWidgets(2));
      await tester.tap(find.text('Mon - Fri').last);
      await tester.pumpAndSettle();
      expect(find.text('No times from this stop'), findsNothing);
      expect(
        find.textContaining('Check that it’s right for this day.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'route search includes later route patterns and saved filter works',
    (tester) async {
      final state = await openBoard(tester, overview: true);
      final row = find.widgetWithText(JammieRouteRow, 'Claremont');
      await reveal(tester, find.byTooltip('Search routes and stops'));
      await tester.tap(find.byTooltip('Search routes and stops'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Muizenberg');
      await tester.pumpAndSettle();
      expect(find.text('No routes found'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Roscommon');
      await tester.pumpAndSettle();
      expect(row, findsOneWidget);
      await tester.tap(find.byTooltip('Close search'));
      await tester.pumpAndSettle();
      await reveal(tester, row);
      await tester.longPress(row);
      await tester.pumpAndSettle();
      expect(state.store.isFavorite('route:test'), isTrue);
      expect(find.text('Saved routes'), findsOneWidget);
      expect(row, findsOneWidget);
    },
  );

  testWidgets('a route is saved from its own page too', (tester) async {
    final state = await openBoard(tester);
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(state.store.isFavorite('route:test'), isTrue);
    await tester.tap(find.byTooltip('Remove from saved'));
    await tester.pumpAndSettle();
    expect(state.store.isFavorite('route:test'), isFalse);
  });

  testWidgets('date planning uses the selected service day', (tester) async {
    await openBoard(tester);
    await reveal(tester, find.text('Pick a date'));
    await tester.tap(find.text('Pick a date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('21').last);
    await tester.pump();
    await tester.tap(find.text('Set date'));
    await tester.pumpAndSettle();
    expect(find.text('No times from this stop'), findsOneWidget);
    expect(find.text('Sat 21 Nov'), findsOneWidget);
    await reveal(tester, find.text('Today'));
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('50 min'), findsOneWidget);
  });

  testWidgets('route results stay stable as timetables arrive mid-refresh', (
    tester,
  ) async {
    final state = await openBoard(tester, overview: true);
    state.store.pendingRefresh = Completer<void>();
    await tester.tap(find.byTooltip('Refresh timetable'));
    await tester.pump();
    final title = find.descendant(
      of: find.byType(JammieRouteRow),
      matching: find.text('Claremont'),
    );
    final original = tester.widget(title);
    final route = state.store.routes.single;
    state.store.publishRoutes([
      ShuttleRoute(
        id: route.id,
        number: route.number,
        name: 'Claremont via Campus',
        notice: route.notice,
        sourceUrl: route.sourceUrl,
        tabs: route.tabs,
      ),
    ]);
    await tester.pump();
    expect(tester.widget(title), same(original));
    state.store.pendingRefresh!.complete();
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(JammieRouteRow),
        matching: find.text('Claremont via Campus'),
      ),
      findsOneWidget,
    );
  });

  for (final (name, size, scale, dark) in [
    ('overview', const Size(390, 844), 1.0, false),
    ('overview-narrow-night', const Size(320, 740), 1.5, true),
  ]) {
    testWidgets('$name keeps the route list usable during refresh', (
      tester,
    ) async {
      final state = await openBoard(
        tester,
        overview: true,
        bundledRoutes: true,
        size: size,
        scale: scale,
        dark: dark,
      );
      expect(find.text('Overnight library').hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
      state.store.pendingRefresh = Completer<void>();
      await tester.tap(find.byTooltip('Refresh timetable'));
      await tester.pump();
      expect(find.text('Refreshing Jammie'), findsOneWidget);
      // Asked for, so it shows. The rows stay where they are.
      expect(
        find.byKey(const ValueKey('ridge-refresh-indicator')),
        findsOneWidget,
      );
      final lastRoute = find.text('Overnight library');
      await tester.scrollUntilVisible(
        lastRoute.hitTestable(),
        220,
        scrollable: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      );
      await tester.pumpAndSettle();
      expect(lastRoute.hitTestable(), findsOneWidget);
      state.store.pendingRefresh!.complete();
      await tester.pump();
      expect(lastRoute.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (name, size, scale, dark) in [
    ('narrow', const Size(320, 740), 1.5, false),
    ('night', const Size(390, 844), 1.0, true),
    ('tablet', const Size(1024, 900), 1.5, false),
  ]) {
    testWidgets('$name departure board remains usable', (tester) async {
      await openBoard(tester, size: size, scale: scale, dark: dark);
      expect(tester.takeException(), isNull);
      await reveal(tester, find.text('Copy trip'));
      await tester.tap(find.text('Copy trip'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(copiedTrip, contains('19:20\n'));
      expect(find.text('Trip copied'), findsOneWidget);
      await reveal(tester, find.text('Full timetable').first);
      await tester.tap(find.text('Full timetable').first);
      await tester.pumpAndSettle();
      expect(find.byType(FullTablePage), findsOneWidget);
      expect(find.text('Upper Campus South'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a routine check does not cover the page', (tester) async {
    final state = await openBoard(tester, overview: true);
    state.store.pendingRefresh = Completer<void>();
    final before = state.store.refreshes;
    await tester.pump(const Duration(minutes: 5));
    await tester.pump();
    expect(state.store.refreshes, before + 1);
    expect(find.textContaining('Checking for changes'), findsOneWidget);
    expect(find.byKey(const ValueKey('ridge-refresh-indicator')), findsNothing);
    state.store.pendingRefresh!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('evening buses on a longer route stay with the others', (
    tester,
  ) async {
    await openBoard(
      tester,
      now: DateTime.utc(2026, 11, 16, 16, 34),
      routes: [
        ShuttleRoute(
          id: 'evening',
          number: '1',
          name: 'Claremont',
          notice: '',
          sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
          tabs: [
            Timetable(
              label: 'Mon - Fri',
              gid: '0',
              rows: const [
                ['UC SOUTH', 'KRAMER', 'CLAREMONT'],
                ['16:50', '16:56', '17:16'],
                ['EVENING ROUTE', '', ''],
                ['UC NORTH', 'KRAMER', 'CLAREMONT', 'OBZ SQUARE'],
                ['19:00', '19:07', '19:27', '19:41'],
                ['22:15', '22:22', '22:42', '22:56'],
              ],
            ),
          ],
        ),
      ],
      saved: {
        'jammieStops': ['KRAMER'],
      },
    );
    expect(
      find.bySemanticsLabel('16:56, next bus, in 22 minutes'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('19:07'), findsOneWidget);
    expect(find.bySemanticsLabel('22:22'), findsOneWidget);
  });

  testWidgets('a time goes above its stop where large text needs the room', (
    tester,
  ) async {
    Future<void> line(double scale) => tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 320,
              child: Builder(
                builder: (context) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TransitLine(
                      paint: jammiePaint(context, '1'),
                      stops: const [
                        LineStop(name: 'Kramer', time: '09:36', mark: true),
                        LineStop(name: 'Roscommon House', time: '09:49'),
                        LineStop(name: 'Campus', note: 'No time', end: true),
                      ],
                    ),
                    const TransitGap(child: Text('Walk')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Rect at(String text) => tester.getRect(find.text(text));

    await line(1);
    expect(at('09:49').right, lessThan(at('Roscommon House').left));
    expect(at('09:49').center.dy, closeTo(at('Roscommon House').center.dy, 1));
    expect(at('Walk').left, at('Roscommon House').left);

    await line(1.5);
    expect(at('09:49').bottom, lessThanOrEqualTo(at('Roscommon House').top));
    expect(at('09:49').left, at('Roscommon House').left);
    // What stands between two buses keeps to the same line.
    expect(at('Walk').left, at('Roscommon House').left);
    // No word is broken in two.
    final name = tester.renderObject<RenderBox>(find.text('Roscommon House'));
    expect(
      name.getMinIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(name.size.width),
    );
    expect(find.text('–'), findsNothing);
  });

  group('The times of a day', () {
    /// Every ten minutes from Kramer until 18:09, and none after that.
    final often = ShuttleRoute(
      id: 'often',
      number: '2',
      name: 'Bremner and Kramer',
      notice: '',
      sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
      tabs: [
        Timetable(
          label: 'Mon - Fri',
          gid: '0',
          rows: [
            ['TUGWELL', 'KRAMER', 'UC SOUTH'],
            for (var at = 6 * 60 + 30; at <= 18 * 60; at += 10)
              [
                for (final after in const [0, 9, 16]) _clock(at + after),
              ],
          ],
        ),
      ],
    );
    const kramer = {
      'jammieStops': ['KRAMER'],
    };

    /// The time on the card, not the one in the header or in the trip.
    Finder time(String label) => find.bySemanticsLabel(label);
    Finder stops(String time) =>
        find.descendant(of: find.byType(TripStops), matching: find.text(time));

    testWidgets('are whole, and the next bus says so', (tester) async {
      await openBoard(
        tester,
        routes: [often],
        saved: kramer,
        now: DateTime.utc(2026, 11, 16, 9, 13),
      );
      expect(find.text('Next'), findsOneWidget);
      expect(time('09:19, next bus, in 6 minutes'), findsOneWidget);
      expect(find.text('Arrives 09:26 by UCT’s timetable'), findsOneWidget);
      expect(find.textContaining('Last bus 18:09'), findsOneWidget);
      // Its stops are open right away.
      expect(stops('09:26'), findsOneWidget);
      expect(find.text('Your stop, in 6 min'), findsOneWidget);
      // What has gone folds away, and comes back quietly.
      expect(find.text('09:09'), findsNothing);
      await tester.tap(find.text('Earlier times'));
      await tester.pumpAndSettle();
      expect(time('09:09, earlier today'), findsOneWidget);
      await tester.tap(find.text('Hide earlier times'));
      await tester.pumpAndSettle();
      expect(find.text('09:09'), findsNothing);
    });

    for (final still in [true, false]) {
      testWidgets(
        'a touched one opens under the finger${still ? ' without motion' : ''}',
        (tester) async {
          await openBoard(
            tester,
            routes: [often],
            saved: kramer,
            now: DateTime.utc(2026, 11, 16, 9, 13),
            still: still,
          );
          await reveal(tester, time('13:29'));
          final before = tester.getTopLeft(time('13:29'));
          await tester.tap(time('13:29'));
          // The trip above it closes meanwhile, and the time doesn't move.
          for (var frame = 0; frame < 8; frame++) {
            await tester.pump(const Duration(milliseconds: 50));
            expect(
              tester.getTopLeft(time('13:29')).dy,
              moreOrLessEquals(before.dy, epsilon: .5),
              reason: 'frame $frame',
            );
          }
          await tester.pumpAndSettle();
          expect(tester.getTopLeft(time('13:29')).dy, closeTo(before.dy, .5));
          expect(find.byType(TripStops), findsOneWidget);
          expect(stops('13:36'), findsOneWidget);
          expect(stops('13:29'), findsOneWidget);
          expect(find.text('Your stop, in 4 hr 16 min'), findsOneWidget);
          // The next one still says that it is.
          expect(find.text('Next'), findsOneWidget);
          // All of the open trip is in view.
          expect(
            tester.getBottomLeft(find.byType(TripStops)).dy,
            lessThanOrEqualTo(844),
          );
        },
      );
    }

    testWidgets('the last row opens in view', (tester) async {
      await openBoard(
        tester,
        routes: [often],
        saved: kramer,
        now: DateTime.utc(2026, 11, 16, 9, 13),
        still: false,
      );
      final last = time('18:09');
      await Scrollable.ensureVisible(tester.element(last), alignment: 1);
      await tester.pumpAndSettle();
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.byType(TripStops)).dy,
        lessThanOrEqualTo(844),
      );
      expect(tester.getTopLeft(last).dy, greaterThan(100));
    });

    testWidgets('show the stops before the student’s own when asked', (
      tester,
    ) async {
      await openBoard(
        tester,
        routes: [often],
        saved: kramer,
        now: DateTime.utc(2026, 11, 16, 9, 13),
      );
      expect(stops('09:10'), findsNothing);
      await reveal(tester, find.text('All stops'));
      await tester.tap(find.text('All stops'));
      await tester.pumpAndSettle();
      expect(stops('09:10'), findsOneWidget);
      await tester.tap(find.text('Tugwell'));
      await tester.pumpAndSettle();
      // Now that is the stop, at the time of the same bus.
      expect(find.text('From Tugwell'), findsOneWidget);
      expect(find.text('09:10'), findsNothing);
    });

    testWidgets('after the last bus say when the next one is', (tester) async {
      await openBoard(
        tester,
        routes: [often],
        saved: kramer,
        now: DateTime.utc(2026, 11, 16, 20),
      );
      expect(find.text('Today’s last bus has gone'), findsOneWidget);
      expect(
        find.text('It was at 18:09.\nTomorrow’s first is at 06:39.'),
        findsOneWidget,
      );
      expect(find.text('Next'), findsNothing);
      expect(find.byType(TripStops), findsNothing);
      // Today's are there without another touch, but none can be chosen.
      expect(time('18:09, earlier today'), findsOneWidget);
      expect(find.text('Earlier times'), findsNothing);

      await tester.tap(find.text('See tomorrow'));
      await tester.pumpAndSettle();
      // The first one is open, and nothing says that it comes next.
      expect(find.text('Next'), findsNothing);
      expect(stops('06:46'), findsOneWidget);
      expect(find.text('Your stop'), findsOneWidget);
      expect(find.textContaining('Last bus 18:09'), findsOneWidget);
    });

    testWidgets('go on to the next bus when one has left', (tester) async {
      final state = await openBoard(
        tester,
        routes: [often],
        saved: kramer,
        now: DateTime.utc(2026, 11, 16, 9, 19),
      );
      expect(time('09:19, next bus, due now'), findsOneWidget);
      expect(find.text('Your stop, due now'), findsOneWidget);
      state.clock.value = DateTime.utc(2026, 11, 16, 9, 20);
      await tester.pumpAndSettle();
      expect(time('09:29, next bus, in 9 minutes'), findsOneWidget);
      expect(stops('09:36'), findsOneWidget);
      expect(find.text('09:19'), findsNothing);
    });

    testWidgets('on a Friday evening don’t promise a Saturday', (tester) async {
      await openBoard(
        tester,
        routes: [often],
        saved: kramer,
        now: DateTime.utc(2026, 11, 20, 20),
      );
      expect(find.text('It was at 18:09.'), findsOneWidget);
    });

    testWidgets('of other dates are no next bus and no last one', (
      tester,
    ) async {
      await openBoard(
        tester,
        routes: [
          ShuttleRoute(
            id: 'ended',
            number: '2',
            name: 'Bremner and Kramer',
            notice: 'VACATION TIMETABLE: 2 - 8 NOVEMBER 2026',
            sourceUrl: often.sourceUrl,
            tabs: often.tabs,
          ),
        ],
        saved: kramer,
        notes: null,
        now: DateTime.utc(2026, 11, 16, 9, 13),
      );
      expect(find.text('These times are for other dates'), findsOneWidget);
      expect(find.text('Next'), findsNothing);
      expect(find.byType(JammieWaitTile), findsNothing);
      expect(find.byType(TripStops), findsNothing);
      expect(find.textContaining('Last bus'), findsNothing);
    });

    testWidgets('a trip that was tapped elsewhere is in view', (tester) async {
      final state = await openBoard(
        tester,
        routes: [often],
        saved: kramer,
        now: DateTime.utc(2026, 11, 16, 9, 13),
      );
      final clock = state.clock;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ClockScope(
          clock: clock,
          child: MaterialApp(
            theme: ridgeTheme(Brightness.light),
            home: TimetablePage(
              route: often,
              store: state.store,
              at: DateTime.utc(2026, 11, 16, 17, 49),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(stops('17:56'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.byType(TripStops)).dy,
        lessThanOrEqualTo(844),
      );
    });
  });

  final vertical = find.byWidgetPredicate(
    (widget) =>
        widget is Scrollable && widget.axisDirection == AxisDirection.down,
  );

  testWidgets('shows UCT’s notes for passengers with their source', (
    tester,
  ) async {
    await openBoard(tester, overview: true);
    expect(find.text('Be at the stop by 19:10'), findsOneWidget);
    final evening = find.text(
      'All shuttles after 21:00 on weekdays leave from the example gate next '
      'to the sample hall.',
    );
    await tester.scrollUntilVisible(evening, 200, scrollable: vertical.first);
    expect(evening, findsOneWidget, reason: 'where to board needs no tap');
    final before = find.text('Before you board');
    await tester.ensureVisible(before);
    await tester.pumpAndSettle();
    await tester.tap(before);
    await tester.pumpAndSettle();
    expect(
      find.text('Show your sample card before boarding the shuttle.'),
      findsOneWidget,
    );
    expect(find.textContaining('The sample corner'), findsOneWidget);
    expect(find.textContaining('UCT Shuttle, updated'), findsOneWidget);
  });

  testWidgets('a route shows only what UCT says about it', (tester) async {
    await openBoard(tester);
    final own = find.text('The sample corner is not a scheduled stop.');
    await tester.scrollUntilVisible(own, 200, scrollable: vertical.first);
    expect(own, findsOneWidget);
    expect(find.textContaining('sample card'), findsNothing);
  });

  testWidgets('without UCT’s page nothing is claimed in its place', (
    tester,
  ) async {
    await openBoard(tester, overview: true, notes: null);
    expect(find.text('Leaves in 50 min by the timetable'), findsOneWidget);
    expect(find.textContaining('Be at the stop'), findsNothing);
    final official = find.text('Open the official page');
    await tester.scrollUntilVisible(official, 200, scrollable: vertical.first);
    expect(official, findsOneWidget);
    expect(find.textContaining(RegExp('student or staff card')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without an account there is what UCT publishes for all', (
    tester,
  ) async {
    Future<void> show(StudentSession session, String? notes) async {
      await tester.pumpWidget(const SizedBox());
      SharedPreferences.setMockInitialValues({});
      final store = ShuttleTestStore(
        await SharedPreferences.getInstance(),
        notes: notes,
        session: session,
      )..routes = [];
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: ShuttlesPage(store: store),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();
    }

    const sheets =
        '$shuttleNotes<h4>Route 1: Sample (21 Dec 2026 – 10 Jan 2027)</h4>'
        '<a href="https://uct.ac.za/media/1">Route timetable</a>';
    for (final (session, ended) in [
      (StudentSession.visitor, false),
      (StudentSession.ended, true),
    ]) {
      await show(session, sheets);
      expect(
        find.text(ended ? 'Sign in again' : 'Sign in with UCT'),
        findsOneWidget,
      );
      expect(
        find.text('Your UCT sign-in ended'),
        ended ? findsOneWidget : findsNothing,
      );
      expect(find.text('Route 1: Sample'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      expect(find.text('Couldn’t load the Jammie timetables'), findsNothing);
    }

    await show(StudentSession.unconfirmed, sheets);
    expect(find.text('Couldn’t load the Jammie timetables'), findsOneWidget);
    expect(find.text('Sign in with UCT'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an old copy is labelled and not gone by', (tester) async {
    await openBoard(
      tester,
      overview: true,
      notesReadAt: DateTime.utc(2026, 11, 12, 12),
    );
    expect(find.text('Leaves in 50 min by the timetable'), findsOneWidget);
    expect(find.textContaining('Be at the stop'), findsNothing);
    final source = find.textContaining('UCT Shuttle, last updated');
    await tester.scrollUntilVisible(source, 200, scrollable: vertical.first);
    expect(source, findsOneWidget);
  });

  testWidgets('a copied trip says when to be there only if UCT does', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    for (final notes in [shuttleNotes, null]) {
      await openBoard(tester, notes: notes);
      await reveal(tester, find.text('Copy trip'));
      await tester.tap(find.text('Copy trip'));
      await tester.pumpAndSettle();
      expect(copied, contains('19:20\n'));
      expect(copied, contains('Buses can run late.'));
      expect(copied!.contains('Be at the stop by 19:10'), notes != null);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('service notes leave out headings from the sheet', (
    tester,
  ) async {
    await openBoard(
      tester,
      routes: [
        ShuttleRoute(
          id: 'notes',
          number: '1',
          name: 'Claremont',
          notice: '',
          sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
          tabs: [
            Timetable(
              label: 'Mon - Fri',
              gid: '0',
              rows: const [
                ['UC SOUTH', 'CLAREMONT'],
                ['16:50', '17:16'],
                ['No return trips on Fridays', ''],
                ['RETURN', ''],
                ['CLAREMONT', 'UC SOUTH'],
                ['17:30', '17:55'],
              ],
            ),
          ],
        ),
      ],
    );
    final note = find.text('No return trips on Fridays');
    await tester.scrollUntilVisible(
      note,
      200,
      scrollable: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    );
    expect(note, findsOneWidget);
    expect(find.text('RETURN'), findsNothing);
  });

  testWidgets('shows a requested stop without changing the saved one', (
    tester,
  ) async {
    const saved = {
      'jammieStops': ['TUGWELL'],
    };
    var state = await openBoard(
      tester,
      overview: true,
      saved: saved,
      initialStop: 'ROSCOMMON HOUSE',
    );
    expect(find.text('Roscommon House'), findsWidgets);
    expect(jammieStop(state.store), 'TUGWELL');
    expect(find.text('Tugwell'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    state = await openBoard(
      tester,
      overview: true,
      saved: saved,
      initialStop: 'NOWHERE',
    );
    expect(find.text('Tugwell'), findsWidgets);
    expect(jammieStop(state.store), 'TUGWELL');
  });

  testWidgets('the whole day opens from the board', (tester) async {
    await openBoard(tester, overview: true);
    await reveal(tester, find.text('All times today'));
    await tester.tap(find.text('All times today'));
    await tester.pumpAndSettle();
    expect(find.text('Monday 16 November'), findsOneWidget);
    final rows = tester.widgetList(find.byType(DepartureRow)).length;
    await tester.tap(find.text('Earlier times'));
    await tester.pumpAndSettle();
    expect(find.text('Gone'), findsWidgets);
    expect(
      tester.widgetList(find.byType(DepartureRow)).length,
      greaterThan(rows),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a covered board stops checking while a route is open', (
    tester,
  ) async {
    final state = await openBoard(tester, overview: true);
    await tester.tap(find.byType(NextBusCover));
    await tester.pumpAndSettle();
    expect(find.byType(TimetablePage), findsOneWidget);
    final before = state.store.refreshes;
    await tester.pump(const Duration(minutes: 5));
    await tester.pumpAndSettle();
    // Only the route on screen.
    expect(state.store.refreshes, before + 1);
  });

  testWidgets('a tablet shows the route beside the board and keeps it', (
    tester,
  ) async {
    await openBoard(tester, overview: true, size: const Size(1200, 800));
    // Nothing is chosen yet, so the next bus's route is already there.
    expect(find.byType(TimetablePage), findsOneWidget);
    final later = find.byType(DepartureRow).first;
    await tester.tap(later);
    await tester.pumpAndSettle();
    expect(tester.widget<DepartureRow>(later).selected, isTrue);
    expect(find.byType(NextBusCover), findsOneWidget);
    await tester.tap(find.text('Tomorrow'));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(500, 900);
    await tester.pumpAndSettle();
    expect(find.byType(TimetablePage), findsOneWidget);
    expect(find.textContaining('Tuesday 17 November'), findsWidgets);
    tester.view.physicalSize = const Size(1200, 800);
    await tester.pumpAndSettle();
    expect(find.textContaining('Tuesday 17 November'), findsWidgets);
    expect(find.byType(NextBusCover), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a page opened from the first route survives a narrow window', (
    tester,
  ) async {
    await openBoard(tester, overview: true, size: const Size(1200, 800));
    await tester.scrollUntilVisible(
      find.text('Full timetable'),
      200,
      scrollable: find.descendant(
        of: find.byType(TimetablePage),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      ),
    );
    await tester.tap(find.text('Full timetable'));
    await tester.pumpAndSettle();
    expect(find.byType(FullTablePage), findsOneWidget);
    tester.view.physicalSize = const Size(500, 900);
    await tester.pumpAndSettle();
    expect(find.byType(FullTablePage), findsOneWidget);
    // The page in front takes the touch, not the list it covers.
    final back = find.descendant(
      of: find.byType(FullTablePage),
      matching: find.byIcon(PhosphorIconsRegular.arrowLeft),
    );
    expect(back.hitTestable(), findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.byType(FullTablePage), findsNothing);
    expect(find.byType(NextBusCover).hitTestable(), findsOneWidget);
  });

  testWidgets('a wide table pages sideways and keeps the student’s stop', (
    tester,
  ) async {
    final route = ShuttleRoute(
      id: 'wide',
      number: '3',
      name: 'Long way round',
      notice: '',
      sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
      tabs: [
        Timetable(
          label: 'Mon - Fri',
          gid: '0',
          rows: [
            [for (var i = 1; i < 10; i++) 'STOP $i'],
            [for (var i = 1; i < 10; i++) '19:${10 + i}'],
          ],
        ),
      ],
    );
    final board = await openBoard(
      tester,
      routes: [route],
      saved: {
        'jammieStops': ['STOP 2'],
      },
    );
    await tester.pumpWidget(
      ClockScope(
        clock: board.clock,
        child: MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: FullTablePage(
            table: route.tabs.single,
            route: route,
            stopId: 'STOP 2',
            day: DateTime.utc(2026, 11, 16),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('19:19').hitTestable(), findsNothing);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byTooltip('Later stops'));
      await tester.pumpAndSettle();
    }
    expect(find.text('19:19'), findsOneWidget);
    expect(tester.getRect(find.text('19:19')).right, lessThan(390));
    // Its own column waits at the edge.
    expect(tester.getRect(find.text('19:12').last).left, greaterThan(0));
    expect(tester.getRect(find.text('19:11')).right, lessThan(0));
  });
}
