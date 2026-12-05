import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/data/shuttles/shuttle_journeys.dart';

import 'support/campus_snapshots.dart';

ShuttleRoute route(
  String id,
  List<List<String>> rows, {
  String days = 'Mon - Fri',
  String notice = '',
}) => ShuttleRoute(
  id: id,
  number: id,
  name: 'Route $id',
  notice: notice,
  sourceUrl: 'https://docs.google.com/spreadsheets/d/e/test$id/pubhtml',
  tabs: [Timetable(label: days, gid: id, rows: rows)],
);

void main() {
  useCampusSnapshots();
  TestWidgetsFlutterBinding.ensureInitialized();
  final monday = DateTime.utc(2026, 11, 16, 7);
  test('direct journeys only connect real calls on the same trip row', () {
    final r = route('1', [
      ['A', 'B', 'C'],
      ['07:10', '07:20', '07:30'],
      ['07:40', '', '08:00'],
    ]);
    final plans = planShuttleJourneys(
      routes: [r],
      origins: {'A'},
      destinations: {'C'},
      after: monday,
    );
    expect(plans.length, 2);
    expect(plans.first.departure, DateTime.utc(2026, 11, 16, 7, 10));
    expect(plans.first.arrival, DateTime.utc(2026, 11, 16, 7, 30));
    expect(plans.first.changes, 0);
    expect(
      planShuttleJourneys(
        routes: [r],
        origins: {'C'},
        destinations: {'A'},
        after: monday,
      ),
      isEmpty,
    );
    expect(
      planShuttleJourneys(
        routes: [r],
        origins: {'B'},
        destinations: {'C'},
        after: DateTime.utc(2026, 11, 16, 7, 25),
      ),
      isEmpty,
    );
  });

  test('connections require ten minutes and never connect different stops', () {
    final first = route('1', [
      ['A', 'B'],
      ['07:10', '07:20'],
    ]);
    final tooEarly = route('2', [
      ['B', 'C'],
      ['07:29', '07:40'],
    ]);
    final good = route('3', [
      ['B', 'C'],
      ['07:30', '07:45'],
    ]);
    final elsewhere = route('4', [
      ['D', 'C'],
      ['07:35', '07:40'],
    ]);
    final plans = planShuttleJourneys(
      routes: [first, tooEarly, good, elsewhere],
      origins: {'A'},
      destinations: {'C'},
      after: monday,
    );
    expect(plans.length, 1);
    expect(plans.single.legs.map((l) => l.run.route.id), ['1', '3']);
    expect(plans.single.changes, 1);
  });

  test('a route-pattern change does not manufacture a through journey', () {
    final r = route('1', [
      ['A', 'B'],
      ['07:10', '07:20'],
      ['A', 'C'],
      ['18:10', '18:20'],
    ]);
    expect(
      planShuttleJourneys(
        routes: [r],
        origins: {'B'},
        destinations: {'C'},
        after: monday,
      ),
      isEmpty,
    );
  });

  test('blank and no-service cells do not create stops or connections', () {
    final r = route('1', [
      ['A', 'B', 'C'],
      ['07:10', 'No service', '07:30'],
      ['07:40', '07:50', ''],
    ]);
    expect(
      planShuttleJourneys(
        routes: [r],
        origins: {'A'},
        destinations: {'B'},
        after: monday,
      ).single.departure.hour,
      7,
    );
    expect(
      planShuttleJourneys(
        routes: [r],
        origins: {'A'},
        destinations: {'B'},
        after: monday,
      ).single.departure.minute,
      40,
    );
    expect(
      planShuttleJourneys(
        routes: [r],
        origins: {'B'},
        destinations: {'C'},
        after: monday,
      ),
      isEmpty,
    );
  });

  test('daytime time reversals split separate directions', () {
    final r = route('1', [
      ['A', 'B', 'C', 'D'],
      ['10:00', '10:10', '09:00', '09:10'],
    ]);
    expect(journeyRuns([r], monday).length, 2);
    expect(
      planShuttleJourneys(
        routes: [r],
        origins: {'A'},
        destinations: {'D'},
        after: monday,
      ),
      isEmpty,
    );
  });

  test('untimed return coverage stays separate from confirmed journeys', () {
    final r = route('6', [
      ['UC NORTH', 'CARINUS'],
      ['07:00', '07:15'],
      ['07:30', '07:45'],
    ]);
    expect(
      planShuttleJourneys(
        routes: [r],
        origins: {'CARINUS'},
        destinations: {'UC NORTH'},
        after: monday,
      ),
      isEmpty,
    );
    final coverage = untimedShuttleCoverage(
      routes: [r],
      origins: {'CARINUS'},
      destinations: {'UC NORTH'},
      after: monday,
    );
    expect(coverage.single.route.id, '6');
    expect(
      untimedShuttleCoverage(
        routes: [r],
        origins: {'CARINUS'},
        destinations: {'UC NORTH'},
        after: DateTime.utc(2026, 11, 15, 7),
      ),
      isEmpty,
    );
  });

  test('midnight calls and following rows stay on the actual calendar day', () {
    final r = route('N', [
      ['A', 'B', 'C'],
      ['23:45', '23:55', '00:10'],
      ['00:25', '00:35', '00:50'],
    ]);
    final friday = DateTime.utc(2026, 11, 20, 23, 40);
    final trips = journeyRuns([r], friday);
    expect(trips.first.calls.last.at, DateTime.utc(2026, 11, 21, 0, 10));
    expect(trips.last.calls.first.at, DateTime.utc(2026, 11, 21, 0, 25));
    final plans = planShuttleJourneys(
      routes: [r],
      origins: {'B'},
      destinations: {'C'},
      after: DateTime.utc(2026, 11, 21, 0, 20),
    );
    expect(plans.single.departure, DateTime.utc(2026, 11, 21, 0, 35));
    expect(plans.single.arrival, DateTime.utc(2026, 11, 21, 0, 50));
  });

  test('weekends, holidays and expired service periods are respected', () {
    final weekdays = route('1', [
      ['A', 'B'],
      ['07:10', '07:20'],
    ]);
    final weekend = route('2', [
      ['A', 'B'],
      ['07:15', '07:30'],
    ], days: 'Sat-Sun, Pub.hol.');
    final sunday = DateTime.utc(2026, 11, 15, 7);
    expect(
      planShuttleJourneys(
        routes: [weekdays, weekend],
        origins: {'A'},
        destinations: {'B'},
        after: sunday,
      ).single.legs.single.run.route.id,
      '2',
    );
    expect(
      planShuttleJourneys(
        routes: [weekdays, weekend],
        origins: {'A'},
        destinations: {'B'},
        after: monday,
        holiday: true,
      ).single.legs.single.run.route.id,
      '2',
    );
    final expired = route('1', [
      ['A', 'B'],
      ['07:10', '07:20'],
    ], notice: '26 OCTOBER - 20 NOVEMBER 2026');
    expect(
      planShuttleJourneys(
        routes: [expired],
        origins: {'A'},
        destinations: {'B'},
        after: DateTime.utc(2026, 11, 23, 7),
      ),
      isEmpty,
    );
  });

  test('an overnight transfer can use the next calendar day’s timetable', () {
    final first = route('1', [
      ['A', 'B'],
      ['23:50', '00:10'],
    ]);
    final second = route('2', [
      ['B', 'C'],
      ['00:25', '00:40'],
    ], days: 'Saturday');
    final plans = planShuttleJourneys(
      routes: [first, second],
      origins: {'A'},
      destinations: {'C'},
      after: DateTime.utc(2026, 11, 20, 23, 30),
    );
    expect(plans.single.arrival, DateTime.utc(2026, 11, 21, 0, 40));
    expect(plans.single.changes, 1);
  });

  test(
    'same stop aliases are recognised; Upper Campus stops stay separate',
    () {
      expect(shuttleStopId('ROSCOMMON'), 'ROSCOMMON HOUSE');
      expect(shuttleStopId('CLARINUS'), 'CARINUS');
      expect(shuttleStopId('UC NORTH'), isNot(shuttleStopId('UC SOUTH')));
      final r = route('1', [
        ['UC NORTH', 'B', 'UC NORTH'],
        ['07:10', '07:20', '07:30'],
      ]);
      expect(
        journeyStops([r]).map((s) => s.id),
        containsAll(['UC NORTH', 'B']),
      );
      expect(
        planShuttleJourneys(
          routes: [r],
          origins: {'UC NORTH'},
          destinations: {'B'},
          after: monday,
        ).single.departure.minute,
        10,
      );
    },
  );

  test(
    'local route fixtures can plan direct and connecting journeys',
    () async {
      final json = jsonDecode(
        await rootBundle.loadString('assets/data/shuttles.json'),
      ) as Map;
      final routes = (json['routes'] as List)
          .map((r) => ShuttleRoute.fromJson(Map<String, dynamic>.from(r)))
          .toList();
      final direct = planShuttleJourneys(
        routes: routes,
        origins: {'UC SOUTH'},
        destinations: {'CLAREMONT'},
        after: monday,
      );
      expect(direct, isNotEmpty);
      expect(direct.first.legs.first.run.route.id, '0');
      final change = planShuttleJourneys(
        routes: routes,
        origins: {'CLAREMONT'},
        destinations: {'UC NORTH'},
        after: monday,
      );
      expect(change, isNotEmpty);
      expect(change.any((j) => j.changes == 1), isTrue);
    },
  );
}
