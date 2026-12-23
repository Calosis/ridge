import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/portal/student_models.dart' show clockTime;
import 'package:ridge/data/shuttles/shuttle_departures.dart';
import 'package:ridge/data/shuttles/shuttle_journeys.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/shuttles/next_jammie.dart';
import 'package:ridge/features/shuttles/shuttle_components.dart';

import 'next_jammie_test.dart' show storeWith;
import 'support/uct_vacation.dart';

/// UCT's own vacation tables, and what a student reads from them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Christmas Eve, a Thursday like any other to the Jammie.
  final weekday = DateTime.utc(2026, 12, 24);
  final christmas = DateTime.utc(2026, 12, 25);
  final goodwill = DateTime.utc(2026, 12, 26);
  final sunday = DateTime.utc(2026, 12, 27);

  ShuttleRoute route(String number) =>
      uctVacation.singleWhere((route) => route.number == number);

  List<JammieTrip> trips(String number, String stop, [DateTime? day]) =>
      jammieTrips(route(number), stop, day ?? weekday);

  /// "12:20 To Upper Campus North, next 12:45" for those without an arrival.
  List<String> untimed(String number, String stop, [DateTime? day]) => [
    for (final trip in trips(number, stop, day))
      if (!trip.arrivalTimed)
        '${trip.time} ${jammieHeading(trip)}'
            '${trip.nextRound == null ? '' : ', next ${clockTime(trip.nextRound!.at)}'}',
  ];

  List<String> times(Iterable<JammieTrip> trips) => [
    for (final trip in trips) trip.time,
  ];

  group('After the last stop in UCT’s table', () {
    test('the next round and the title say where the bus goes', () {
      expect(untimed('5', 'TUGWELL'), [
        '06:35 To Upper Campus North, next 06:40',
        '07:05 To Upper Campus North, next 07:15',
        '07:40 To Upper Campus North, next 07:55',
        '08:20 To Upper Campus North, next 08:30',
        '08:55 To Upper Campus North, next 09:10',
        '09:25 To Upper Campus North, next 09:45',
        '10:35 To Upper Campus North, next 10:45',
        '12:20 To Upper Campus North, next 12:45',
        '13:25 To Upper Campus North, next 13:35',
        '14:05 To Upper Campus North, next 14:15',
        '14:45 To Upper Campus North, next 14:55',
        '15:15 To Upper Campus North, next 15:45',
        '16:20 To Upper Campus North, next 16:45',
        '17:20 To Upper Campus North, next 17:35',
      ]);
      expect(untimed('10', 'TUGWELL'), [
        '06:30 To Upper Campus South, next 06:40',
      ]);
      expect(untimed('10', 'HIDDINGH').take(3), [
        '07:00 To Upper Campus South, next 07:20',
        '07:50 To Upper Campus South, next 08:10',
        '08:40 To Upper Campus South, next 09:00',
      ]);
      expect(untimed('10', 'UC SOUTH'), [
        '14:45 To Hiddingh, next 15:05',
        '15:45 To Hiddingh, next 16:05',
        '16:45 To Hiddingh, next 17:05',
        '17:35 To Hiddingh, next 17:55',
      ]);
      expect(
        untimed('11', 'FHS').first,
        '06:35 To Upper Campus North, next 06:50',
      );
    });

    test('when they name different ends of campus, it is to campus', () {
      expect(untimed('1', 'TUGWELL'), [
        '06:40 To Upper Campus South, next 06:50',
        '07:20 To Upper Campus South, next 07:30',
        '08:00 To Upper Campus South, next 08:10',
        '08:40 To Upper Campus South, next 08:50',
        // UCT heads the table "South Stop", and the next round starts at North.
        '09:20 To Upper Campus, next 09:45',
        '10:35 To Upper Campus, next 10:45',
        '11:35 To Upper Campus South, next 11:45',
        '12:20 To Upper Campus South, next 12:45',
        '13:25 To Upper Campus South, next 13:45',
        '14:20 To Upper Campus South, next 14:45',
        '15:20 To Upper Campus South, next 15:45',
        '16:20 To Upper Campus South, next 16:40',
        '17:15 To Upper Campus South, next 17:30',
      ]);
      final unclear = trips(
        '1',
        'TUGWELL',
      ).singleWhere((trip) => trip.time == '09:20');
      expect(
        jammieUntimed(unclear.goesOnTo, unclear.nextRound),
        'No arrival time from UCT. It leaves Upper Campus '
        'North again at 09:45.',
      );
      final clear = trips('5', 'TUGWELL').first;
      expect(
        jammieUntimed(clear.goesOnTo, clear.nextRound),
        'No arrival time from UCT. It leaves there again at 06:40.',
      );
    });

    test('a row with one time is where the bus passes on its way', () {
      // Tugwell at 11:35 has a row of its own, between two rounds.
      expect(untimed('1', 'FOREST HILL'), [
        '11:25 To Upper Campus South, next 11:45',
      ]);
      for (final day in [christmas, goodwill, sunday]) {
        expect(untimed('1', 'TUGWELL', day), [
          '07:20 To Upper Campus, next 07:25',
          '09:10 To Upper Campus, next 09:15',
          '11:55 To Upper Campus, next 12:00',
          '13:50 To Upper Campus, next 14:00',
        ]);
      }
    });

    test('no bus is hidden behind another one', () {
      expect(times(trips('5', 'TUGWELL')), [
        for (final row in [
          '06:35 07:05 07:40 08:20 08:55 09:25 10:35 11:50 12:20 12:50 13:25',
          '13:40 14:05 14:20 14:45 15:00 15:15 15:50 16:20 16:50 17:20 17:40',
        ])
          ...row.split(' '),
      ]);
      expect(times(trips('10', 'TUGWELL')).first, '06:30');
    });

    test('a bus that has finished does not leave', () {
      for (final (number, stop, time, day) in [
        ('5', 'TUGWELL', '18:00', weekday),
        ('1', 'CLAREMONT', '17:50', weekday),
        ('11', 'FHS', '17:50', weekday),
        ('1', 'CLAREMONT', '14:20', christmas),
        ('10', 'HIDDINGH', '13:25', christmas),
        ('13/14', 'TUGWELL', '14:40', sunday),
      ]) {
        expect(times(trips(number, stop, day)), isNot(contains(time)));
        // UCT's own table still has it.
        expect(
          route(number).tabs
              .expand((table) => table.sections)
              .expand((section) => section.rows)
              .expand((row) => row),
          contains(time),
          reason: '$number, $stop',
        );
      }
      // Where the next round begins, only that one leaves.
      final north = trips('13/14', 'UC NORTH', sunday);
      expect(times(north).where((time) => time == '08:00'), hasLength(1));
      expect(north.first.arrivalTimed, isTrue);
    });

    test('UCT leaves the loops open, and any longer break', () {
      expect(untimed('13/14', 'TUGWELL', sunday), [
        '09:15 Route 13/14',
        '12:00 Route 13/14',
      ]);
      expect(untimed('13/14', 'FHS', sunday), [
        '10:45 Route 13/14',
        '13:45 Route 13/14',
      ]);
      expect(untimed('11', 'FHS'), contains('09:45 Route 11'));
      // "Break in service", says UCT, and in the evening there is no row after.
      expect(untimed('10', 'HIDDINGH').skip(3), [
        '09:30 Route 10',
        '17:55 Route 10',
      ]);
      expect(untimed('10', 'HIDDINGH', goodwill), [
        '08:45 Route 10',
        '10:40 Route 10',
      ]);
      expect(untimed('1', 'CLAREMONT', goodwill), [
        '07:40 Route 1',
        '09:35 Route 1',
        '12:20 Route 1',
      ]);
      expect(
        jammieWay(trips('11', 'FHS').singleWhere((t) => t.time == '09:45')),
        'UCT gives no times after Health Sciences',
      );
    });
  });

  test('nobody gets on for where they are, or for a stop the bus passes', () {
    final tugwell = trips(
      '5',
      'TUGWELL',
    ).firstWhere((trip) => trip.time == '12:50');
    expect(tugwell.destination, 'Forest Hill');
    expect(tugwell.arrival!.time, '13:15');
    expect(jammieWay(tugwell), 'via Mowbray');
    // The same bus is at Tugwell twice.
    final north = trips(
      '5',
      'UC NORTH',
    ).firstWhere((trip) => trip.time == '12:45');
    expect(north.destination, 'Forest Hill');
    expect(jammieWay(north), 'via Tugwell, Mowbray');
    final loop = trips(
      '13/14',
      'TUGWELL',
      sunday,
    ).firstWhere((trip) => trip.time == '08:10');
    expect(loop.destination, 'Claremont');
    expect(
      jammieWay(trips('5', 'FOREST HILL').first),
      'Direct, then Upper Campus North',
    );
  });

  test('no trip is given a time or a direction that UCT does not have', () {
    var seen = 0;
    for (var date = 21; date <= 41; date++) {
      final day = DateTime.utc(2026, 12, date);
      for (final route in uctVacation) {
        for (final stop in jammieStopsOn(route)) {
          for (final trip in jammieTrips(route, stop, day)) {
            seen++;
            final row = [
              for (final section in trip.departure.table.sections)
                if (identical(section, trip.departure.section))
                  for (final row in section.rows)
                    if (row[trip.departure.column] == trip.time) row,
            ].single;
            expect(
              trip.calls.map((call) => call.time),
              row.where((cell) => cell.contains(':')),
            );
            final been = trip.calls
                .sublist(1, trip.boardIndex + 1)
                .map((call) => call.stopId);
            expect(trip.goesOnTo.contains(stop), isFalse);
            if (!trip.arrivalTimed && trip.destination != null) {
              // At most the end it set out from, never a stop on the way here.
              final elsewhere = been.where(
                (id) => id != 'UC NORTH' && id != 'UC SOUTH',
              );
              expect(trip.goesOnTo.any(elsewhere.contains), isFalse);
              expect(trip.nextRound!.at.isAfter(trip.at), isTrue);
              expect(
                trip.nextRound!.at.difference(trip.at),
                lessThanOrEqualTo(const Duration(hours: 1)),
              );
            }
          }
        }
      }
    }
    expect(seen, greaterThan(2000));
  });

  group('A trip that UCT prints in two PDFs', () {
    test('is on the board once, with both numbers', () {
      final day = jammieDay(uctVacation, 'UC NORTH', weekday);
      final shared = day.where((trip) => trip.routes.length > 1);
      expect(
        [for (final trip in shared) (trip.time, trip.numbers)],
        [('09:45', '1/5'), ('10:45', '1/5')],
      );
      expect(times(day).where((time) => time == '09:45'), hasLength(1));
      expect(jammieHeading(shared.first), 'To Tugwell');

      final tugwell = jammieDay(
        uctVacation,
        'TUGWELL',
        weekday,
      ).singleWhere((trip) => trip.time == '10:35');
      expect(tugwell.numbers, '1/5');
      expect(jammieHeading(tugwell), 'To Upper Campus');
      final forestHill = jammieDay(
        uctVacation,
        'FOREST HILL',
        weekday,
      ).singleWhere((trip) => trip.time == '11:25');
      expect(jammieHeading(forestHill), 'To Upper Campus');
      // Route 1 goes on from South then, and Route 5 from North.
      expect(
        jammieUntimed(forestHill.goesOnTo, forestHill.nextRound),
        'No arrival time from UCT. It leaves there again at 11:45.',
      );
    });

    test('and two buses at the same minute stay two', () {
      final day = jammieDay(uctVacation, 'TUGWELL', weekday);
      expect(
        [
          for (final trip in day)
            if (trip.time == '12:20') (trip.numbers, trip.destination),
        ],
        [('1', 'Upper Campus South'), ('5', 'Upper Campus North')],
      );
    });
  });

  test('directions keep the ways apart, and both ends of campus together', () {
    expect(
      jammieDirections(trips('5', 'TUGWELL')).map((way) => way.destination),
      ['Upper Campus North', 'Forest Hill'],
    );
    expect(
      jammieDirections(trips('1', 'TUGWELL')).map((way) => way.destination),
      ['Upper Campus'],
    );
    expect(
      jammieDirections(trips('10', 'TUGWELL')).map((way) => way.destination),
      ['Upper Campus South', 'Hiddingh'],
    );
  });

  group('The planner', () {
    List<ShuttleJourney> plan(String from, String to, DateTime after) =>
        planShuttleJourneys(
          routes: uctVacation,
          origins: {from},
          destinations: {to},
          after: after,
        );
    List<String> said(List<ShuttleJourney> journeys) => [
      for (final journey in journeys)
        [
          for (final leg in journey.legs)
            '${leg.run.numbers} ${clockTime(leg.board.at)} ${leg.to}'
                '${leg.alight == null ? '' : ' ${clockTime(leg.alight!.at)}'}',
        ].join(', '),
    ];

    test('takes the bus from Tugwell to campus, without an arrival', () {
      final journeys = plan(
        'TUGWELL',
        'UC NORTH',
        weekday.add(const Duration(hours: 12, minutes: 1)),
      );
      expect(said(journeys), [
        '5 12:20 Upper Campus North',
        '11 13:00 Upper Campus North',
        '5 13:25 Upper Campus North',
        '5 14:05 Upper Campus North',
        '5 14:45 Upper Campus North',
        '11 15:00 Upper Campus North',
      ]);
      expect(journeys.first.arrival, isNull);
      expect(journeys.first.changes, 0);
      expect(clockTime(journeys.first.legs.single.next!.at), '12:45');
      expect(
        said(plan('TUGWELL', 'UC NORTH', goodwill)).first,
        '1 07:20 Upper Campus',
      );
    });

    test('puts it before the timed ones that leave later', () {
      expect(
        said(
          plan('TUGWELL', 'UC SOUTH', weekday.add(const Duration(hours: 14))),
        ).take(3),
        [
          '1 14:20 Upper Campus South',
          '10 14:35 Upper Campus South 14:45',
          '1 15:20 Upper Campus South',
        ],
      );
    });

    test('stays on a bus that goes on from its last time', () {
      expect(
        said(plan('MOWBRAY', 'UC NORTH', weekday)).first,
        '5 06:30 Upper Campus North',
      );
      // Not to Tugwell, and an hour there for another one.
      expect(
        said(
          plan('CLAREMONT', 'UC SOUTH', weekday.add(const Duration(hours: 13))),
        ).first,
        '1 13:10 Upper Campus South',
      );
    });

    test('never changes where nobody knows when the bus arrives', () {
      for (final day in [weekday, goodwill, sunday]) {
        for (final from in ['TUGWELL', 'CLAREMONT', 'FHS', 'FOREST HILL']) {
          for (final to in ['UC NORTH', 'UC SOUTH', 'HIDDINGH', 'CLAREMONT']) {
            if (from == to) continue;
            for (final journey in plan(from, to, day)) {
              if (journey.changes > 0) {
                expect(journey.legs.every((l) => l.alight != null), isTrue);
              }
            }
          }
        }
      }
      // By Route 1 to campus, and with its next round: nobody can say.
      expect(plan('TUGWELL', 'CLAREMONT', goodwill), isEmpty);
    });

    test('says nothing where UCT leaves it open', () {
      expect(plan('CLAREMONT', 'UC NORTH', goodwill), isEmpty);
      expect(
        plan('TUGWELL', 'UC NORTH', weekday.add(const Duration(hours: 18))),
        isEmpty,
      );
    });

    test('has the trip of two PDFs once', () {
      final journeys = plan(
        'UC NORTH',
        'CLAREMONT',
        weekday.add(const Duration(hours: 9)),
      );
      expect(said(journeys), [
        '1/5 09:45 Claremont 10:05',
        '1/5 10:45 Claremont 11:05',
      ]);
    });
  });

  test('where buses still go includes the stops without a time', () {
    final reach = jammieReach(
      uctVacation,
      'TUGWELL',
      weekday.add(const Duration(hours: 12, minutes: 1)),
    );
    final campus = {
      for (final stop in reach) stop.name: jammieReachTimes(stop),
    };
    expect(campus['Upper Campus North'], 'Leaves 12:20, no arrival time');
    expect(campus['Upper Campus South'], 'Leaves 12:20, no arrival time');
    expect(campus['Forest Hill'], 'Leaves 12:50, arrives 13:15');
    expect(campus, isNot(contains('Upper Campus')));
    expect(campus, isNot(contains('Tugwell')));

    final holiday = jammieReach(uctVacation, 'TUGWELL', goodwill);
    expect(
      {for (final stop in holiday) stop.name: jammieReachTimes(stop)},
      {
        'Upper Campus': 'Leaves 07:20, no arrival time',
        'Hiddingh': 'Leaves 08:20, arrives 08:45',
      },
    );
  });

  group('A sheet of the term', () {
    ShuttleRoute sheet(
      List<List<String>> rows, {
      String number = '1',
      String name = 'Claremont – South Stop',
    }) => ShuttleRoute(
      id: number,
      number: number,
      name: name,
      notice: '',
      sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
      tabs: [Timetable(label: 'Mon - Fri', gid: '0', rows: rows)],
    );
    final monday = DateTime.utc(2026, 11, 16);
    List<String> at(ShuttleRoute route, String stop) => [
      for (final trip in jammieTrips(route, stop, monday))
        '${trip.time} ${jammieHeading(trip)}',
    ];
    const heads = ['UC SOUTH', 'CLAREMONT', 'TUGWELL'];
    const one = [
      ['08:00', '08:20', '08:30'],
      ['08:40', '09:00', '09:10'],
      ['09:20', '09:40', '09:50'],
    ];

    test('with one bus and both ends in its title goes the same way', () {
      const campus = '08:30 To Upper Campus South';
      expect(at(sheet([heads, ...one]), 'TUGWELL').first, campus);
      // The title can be in the sheet itself.
      expect(
        at(
          sheet([
            ['ROUTE 1: CLAREMONT - SOUTH STOP', '', ''],
            heads,
            ...one,
          ], name: 'Claremont'),
          'TUGWELL',
        ).first,
        campus,
      );
    });

    test('without them, or with two titles, stays open', () {
      for (final name in [
        'Claremont',
        'Claremont – Library',
        'Claremont – Sandown – South Stop',
        'Weekend residence loop',
      ]) {
        expect(
          at(sheet([heads, ...one], name: name), 'TUGWELL').first,
          '08:30 Route 1',
          reason: name,
        );
      }
      expect(
        at(
          sheet([
            ['ROUTE 1: CLAREMONT - NORTH STOP', '', ''],
            heads,
            ...one,
          ]),
          'TUGWELL',
        ).first,
        '08:30 Route 1',
      );
      expect(
        at(sheet([heads, ...one], number: '10 / 17'), 'TUGWELL').first,
        '08:30 Route 10/17',
      );
    });

    test('with several buses under way stays open, and hides none', () {
      final busy = sheet([
        heads,
        for (var at = 480; at < 600; at += 15)
          [
            for (final after in [0, 20, 30])
              clockTime(monday.add(Duration(minutes: at + after))),
          ],
      ]);
      final tugwell = at(busy, 'TUGWELL');
      expect(tugwell.first, '08:30 Route 1');
      // The last ones have no round left to go on to.
      expect(tugwell, hasLength(6));
      expect(tugwell.every((trip) => trip.endsWith('Route 1')), isTrue);
    });

    test('that has the way back too shows no arrival as a departure', () {
      final both = sheet(
        [
          ['TUGWELL', 'KRAMER', 'UC SOUTH'],
          for (var at = 480; at < 600; at += 15)
            [
              for (final after in [0, 9, 16])
                clockTime(monday.add(Duration(minutes: at + after))),
            ],
          ['RETURN', '', ''],
          ['UC SOUTH', 'KRAMER', 'TUGWELL'],
          for (var at = 482; at < 620; at += 15)
            [
              for (final after in [0, 6, 15])
                clockTime(monday.add(Duration(minutes: at + after))),
            ],
        ],
        number: '2',
        name: 'Bremner and Kramer',
      );
      for (final (stop, other) in [
        ('UC SOUTH', 'Tugwell'),
        ('TUGWELL', 'Upper Campus South'),
      ]) {
        // While rounds still begin there; after that nobody knows.
        final morning = jammieTrips(
          both,
          stop,
          monday,
        ).where((trip) => trip.at.hour < 9);
        expect(morning, isNotEmpty);
        expect(morning.map((trip) => trip.destination).toSet(), {other});
      }
    });

    test('knows that the round after midnight is the next one', () {
      final late = sheet([
        heads,
        ['23:00', '23:20', '23:30'],
        ['23:40', '23:55', '00:05'],
        ['00:15', '00:30', '00:40'],
      ]);
      final trip = jammieTrips(
        late,
        'TUGWELL',
        monday,
      ).singleWhere((trip) => trip.time == '00:05');
      expect(trip.destination, 'Upper Campus South');
      expect(clockTime(trip.nextRound!.at), '00:15');
      expect(
        at(late, 'TUGWELL').where((trip) => trip.startsWith('00:40')),
        isEmpty,
      );
    });
  });

  test('one stop under two names is one, also for a saved stop', () async {
    ShuttleRoute named(String id, String stop) => ShuttleRoute(
      id: id,
      number: id,
      name: 'Sample $id',
      notice: '',
      sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
      tabs: [
        Timetable(
          label: 'Mon - Fri',
          gid: '0',
          rows: [
            [stop, 'KRAMER'],
            ['10:0$id', '10:20'],
          ],
        ),
      ],
    );
    final routes = [
      named('1', 'Groote Schuur Res'),
      named('2', 'GSR'),
      named('3', 'Groote Schuur Residence'),
    ];
    expect(journeyStops(routes).map((stop) => stop.name), [
      'Groote Schuur Residence',
      'Kramer',
    ]);
    expect(shuttleStopName('GROOTE SCHUUR RES'), 'Groote Schuur Residence');

    final store = await storeWith(
      routes,
      saved: {
        'jammieStops': ['GROOTE SCHUUR RES', 'GSR', 'KRAMER'],
      },
    );
    expect(recentJammieStops(store), ['GSR', 'KRAMER']);
    expect(
      times(jammieDay(routes, jammieStop(store)!, DateTime.utc(2026, 11, 16))),
      ['10:01', '10:02', '10:03'],
    );
  });

  test('a place that UCT names twice is named once', () {
    expect(shuttleRouteName('Hiddingh/Hiddingh via Tugwell'), 'Hiddingh');
    expect(shuttleRouteName('Hiddingh via Tugwell'), 'Hiddingh via Tugwell');
    expect(shuttleRouteName('Claremont/Sandown'), 'Claremont/Sandown');
    expect(shuttleRouteName('Claremont'), 'Claremont');
  });
}
