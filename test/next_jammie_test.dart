import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/live/public_holidays.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/shuttles/next_jammie.dart';
import 'package:ridge/features/shuttles/shuttle_components.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shuttle_departures_test.dart' show fixture;

ShuttleRoute sheet(
  String number,
  List<List<String>> rows, {
  String days = 'Mon - Fri',
  String notice = '',
  DateTime? checkedAt,
}) => ShuttleRoute(
  id: number,
  number: number,
  name: 'Route $number',
  notice: notice,
  sourceUrl: 'https://docs.google.com/spreadsheets/d/e/test$number/pubhtml',
  tabs: [Timetable(label: days, gid: '0', rows: rows)],
  checkedAt: checkedAt,
);

Future<CampusStore> storeWith(
  List<ShuttleRoute> routes, {
  Map<String, Object> saved = const {'shuttleStop:test': 'TUGWELL'},
}) async {
  SharedPreferences.setMockInitialValues(saved);
  final store = CampusStore(
    await SharedPreferences.getInstance(),
    portal: StudentPortal(
      cookieReader: () async => '',
      client: MockClient((_) async => http.Response('{}', 503)),
    ),
  )..routes = routes;
  addTearDown(store.dispose);
  return store;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final monday = DateTime.utc(2026, 11, 16, 18, 30);

  test('finds the next departure from the remembered stop', () async {
    final store = await storeWith([fixture()]);
    final next = nextJammieFor(store, monday)!;
    expect(next.route.number, '1');
    expect(next.stop, 'Tugwell');
    expect(next.trip.time, '19:20');
    expect(next.today, isTrue);
    expect(next.minutesFrom(monday), 50);
    expect(next.outOfPeriod, isEmpty);
  });

  test('says nothing without a stop, or for one no route serves', () async {
    expect(
      nextJammieFor(await storeWith([fixture()], saved: {}), monday),
      isNull,
    );
    expect(
      nextJammieFor(
        await storeWith(
          [fixture()],
          saved: {
            'jammieStops': ['SANDOWN'],
          },
        ),
        monday,
      ),
      isNull,
    );
  });

  test(
    'a departure this minute still counts, one just gone does not',
    () async {
      final store = await storeWith([fixture()]);
      final due = nextJammieFor(store, DateTime.utc(2026, 11, 16, 19, 20, 40))!;
      expect(due.trip.time, '19:20');
      expect(due.minutesFrom(DateTime.utc(2026, 11, 16, 19, 20, 40)), 0);
      expect(
        nextJammieFor(store, DateTime.utc(2026, 11, 16, 19, 21))!.trip.time,
        '20:45',
      );
    },
  );

  test('after the last bus it moves to the next service day', () async {
    final store = await storeWith([fixture()]);
    final next = nextJammieFor(store, DateTime.utc(2026, 11, 16, 23))!;
    expect(next.today, isFalse);
    expect(next.at, DateTime.utc(2026, 11, 17, 7, 20));
  });

  test('a weekend skips to Monday for a weekday-only stop', () async {
    final store = await storeWith([fixture()]);
    // Friday after the last bus: the weekend sheet does not serve Tugwell.
    final next = nextJammieFor(store, DateTime.utc(2026, 11, 20, 23))!;
    expect(next.today, isFalse);
    expect(next.at, DateTime.utc(2026, 11, 23, 7, 20));
  });

  test('a public holiday uses the holiday sheet', () async {
    final store = await storeWith(
      [fixture()],
      saved: {'shuttleStop:test': 'CLAREMONT'},
    );
    // Wednesday 16 December is the Day of Reconciliation.
    final next = nextJammieFor(store, DateTime.utc(2026, 12, 16, 7))!;
    expect(next.today, isTrue);
    expect(next.trip.time, '07:40');
  });

  test('never promises a bus outside the published dates', () async {
    final ended = fixture(notice: '26 OCTOBER - 20 NOVEMBER 2026');
    expect(
      nextJammieFor(
        await storeWith([ended]),
        DateTime.utc(2026, 11, 23, 18, 30),
      ),
      isNull,
    );
    // The last bus of the last day does not roll into the week after.
    expect(
      nextJammieFor(await storeWith([ended]), DateTime.utc(2026, 11, 20, 23)),
      isNull,
    );

    final current = sheet('4', [
      ['TUGWELL', 'UC NORTH'],
      ['19:50', '20:00'],
    ]);
    final next = nextJammieFor(
      await storeWith([ended, current]),
      DateTime.utc(2026, 11, 23, 18, 30),
    )!;
    expect(next.route.number, '4');
    expect(next.outOfPeriod.single.number, '1');
  });

  test('marks a timetable that has not been checked for a day', () async {
    // 18:30 SAST is 16:30 UTC.
    Future<bool> stale(DateTime? checkedAt) async => nextJammieFor(
      await storeWith(
        [
          sheet('4', [
            ['TUGWELL', 'UC NORTH'],
            ['19:50', '20:00'],
          ], checkedAt: checkedAt),
        ],
        saved: {
          'jammieStops': ['TUGWELL'],
        },
      ),
      monday,
    )!.stale;
    expect(await stale(DateTime.utc(2026, 11, 16, 16, 20)), isFalse);
    expect(await stale(DateTime.utc(2026, 11, 15, 16, 31)), isFalse);
    expect(await stale(DateTime.utc(2026, 11, 15, 16, 30)), isTrue);
    expect(await stale(null), isTrue);
  });

  test('only names a destination the sheet gives a time for', () async {
    final store = await storeWith(
      [
        sheet('4', [
          ['TUGWELL', 'UC NORTH', 'SANDOWN'],
          ['19:50', '20:00', 'No service'],
          ['21:50', '22:00', '22:10'],
        ]),
      ],
      saved: {
        'jammieStops': ['TUGWELL', 'UC NORTH'],
      },
    );
    expect(
      nextJammieFor(store, monday)!.trip.destination,
      'Upper Campus North',
    );
    await setJammieStop(store, 'UC NORTH');
    final next = nextJammieFor(store, monday)!;
    expect(next.trip.time, '20:00');
    expect(next.trip.destination, isNull);
    expect(store.boardingStop('4'), 'UC NORTH');
    expect(recentJammieStops(store), ['UC NORTH', 'TUGWELL']);
  });

  test('reads side-by-side directions, loops and midnight on one row', () {
    final day = DateTime.utc(2026, 11, 16);
    final beside = sheet('5', [
      ['TUGWELL', 'UC SOUTH', 'KRAMER', 'TUGWELL'],
      ['08:00', '08:15', '07:30', '07:50'],
      ['11:00', '11:15', '10:30', '10:50'],
    ]);
    final trips = jammieTrips(beside, 'UC SOUTH', day);
    expect(trips.single.destination, isNull);
    expect(trips.single.calls.map((call) => call.time), ['08:00', '08:15']);
    expect(jammieTrips(beside, 'KRAMER', day).first.destination, 'Tugwell');

    final loop = sheet('6', [
      ['UC SOUTH', 'CLAREMONT', 'UC SOUTH'],
      ['23:40', '23:55', '00:10'],
    ]);
    final depart = jammieTrips(loop, 'UC SOUTH', day);
    expect(depart.map((trip) => trip.time), ['23:40']);
    expect(depart.single.calls.last.at, DateTime.utc(2026, 11, 17, 0, 10));
    // Nobody gets on for where they are.
    expect(depart.single.destination, 'Claremont');
  });

  test('a bus that finishes here is not a departure while others leave', () {
    final day = DateTime.utc(2026, 11, 16);
    final route = sheet('2', [
      ['TUGWELL', 'UC SOUTH'],
      ['08:00', '08:16'],
      ['18:00', '18:16'],
      ['RETURN', ''],
      ['UC SOUTH', 'TUGWELL'],
      ['08:20', '08:35'],
    ]);
    // 08:16 only arrives, since 08:20 begins here, and after 18:16 there is
    // nothing more.
    expect(jammieTrips(route, 'UC SOUTH', day).map((trip) => trip.time), [
      '08:20',
    ]);
  });

  test('directions keep a longer evening route with the shorter one', () {
    final day = DateTime.utc(2026, 11, 16);
    final route = sheet('1', [
      ['UC SOUTH', 'KRAMER', 'CLAREMONT'],
      ['08:00', '08:06', '08:26'],
      ['EVENING ROUTE', '', ''],
      ['UC SOUTH', 'KRAMER', 'CLAREMONT', 'OBZ SQUARE'],
      ['18:00', '18:06', '18:26', '18:40'],
      ['RETURN', '', ''],
      ['CLAREMONT', 'KRAMER', 'UC SOUTH'],
      ['08:30', '08:50', '08:56'],
    ]);
    final ways = jammieDirections(jammieTrips(route, 'KRAMER', day));
    expect(ways.map((way) => way.destination), [
      'Claremont',
      'Upper Campus South',
    ]);
    expect(ways.first.trips.map((trip) => trip.time), ['08:06', '18:06']);
  });

  test('a day declared a holiday once runs holiday times', () {
    final route = ShuttleRoute(
      id: '1',
      number: '1',
      name: 'Claremont',
      notice: '',
      sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
      tabs: [
        Timetable(
          label: 'Mon - Fri',
          gid: '0',
          rows: const [
            ['KRAMER', 'CLAREMONT'],
            ['08:00', '08:20'],
          ],
        ),
        Timetable(
          label: 'Sat - Sun, Pub hol.',
          gid: '1',
          rows: const [
            ['KRAMER', 'CLAREMONT'],
            ['10:00', '10:20'],
          ],
        ),
      ],
    );
    final wednesday = DateTime.utc(2026, 11, 4);
    final christmas = DateTime.utc(2026, 12, 25);
    final published = PublicHolidays({wednesday: 'Sample election day'});
    List<String> times(DateTime day, [PublicHolidays? published]) => [
      for (final trip in jammieDay(
        [route],
        'KRAMER',
        day,
        published: published,
      ))
        trip.time,
    ];

    expect(jammieHoliday(wednesday), isFalse);
    expect(times(wednesday), ['08:00']);
    expect(jammieHoliday(wednesday, published), isTrue);
    expect(times(wednesday, published), ['10:00']);
    // The yearly ones need no list, and a short list takes none away.
    expect(times(christmas), ['10:00']);
    expect(times(christmas, published), ['10:00']);

    final board = jammieBoard(
      [route],
      'KRAMER',
      wednesday,
      published: published,
    );
    expect(board.holiday, isTrue);
    expect(board.trips.single.time, '10:00');
  });

  test('says when to be at the stop, then how long is left', () {
    const early = Duration(minutes: 10);
    final at = DateTime.utc(2026, 11, 16, 16, 40);
    String said(int hour, int minute, [int second = 0]) => jammieBeThere(
      at,
      DateTime.utc(2026, 11, 16, hour, minute, second),
      early: early,
    );
    expect(said(15, 0), 'Be at the stop by 16:30');
    expect(said(16, 30, 59), 'Be at the stop by 16:30');
    expect(said(16, 31), 'Leaves in 9 min by the timetable');
    expect(said(16, 40, 20), 'Leaves now by the timetable');
    expect(
      jammieBeThere(
        DateTime.utc(2026, 11, 17, 0, 5),
        DateTime.utc(2026, 11, 16, 20),
        early: early,
      ),
      'Be at the stop by 23:55 the day before',
    );
  });

  test('does not say when to be at the stop unless UCT does', () {
    final at = DateTime.utc(2026, 11, 16, 16, 40);
    String said(int hour, int minute) =>
        jammieBeThere(at, DateTime.utc(2026, 11, 16, hour, minute));
    expect(said(9, 0), 'By UCT’s timetable');
    expect(said(16, 0), 'Leaves in 40 min by the timetable');
    expect(said(16, 40), 'Leaves now by the timetable');
  });

  test('each published route number has a pigment of its own', () {
    // OKLab, where equal distances look about equally different.
    List<double> lab(Color color) {
      double linear(double v) =>
          v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4) as double;
      final r = linear(color.r), g = linear(color.g), b = linear(color.b);
      double root(double v) => math.pow(v, 1 / 3) as double;
      final l = root(.4122214708 * r + .5363325363 * g + .0514459363 * b);
      final m = root(.2119034982 * r + .6806995451 * g + .1073969566 * b);
      final s = root(.0883024619 * r + .2817188376 * g + .6299787005 * b);
      return [
        .2104542553 * l + .793617785 * m - .0040720468 * s,
        1.9779984951 * l - 2.428592205 * m + .4505937099 * s,
        .0259040371 * l + .7827717662 * m - .808675766 * s,
      ];
    }

    final numbers = [for (var i = 1; i <= 17; i++) '$i', 'N'];
    for (final colors in [RidgeColors.day, RidgeColors.night]) {
      final solids = {
        for (final number in numbers)
          number: jammiePaintIn(colors, number).solid,
      };
      for (final (index, a) in numbers.indexed) {
        final paint = jammiePaintIn(colors, a);
        final light = paint.onSolid.computeLuminance() + .05;
        expect(
          light / (paint.solid.computeLuminance() + .05),
          greaterThanOrEqualTo(4.5),
          reason: 'text on route $a',
        );
        for (final b in numbers.skip(index + 1)) {
          final x = lab(solids[a]!), y = lab(solids[b]!);
          final apart = math.sqrt(
            [for (var i = 0; i < 3; i++) math.pow(x[i] - y[i], 2)]
                .fold<num>(0, (sum, v) => sum + v),
          );
          expect(apart, greaterThan(.05), reason: 'routes $a and $b');
        }
      }
      expect(jammiePaintIn(colors, '10 / 17').solid, solids['10']);
    }
  });

  test('reach lists each stop once, with the first bus to get there', () {
    final monday = DateTime.utc(2026, 11, 16, 8);
    final reach = jammieReach(
      [
        sheet('1', [
          ['UC SOUTH', 'KRAMER', 'CLAREMONT'],
          ['07:00', '07:06', '07:26'],
          ['08:20', '08:26', '08:46'],
        ]),
        sheet('2', [
          ['UC SOUTH', 'KRAMER'],
          ['08:05', '08:11'],
        ]),
      ],
      'UC SOUTH',
      monday,
    );
    expect(
      [for (final stop in reach) '${stop.trip.numbers} ${stop.name}'],
      ['2 Kramer', '1 Claremont'],
    );
    expect(reach.last.trip.time, '08:20');
  });
}
