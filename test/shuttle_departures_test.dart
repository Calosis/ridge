import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/data/shuttles/shuttle_departures.dart';

ShuttleRoute fixture({String notice = ''}) => ShuttleRoute(
  id: 'test',
  number: '1',
  name: 'Claremont',
  notice: notice,
  sourceUrl: 'https://docs.google.com/spreadsheets/d/e/test/pubhtml',
  tabs: [
    Timetable(
      label: 'Mon - Fri',
      gid: '0',
      rows: [
        ['UC SOUTH', 'CLAREMONT', 'TUGWELL'],
        ['06:50', '07:10', '07:20'],
        ['18:00', '18:15', '18:25'],
        ['ROUTE PATTERN CHANGE', '', ''],
        ['UC SOUTH', 'ROSCOMMON HOUSE', 'TUGWELL'],
        ['18:35', '18:55', '19:20'],
        ['19:45', '20:05', '20:45'],
        ['ROUTE PATTERN CHANGE', '', ''],
        ['UC NORTH', 'ROSCOMMON HOUSE', 'TUGWELL'],
        ['20:55', '21:15', '21:30'],
        ['22:05', '22:25', '22:40'],
      ],
    ),
    Timetable(
      label: 'Sat - Sun, Pub hol.',
      gid: '1',
      rows: [
        ['UC NORTH', 'CLAREMONT'],
        ['07:25', '07:40'],
        ['13:25', '13:40'],
      ],
    ),
  ],
);

void main() {
  test('recurring public holidays include Easter and Sunday observance', () {
    expect(isShuttleHoliday(DateTime.utc(2026, 4, 3)), isTrue);
    expect(isShuttleHoliday(DateTime.utc(2026, 4, 6)), isTrue);
    expect(isShuttleHoliday(DateTime.utc(2026, 8, 10)), isTrue);
    expect(isShuttleHoliday(DateTime.utc(2027, 3, 22)), isTrue);
    expect(isShuttleHoliday(DateTime.utc(2027, 3, 26)), isTrue);
    expect(isShuttleHoliday(DateTime.utc(2027, 3, 29)), isTrue);
    expect(isShuttleHoliday(DateTime.utc(2027, 12, 27)), isTrue);
    expect(isShuttleHoliday(DateTime.utc(2026, 11, 16)), isFalse);
    expect(timetableRunsOn('Mon - Fri', DateTime.utc(2026, 12, 16)), isFalse);
    expect(
      timetableRunsOn('Sat-Sun, Pub.hol.', DateTime.utc(2026, 12, 16)),
      isTrue,
    );
  });
  test('merges patterns for a stop without merging different stops', () {
    final trips = shuttleDepartures(
      route: fixture(),
      stop: 'TUGWELL',
      day: DateTime.utc(2026, 11, 16),
    );
    expect(trips.map((d) => d.time), [
      '07:20',
      '18:25',
      '19:20',
      '20:45',
      '21:30',
      '22:40',
    ]);
    expect(trips[2].pattern, contains('Roscommon House'));
    expect(trips.last.pattern, startsWith('Upper Campus North'));
    final claremont = shuttleDepartures(
      route: fixture(),
      stop: 'CLAREMONT',
      day: DateTime.utc(2026, 11, 16),
    );
    expect(claremont.map((d) => d.time), ['07:10', '18:15']);
  });

  test('weekend and holiday service do not fall back to weekdays', () {
    final route = fixture();
    final day = DateTime.utc(2026, 11, 15);
    expect(
      shuttleDepartures(
        route: route,
        stop: 'CLAREMONT',
        day: day,
      ).map((d) => d.time),
      ['07:40', '13:40'],
    );
    expect(
      shuttleDepartures(route: route, stop: 'UC SOUTH', day: day),
      isEmpty,
    );
    expect(
      shuttleDepartures(
        route: route,
        stop: 'CLAREMONT',
        day: DateTime.utc(2026, 11, 16),
        holiday: true,
      ).map((d) => d.time),
      ['07:40', '13:40'],
    );
  });

  test('day ranges, single days, direction labels and unknown labels', () {
    final sat = DateTime.utc(2026, 11, 14);
    final sun = DateTime.utc(2026, 11, 15);
    expect(timetableRunsOn('Sat (half-loop)', sat), isTrue);
    expect(timetableRunsOn('Sat (half-loop)', sun), isFalse);
    expect(timetableRunsOn('17| Sat-Sun, Pub.hol.', sun), isTrue);
    expect(timetableRunsOn('6 | Mon - Fri', sun), isFalse);
    expect(timetableRunsOn('New timetable', sun), isFalse);
    expect(
      timetableRunsOn('Mon-Fri (Clockwise)', DateTime.utc(2026, 11, 16)),
      isTrue,
    );
    expect(timetableRunsOn('Daily', sun), isTrue);
  });

  test('manual day selection remains available and never changes the date', () {
    final trips = shuttleDepartures(
      route: fixture(),
      stop: 'UC SOUTH',
      day: DateTime.utc(2026, 11, 15),
      tableGid: '0',
    );
    expect(trips, isNotEmpty);
    expect(trips.every((d) => d.at.day == 15), isTrue);
  });

  test('repeated stop columns remain distinct', () {
    final route = ShuttleRoute(
      id: 'loop',
      number: 'N',
      name: 'Loop',
      notice: '',
      sourceUrl: '',
      tabs: [
        Timetable(
          label: 'Daily',
          gid: '0',
          rows: [
            ['TUGWELL', 'UC NORTH', 'TUGWELL'],
            ['23:30', '23:50', '00:10'],
          ],
        ),
      ],
    );
    expect(shuttleBoardingStops(route), [
      'TUGWELL · column 1',
      'UC NORTH',
      'TUGWELL · column 3',
    ]);
    final trip = shuttleDepartures(
      route: route,
      stop: 'TUGWELL · column 3',
      day: DateTime.utc(2026, 11, 16),
    ).single;
    expect(trip.at, DateTime.utc(2026, 11, 16, 0, 10));
  });

  test('current minute remains due, and past trips never wrap to tomorrow', () {
    final now = DateTime.utc(2026, 11, 16, 18, 15, 45);
    final trips = shuttleDepartures(
      route: fixture(),
      stop: 'CLAREMONT',
      day: now,
    );
    expect(
      trips.where((d) => !d.at.isBefore(shuttleMinute(now))).single.time,
      '18:15',
    );
    expect(
      trips.where((d) => !d.at.isBefore(DateTime.utc(2026, 11, 16, 19))),
      isEmpty,
    );
  });

  test('service period is inclusive and independent of download freshness', () {
    final period = ShuttleServicePeriod.parse(
      'CONSOLIDATION & EXAM TIMETABLE: 26 OCTOBER - 20 NOVEMBER 2026',
    )!;
    expect(period.contains(DateTime.utc(2026, 10, 26)), isTrue);
    expect(period.contains(DateTime.utc(2026, 11, 20, 23, 59)), isTrue);
    expect(period.contains(DateTime.utc(2026, 11, 21)), isFalse);
    expect(period.contains(DateTime.utc(2026, 10, 25)), isFalse);
    expect(ShuttleServicePeriod.parse('Unknown period'), isNull);
  });

  test('freshness uses SAST independently of the device timezone', () {
    final now = DateTime.utc(2026, 11, 16, 8, 20);
    expect(
      shuttleFreshness(DateTime.utc(2026, 11, 16, 6, 18), now),
      'Updated 08:18',
    );
    expect(
      shuttleFreshness(DateTime.utc(2026, 11, 16, 6, 20), now),
      'Updated 08:20',
    );
    expect(
      shuttleFreshness(DateTime.utc(2026, 11, 13, 6), now),
      'Last updated 3 days ago',
    );
    expect(shuttleFreshness(null, now), 'Not checked with UCT yet');
  });
}
