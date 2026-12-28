import 'dart:async';

import 'package:flutter/rendering.dart' show RenderParagraph;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/api/shuttles/place_search.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/shuttles/shuttle_departures.dart';
import 'package:ridge/data/shuttles/shuttle_journeys.dart';
import 'package:ridge/data/shuttles/shuttle_places.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/shuttles/journeys/shuttle_journey_page.dart';
import 'package:ridge/features/shuttles/next_jammie.dart';
import 'package:ridge/features/shuttles/jammie_maps_page.dart';
import 'package:ridge/features/shuttles/shuttle_components.dart';
import 'package:ridge/features/shuttles/shuttles_page.dart';
import 'package:ridge/features/shuttles/stop_day_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shuttle_widgets_test.dart' show ShuttleTestStore, shuttleNotes;
import '../support/campus_snapshots.dart';
import 'gallery.dart';

/// A made-up timetable: [starts] are first departures, [after] the minutes from
/// there to each stop, with null where the sheet leaves a gap.
List<List<String>> trips(
  List<String> stops,
  List<int?> after,
  Iterable<int> starts,
) => [
  stops,
  for (final start in starts)
    [
      for (final minutes in after)
        minutes == null ? '' : clock(start + minutes),
    ],
];

String clock(int minutes) =>
    '${'${minutes ~/ 60 % 24}'.padLeft(2, '0')}:${'${minutes % 60}'.padLeft(2, '0')}';

Iterable<int> every(
  int step, {
  int from = 6 * 60 + 30,
  int to = 22 * 60,
}) sync* {
  for (var at = from; at <= to; at += step) {
    yield at;
  }
}

/// 16:34 on a Monday afternoon in term.
final afternoon = DateTime.utc(2026, 11, 16, 16, 34);

ShuttleRoute sheet(
  String id,
  String number,
  String name,
  List<List<String>> weekday, {
  List<List<String>>? weekend,
  String notice = '',
  DateTime? checkedAt,
}) => ShuttleRoute(
  id: id,
  number: number,
  name: name,
  notice: notice,
  sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample-$id/pubhtml',
  checkedAt: checkedAt ?? DateTime.utc(2026, 11, 16, 14, 30),
  tabs: [
    Timetable(label: 'Mon - Fri', gid: '0', rows: weekday),
    if (weekend != null)
      Timetable(label: 'Sat - Sun, Pub hol.', gid: '1', rows: weekend),
  ],
);

final routes = [
  sheet(
    'claremont',
    '1',
    'Claremont',
    [
      ...trips(
        [
          'UC SOUTH',
          'KRAMER',
          'ROSEBANK HOUSE',
          'ROSCOMMON HOUSE',
          'CLAREMONT',
          'OBZ SQUARE',
        ],
        [0, 6, 11, 19, 26, null],
        every(20, to: 17 * 60),
      ),
      ['EVENING ROUTE', '', '', '', '', ''],
      ...trips(
        [
          'UC NORTH',
          'KRAMER',
          'ROSEBANK HOUSE',
          'ROSCOMMON HOUSE',
          'CLAREMONT',
          'OBZ SQUARE',
        ],
        [0, 7, 12, 20, 27, 41],
        every(45, from: 17 * 60 + 30),
      ),
    ],
    weekend: trips(
      ['UC NORTH', 'KRAMER', 'CLAREMONT'],
      [0, 7, 20],
      every(60, from: 7 * 60 + 25, to: 18 * 60),
    ),
    notice: '26 October - 4 December 2026 examination timetable',
  ),
  sheet('kramer', '2', 'Bremner and Kramer', [
    ...trips(
      ['TUGWELL', 'BREMNER', 'KRAMER', 'UC SOUTH'],
      [0, 5, 9, 16],
      every(15, to: 18 * 60),
    ),
    ['RETURN', '', '', ''],
    ...trips(
      ['UC SOUTH', 'KRAMER', 'BREMNER', 'TUGWELL'],
      [0, 6, 10, 15],
      every(15, from: 6 * 60 + 52, to: 18 * 60 + 30),
    ),
  ]),
  sheet(
    'sandown',
    '3',
    'Sandown',
    trips(['SANDOWN', 'TUGWELL', 'UC NORTH'], [0, 9, 18], every(30)),
  ),
  sheet(
    'hiddingh',
    '8',
    'Hiddingh Campus',
    trips(
      ['UC SOUTH', 'HIDDINGH CAMPUS'],
      [0, 24],
      every(60, from: 7 * 60 + 10),
    ),
  ),
  sheet(
    'health',
    '10 / 17',
    'Health Sciences and Groote Schuur residences',
    trips(
      ['FORUM', 'FHS', 'LIESBEECK', 'UC NORTH'],
      [0, 12, 20, 31],
      every(25),
    ),
  ),
  sheet(
    'vacation',
    '12',
    'Vacation service',
    trips(['UC SOUTH', 'CLAREMONT'], [0, 21], every(60)),
    notice: '22 June - 17 July 2026 vacation timetable',
  ),
  sheet(
    'library',
    'N',
    'Overnight library',
    trips(
      ['UC NORTH', 'TUGWELL', 'LIESBEECK'],
      [0, 8, 17],
      every(60, from: 22 * 60, to: 23 * 60),
    ),
  ),
];

Future<ShuttleTestStore> open(
  WidgetTester tester,
  Widget Function(ShuttleTestStore store) page, {
  required Brightness brightness,
  Map<String, Object> saved = const {
    'jammieStops': ['UC SOUTH', 'TUGWELL'],
    'favorites': ['route:kramer'],
  },
  List<ShuttleRoute>? published,
  DateTime? now,
  Size size = phone,
  double textScale = 1,
  EdgeInsets insets = const EdgeInsets.only(top: 36, bottom: 24),
  bool settle = true,
  Completer<void>? pending,
  String? notes = shuttleNotes,
  StudentSession? session,
}) async {
  // Several pages in one test must not share state.
  await tester.pumpWidget(const SizedBox());
  SharedPreferences.setMockInitialValues(saved);
  final store =
      ShuttleTestStore(
          await SharedPreferences.getInstance(),
          notes: notes,
          notesReadAt: now,
          session: session,
        )
        ..routes = published ?? routes
        ..pendingRefresh = pending;
  final campus = (await tester.runAsync(() async => CampusClock()))!
    ..value = now ?? afternoon;
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    campus.dispose();
    store.dispose();
  });
  await pumpGallery(
    tester,
    page(store),
    brightness: brightness,
    size: size,
    textScale: textScale,
    insets: insets,
    settle: settle,
    builder: (context, child) => ClockScope(clock: campus, child: child!),
  );
  return store;
}

const mapped = [
  JourneyStop(
    id: 'CLAREMONT',
    name: 'Claremont',
    point: ShuttlePoint(-33.9789759, 18.4655701),
    locationNote: 'Buses stop on the main road, across from the shops.',
  ),
  JourneyStop(
    id: 'UC SOUTH',
    name: 'Upper Campus South',
    point: ShuttlePoint(-33.9607173, 18.4602565),
  ),
];

/// As many and as long notes as UCT's page has, with other names.
const longNotes = '''
<html><body><p><strong>Please note:</strong></p><ul>
<li>The timetables below remain valid till 10 January 2027.</li>
<li>All shuttles after 20:00 on weekdays and all day on weekends will operate from the North example gate.</li>
<li>Claremont<ul>
<li>On weekdays from 18:55 to 23:35 the shuttle leaves from Example House instead of the North example gate, and students who wait at the gate at that time will not be collected. Look for the sample sign opposite the entrance.</li>
<li>The sample corner is a stop on request: tell the driver when you board, and signal the shuttle when you want to be collected there.</li>
</ul></li>
<li>The shuttle service is free for students and staff with a valid sample card.</li>
<li>Please have your sample card ready and show it to the driver before you board the shuttle.</li>
<li>Be at shuttle boarding points at least 5–10 minutes before departure time.</li>
<li>Timetables are subject to change. Please check this page before you travel, in particular in the vacations.</li></ul>
<h2>Map of all shuttle routes</h2>
<a href="https://uct.ac.za/all-routes.jpg">All route maps</a>
<h4>Route 1: Claremont (21 Dec 2026 – 10 Jan 2027)</h4>
<a href="https://uct.ac.za/media/11">Route map</a>
<a href="https://uct.ac.za/media/1">Route timetable</a>
<h4>Route 5: Sandown (21 Dec 2026 – 10 Jan 2027)</h4>
<a href="https://uct.ac.za/media/12">Route map</a>
<a href="https://uct.ac.za/media/2">Route timetable</a>
<h4>Route 10: Hiddingh Campus (21 Dec 2026 – 10 Jan 2027)</h4>
<a href="https://uct.ac.za/media/13">Route map</a>
<a href="https://uct.ac.za/media/3">Route timetable</a>
<h4>Route 11: Obz Square via FHS - North Stop (21 Dec 2026 - 10 Jan 2027)</h4>
<a href="https://uct.ac.za/media/14">Route map</a>
<a href="https://uct.ac.za/media/4">Route timetable</a>
</body></html>''';

/// UCT's page in a vacation, when it links to newer timetables.
const endedNotes = '''
<html><body><p><strong>Please note:</strong></p><ul>
<li>The timetables below remain valid till 10 January 2027.</li>
<li>Be at shuttle boarding points at least 5–10 minutes before departure time.</li></ul>
<h4>Route 1: Claremont (21 Dec 2026 – 10 Jan 2027)</h4>
<a href="https://uct.ac.za/media/1">Route timetable</a>
<h4>Route 11: Obz Square via FHS - North Stop (21 Dec 2026 - 10 Jan 2027)</h4>
<a href="https://uct.ac.za/media/2">Route timetable</a>
</body></html>''';

const shops = JourneyPlace(
  id: 'sample-shops',
  name: 'Sample shopping centre',
  detail: 'Dreyer Street, Claremont',
  point: ShuttlePoint(-33.9805, 18.4640),
);

JourneyPlace stopPlace(String id) => JourneyPlace(
  id: 'stop:$id',
  name: shuttleStopName(id),
  detail: 'Jammie stop',
  stopId: id,
);

Widget planner(
  ShuttleTestStore store, {
  JourneyPlace? to,
  bool ask = false,
  List<JourneyStop> stops = mapped,
}) => ShuttleJourneyPage(
  store: store,
  mappedStops: stops,
  placeSearch: ShuttlePlaceSearch(
    client: MockClient((_) async => http.Response('', 503)),
  ),
  initialDestination: to,
  askDestination: ask,
);

Widget dayPage(ShuttleTestStore store) => StopDayPage(
  store: store,
  stopId: 'UC SOUTH',
  day: shuttleDay(afternoon),
  onOpen: (_, _) {},
);

/// To the end of the open place picker.
Future<void> scrollPicker(WidgetTester tester) async {
  await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
  await tester.pumpAndSettle();
}

Future<void> scrollBy(WidgetTester tester, double distance) async {
  await tester.drag(find.byType(CustomScrollView).first, Offset(0, -distance));
  await tester.pumpAndSettle();
}

void main() {
  useCampusSnapshots();
  setUpAll(loadGalleryFonts);

  galleryTest('jammie home', (tester, brightness, look) async {
    await open(
      tester,
      (store) => ShuttlesPage(store: store),
      brightness: brightness,
    );
    await shoot(tester, 'jammie-home-$look');
    await scrollBy(tester, 620);
    await shoot(tester, 'jammie-home-routes-$look');
  });

  galleryTest('jammie home states', (tester, brightness, look) async {
    await open(
      tester,
      (store) => ShuttlesPage(store: store),
      brightness: brightness,
      saved: const {},
    );
    await shoot(tester, 'jammie-first-visit-$look');
    await open(
      tester,
      (store) => ShuttlesPage(store: store),
      brightness: brightness,
      now: DateTime.utc(2026, 11, 20, 23, 40),
    );
    await shoot(tester, 'jammie-no-more-today-$look');
    await open(
      tester,
      (store) => ShuttlesPage(store: store),
      brightness: brightness,
      published: const [],
      session: StudentSession.unconfirmed,
    );
    await shoot(tester, 'jammie-none-loaded-$look');
    await open(
      tester,
      (store) => ShuttlesPage(store: store),
      brightness: brightness,
      published: [routes[5]],
      saved: const {
        'jammieStops': ['CLAREMONT'],
      },
    );
    await shoot(tester, 'jammie-dates-ended-$look');
  });

  galleryTest('jammie sheet of other dates', (tester, brightness, look) async {
    final ended = sheet(
      'claremont',
      '1',
      'Claremont',
      trips(
        ['UC SOUTH', 'CLAREMONT', 'TUGWELL'],
        [0, 15, 30],
        every(40, from: 6 * 60 + 50, to: 18 * 60),
      ),
      notice: 'VACATION TIMETABLE:14 - 20 DECEMBER 2026',
    );
    for (final (name, page) in <(String, Widget Function(ShuttleTestStore))>[
      ('home', (store) => ShuttlesPage(store: store)),
      ('route', (store) => TimetablePage(route: ended, store: store)),
    ]) {
      await open(
        tester,
        page,
        brightness: brightness,
        published: [ended, routes[2]],
        now: DateTime.utc(2026, 12, 22, 9),
        notes: endedNotes,
      );
      await shoot(tester, 'jammie-other-dates-$name-$look');
    }
    await open(
      tester,
      (store) => ShuttlesPage(store: store),
      brightness: brightness,
      size: smallPhone,
      textScale: 1.5,
      published: [ended],
      now: DateTime.utc(2026, 12, 22, 9),
      notes: endedNotes,
    );
    await shoot(tester, 'jammie-other-dates-small-$look');
  });

  galleryTest('jammie without an account', (tester, brightness, look) async {
    for (final session in [StudentSession.visitor, StudentSession.ended]) {
      await open(
        tester,
        (store) => ShuttlesPage(store: store),
        brightness: brightness,
        published: const [],
        notes: longNotes,
        session: session,
      );
      await shoot(tester, 'jammie-${session.name}-$look');
    }
  });

  galleryTest('jammie route maps', (tester, brightness, look) async {
    for (final (name, notes) in [('maps', longNotes), ('maps-none', null)]) {
      await open(
        tester,
        (store) => JammieMapsPage(store: store),
        brightness: brightness,
        notes: notes,
      );
      await shoot(tester, 'jammie-$name-$look');
    }
  });

  galleryTest('jammie notes', (tester, brightness, look) async {
    for (final (name, page) in <(String, Widget Function(ShuttleTestStore))>[
      ('home', (store) => ShuttlesPage(store: store)),
      ('route', (store) => TimetablePage(route: routes.first, store: store)),
    ]) {
      await open(
        tester,
        page,
        brightness: brightness,
        size: const Size(412, 2700),
        notes: longNotes,
      );
      await shoot(tester, 'jammie-long-$name-$look');
    }
  });

  galleryTest('jammie stop picker', (tester, brightness, look) async {
    await open(
      tester,
      (store) => ShuttlesPage(store: store),
      brightness: brightness,
    );
    await tester.tap(find.text('Upper Campus South').first);
    await tester.pumpAndSettle();
    await shoot(tester, 'jammie-stop-picker-$look');
  });

  galleryTest('jammie small screen', (tester, brightness, look) async {
    await open(
      tester,
      (store) => ShuttlesPage(store: store),
      brightness: brightness,
      size: smallPhone,
      textScale: 1.5,
    );
    await shoot(tester, 'jammie-small-$look');
    await scrollBy(tester, 420);
    await shoot(tester, 'jammie-small-rows-$look');
  });

  galleryTest('jammie route', (tester, brightness, look) async {
    await open(
      tester,
      (store) => TimetablePage(route: routes.first, store: store),
      brightness: brightness,
      saved: const {
        'jammieStops': ['ROSEBANK HOUSE'],
        'favorites': ['route:claremont'],
      },
    );
    await shoot(tester, 'jammie-route-$look');
    await scrollBy(tester, 560);
    await shoot(tester, 'jammie-route-poster-$look');
    await scrollBy(tester, 700);
    await shoot(tester, 'jammie-route-end-$look');
  });

  galleryTest('jammie route both ways', (tester, brightness, look) async {
    await open(
      tester,
      (store) => TimetablePage(route: routes[1], store: store),
      brightness: brightness,
      saved: const {
        'jammieStops': ['KRAMER'],
      },
    );
    await shoot(tester, 'jammie-route-both-ways-$look');
  });

  galleryTest('jammie route every ten minutes', (
    tester,
    brightness,
    look,
  ) async {
    final often = sheet('often', '2', 'Bremner and Kramer', [
      ...trips(
        ['TUGWELL', 'BREMNER', 'KRAMER', 'UC SOUTH'],
        [0, 5, 9, 16],
        every(10, to: 18 * 60),
      ),
      ...trips(
        ['TUGWELL', 'BREMNER', 'KRAMER', 'UC SOUTH'],
        [0, 5, 9, 16],
        every(45, from: 18 * 60 + 30),
      ).skip(1),
    ]);
    for (final (name, now) in [
      ('often', DateTime.utc(2026, 11, 16, 9, 13)),
      ('often-gone', DateTime.utc(2026, 11, 16, 23, 5)),
    ]) {
      await open(
        tester,
        (store) => TimetablePage(route: often, store: store),
        brightness: brightness,
        published: [often],
        now: now,
        size: const Size(384, 832),
        saved: const {
          'jammieStops': ['KRAMER'],
        },
      );
      await shoot(tester, 'jammie-route-$name-$look');
    }
    await tester.tap(find.text('See tomorrow'));
    await tester.pumpAndSettle();
    await scrollBy(tester, 330);
    await tester.tap(find.bySemanticsLabel('14:29'));
    await tester.pumpAndSettle();
    await shoot(tester, 'jammie-route-often-touched-$look');
  });

  galleryTest('jammie route small', (tester, brightness, look) async {
    await open(
      tester,
      (store) => TimetablePage(route: routes.first, store: store),
      brightness: brightness,
      saved: const {
        'jammieStops': ['ROSEBANK HOUSE'],
      },
      size: smallPhone,
      textScale: 1.5,
    );
    await shoot(tester, 'jammie-route-small-$look');
    await scrollBy(tester, 420);
    await shoot(tester, 'jammie-route-small-line-$look');
  });

  galleryTest('jammie trip in very large text', (
    tester,
    brightness,
    look,
  ) async {
    const size = Size(360, 780);

    /// The names of the stops, each with its words whole.
    void whole(String shot) {
      final names = find.descendant(
        of: find.byType(TransitLine),
        matching: find.byType(RichText),
      );
      expect(names, findsWidgets);
      for (final box in tester.renderObjectList<RenderBox>(names)) {
        expect(
          box.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(box.size.width + .01),
          reason: '$shot: ${(box as RenderParagraph).text.toPlainText()}',
        );
      }
    }

    await open(
      tester,
      (store) => TimetablePage(route: routes.first, store: store),
      brightness: brightness,
      now: DateTime.utc(2026, 11, 16, 9, 13),
      size: size,
      textScale: 2,
      saved: const {
        'jammieStops': ['UC SOUTH'],
      },
    );
    whole('route');
    await scrollBy(tester, 820);
    await shoot(tester, 'jammie-trip-large-text-$look');

    await open(
      tester,
      (store) => planner(store, to: shops),
      brightness: brightness,
      size: size,
      textScale: 2,
    );
    final way = find.textContaining('→').first;
    await tester.ensureVisible(way);
    await tester.pumpAndSettle();
    await tester.tap(way);
    await tester.pumpAndSettle();
    await scrollBy(tester, 300);
    whole('plan');
    await shoot(tester, 'jammie-plan-large-text-$look');
  });

  galleryTest('jammie full table', (tester, brightness, look) async {
    await open(
      tester,
      (store) => FullTablePage(
        table: routes.first.tabs.first,
        route: routes.first,
        stopId: 'ROSEBANK HOUSE',
        day: afternoon,
      ),
      brightness: brightness,
    );
    await shoot(tester, 'jammie-table-$look');
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    await shoot(tester, 'jammie-table-sideways-$look');
  });

  galleryTest('jammie day', (tester, brightness, look) async {
    await open(tester, dayPage, brightness: brightness);
    await shoot(tester, 'jammie-day-$look');
  });

  galleryTest('jammie planner', (tester, brightness, look) async {
    await open(tester, planner, brightness: brightness);
    await shoot(tester, 'jammie-plan-start-$look');
    await open(
      tester,
      (store) => planner(store, ask: true),
      brightness: brightness,
    );
    await shoot(tester, 'jammie-plan-picker-$look');
    await open(
      tester,
      (store) => planner(store, to: shops),
      brightness: brightness,
    );
    await shoot(tester, 'jammie-plan-results-$look');
    await open(
      tester,
      (store) => planner(store, to: shops, stops: const []),
      brightness: brightness,
    );
    await shoot(tester, 'jammie-plan-which-stop-$look');
    await open(
      tester,
      (store) => planner(store, ask: true, stops: const []),
      brightness: brightness,
    );
    await scrollPicker(tester);
    await shoot(tester, 'jammie-plan-by-name-$look');
    await open(
      tester,
      (store) => planner(store, to: shops),
      brightness: brightness,
    );
    await tester.tap(find.textContaining('→').first);
    await tester.pumpAndSettle();
    await scrollBy(tester, 330);
    await shoot(tester, 'jammie-plan-open-$look');
  });

  galleryTest('jammie planner change', (tester, brightness, look) async {
    await open(
      tester,
      (store) => planner(store, to: stopPlace('SANDOWN')),
      brightness: brightness,
    );
    await shoot(tester, 'jammie-plan-none-$look');
    await open(
      tester,
      (store) => planner(store, to: stopPlace('CLAREMONT')),
      brightness: brightness,
      saved: const {
        'jammieStops': ['TUGWELL'],
      },
    );
    await tester.tap(find.textContaining('→').first);
    await tester.pumpAndSettle();
    await shoot(tester, 'jammie-plan-change-$look');
  });

  final pages = <String, Widget Function(ShuttleTestStore store)>{
    'jammie-home': (store) => ShuttlesPage(store: store),
    'jammie-route': (store) => TimetablePage(route: routes[1], store: store),
    'jammie-day': dayPage,
    'jammie-plan': (store) => planner(store, to: shops),
    'jammie-table': (store) => FullTablePage(
      table: routes.first.tabs.first,
      route: routes.first,
      stopId: 'KRAMER',
      day: afternoon,
    ),
    'jammie-visitor': (store) => ShuttlesPage(store: store),
  };
  for (final MapEntry(key: name, value: page) in pages.entries) {
    for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
      galleryTest('$name on $device', (tester, brightness, look) async {
        await open(
          tester,
          page,
          brightness: brightness,
          saved: const {
            'jammieStops': ['KRAMER', 'TUGWELL'],
          },
          size: spec.size,
          insets: spec.insets,
          textScale: spec.text,
          published: name == 'jammie-visitor' ? const [] : null,
          notes: name == 'jammie-visitor' ? longNotes : shuttleNotes,
        );
        await shoot(tester, 'devices/$name-$device-$look');
      });
    }
  }

  test('sample routes give Today a next bus', () {
    final board = jammieBoard(routes, 'UC SOUTH', afternoon);
    expect(board.trips, isNotEmpty);
  });
}
