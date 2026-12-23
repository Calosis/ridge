import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/portal/student_models.dart' show clockTime;
import 'package:ridge/data/shuttles/shuttle_editions.dart';
import 'package:ridge/data/shuttles/shuttle_journeys.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/shuttles/next_jammie.dart';

import 'support/shuttle_pdf.dart';
import 'support/shuttle_vacation.dart';

/// Of the vacation around New Year.
DateTime day(int month, int day) =>
    DateTime.utc(month == 12 ? 2026 : 2027, month, day);

List<String> times(CampusStore store, String stop, DateTime day) => [
  for (final trip in jammieDay(store.routes, stop, day))
    '${trip.time} ${trip.route.number}',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// An instant: ten o'clock at UCT on 23 December.
  late DateTime now;
  late VacationUct uct;
  setUp(() {
    now = DateTime.utc(2026, 12, 23, 8);
    uct = VacationUct();
  });

  Future<VacationStore> open({
    List<ShuttleRoute>? sheets,
    Map<String, Object>? saved = const {},
  }) async {
    final store = await VacationStore.open(
      uct,
      now: () => now,
      sheets: sheets,
      saved: saved,
    );
    addTearDown(store.dispose);
    return store;
  }

  group('the PDFs', () {
    test('become the timetables of their days, and of no others', () async {
      final store = await open();
      expect(times(store, 'UC NORTH', day(12, 23)), isEmpty);
      await store.syncShuttles();

      expect(times(store, 'UC NORTH', day(12, 23)), [
        '06:51 11',
        '09:46 1',
        '11:01 11',
        '16:46 11',
      ]);
      // A public holiday: Route 11 and the loops say nothing about it. The
      // Saturday after it is one as well.
      for (final holiday in [day(12, 25), day(12, 26), day(1, 1)]) {
        expect(times(store, 'UC NORTH', holiday), ['07:26 1', '12:01 1']);
      }
      expect(times(store, 'UC NORTH', day(12, 27)), [
        '07:26 1',
        '08:01 13/14',
        '09:41 13/14',
        '12:01 1',
        '14:01 13/14',
      ]);
      // The week before has UCT's sheets, and the week after nothing yet.
      expect(times(store, 'UC NORTH', day(12, 20)), hasLength(6));
      expect(times(store, 'UC NORTH', day(1, 10)), hasLength(5));
      expect(times(store, 'UC NORTH', day(1, 11)), isEmpty);

      final counts = store.routes.first.on(day(12, 23));
      expect(counts.isPdf, isTrue);
      expect(counts.sourceUrl, 'https://uct.ac.za/media/1');
      expect(jammieDateRange(counts.dates!), '21 December to 10 January');
    });

    test('are asked for once, two at a time, and again a day later', () async {
      final store = await open();
      await Future.wait([store.syncShuttles(), store.syncShuttles()]);
      expect(uct.asked.toSet(), {'1', '11', '13'});
      expect(uct.asked, hasLength(3));
      expect(uct.together, 2);

      now = now.add(const Duration(hours: 5));
      await store.syncShuttles();
      expect(uct.asked, hasLength(3));

      now = now.add(const Duration(hours: 20));
      await store.syncShuttles();
      expect(uct.asked, hasLength(6));
      // The student wants to know now, but UCT needs no asking every second.
      now = now.add(const Duration(hours: 1));
      await store.syncShuttles(force: true);
      expect(uct.asked, hasLength(9));
      await store.syncShuttles(force: true);
      expect(uct.asked, hasLength(9));
    });

    test('are kept, and work without a network', () async {
      final first = await open();
      await first.syncShuttles();
      final wanted = times(first, 'TUGWELL', day(12, 24));
      expect(wanted, isNotEmpty);
      final ends = first.routes.first.on(day(12, 24)).ends;
      expect(ends, {'CLAREMONT', 'UC SOUTH'});

      uct.down = true;
      now = now.add(const Duration(days: 1));
      final second = await open(saved: null);
      expect(times(second, 'TUGWELL', day(12, 24)), wanted);
      expect(second.routes.first.on(day(12, 24)).ends, ends);
      await second.syncShuttles();
      expect(times(second, 'TUGWELL', day(12, 24)), wanted);
      expect(second.shuttleTrouble, isNotNull);
    });

    test('go when UCT’s page no longer links to them', () async {
      final store = await open();
      await store.syncShuttles();
      uct.page = vacationPage({
        'Route 11: Obz Square via FHS $vacationWords': '11',
      });
      now = now.add(const Duration(days: 2));
      await store.syncShuttles();
      expect(times(store, 'UC NORTH', day(12, 28)), [
        '06:51 11',
        '11:01 11',
        '16:46 11',
      ]);
      // The phone has forgotten them too.
      final next = await open(saved: null);
      expect(next.routes.first.editions, isEmpty);
    });

    test('are read again when the page links to another file', () async {
      final store = await open();
      await store.syncShuttles();
      uct
        ..files['2'] = routeElevenPdf().build()
        ..page = vacationPage({
          'Route 11: Obz Square via FHS $vacationWords': '2',
        })
        ..asked.clear();
      now = now.add(const Duration(days: 1, hours: 1));
      await store.syncShuttles();
      expect(uct.asked, ['2']);
      final route = store.routes.firstWhere((route) => route.number == '11');
      expect(route.on(day(12, 24)).sourceUrl, endsWith('/2'));
      expect(route.favoriteId, 'route:4');
    });

    test('take their times along when a new file is not understood', () async {
      final store = await open();
      await store.syncShuttles();
      expect(times(store, 'CLAREMONT', day(12, 28)), isNotEmpty);
      uct.files['1'] = (routeOnePdf()..line('No shuttles on 28 December'))
          .build();
      now = now.add(const Duration(days: 2));
      await store.syncShuttles();
      expect(times(store, 'CLAREMONT', day(12, 28)), isEmpty);
      expect(store.routes.first.covers(day(12, 28)), isFalse);
      // The others go on.
      expect(times(store, 'UC NORTH', day(12, 28)), isNotEmpty);
      expect(
        jammieUnread(
          store.routes,
          store.jammieSheets,
          day(12, 28),
        ).map((sheet) => sheet.title),
        ['Route 1: Claremont'],
      );
    });

    test('stay when UCT’s site is out of order', () async {
      final store = await open();
      await store.syncShuttles();
      uct.files.clear();
      now = now.add(const Duration(days: 2));
      await store.syncShuttles();
      expect(times(store, 'CLAREMONT', day(12, 28)), isNotEmpty);
      expect(store.shuttleTrouble, isNotNull);
    });

    test('of more than two megabytes are left alone', () async {
      uct.files['1'] = pdfFile('q Q', objects: ['(${'x' * 2100000})']);
      final store = await open();
      await store.syncShuttles();
      expect(store.routes.first.covers(day(12, 23)), isFalse);
      expect(store.routes[1].covers(day(12, 23)), isTrue);
    });

    test('that come in twos for one route are left to the student', () async {
      uct.page = vacationPage({'Route 1: Claremont $vacationWords': '1 11'});
      final store = await open();
      await store.syncShuttles();
      expect(store.routes.first.covers(day(12, 23)), isFalse);
      expect(
        jammieUnread(store.routes, store.jammieSheets, day(12, 23)),
        hasLength(2),
      );
      expect(uct.asked, isEmpty);
    });

    test('are not asked for while UCT’s sheets have the times', () async {
      final store = await open(
        sheets: termSheets(dates: '14 DECEMBER 2026 - 31 JANUARY 2027'),
      );
      await store.syncShuttles();
      expect(uct.pages, 0);
      expect(uct.asked, isEmpty);
    });

    test('give a visitor times, for as long as they are valid', () async {
      final store = await open(sheets: []);
      await store.syncShuttles();
      expect(
        store.routes.map((route) => (route.id, route.number, route.name)),
        [
          ('uct-1', '1', 'Claremont'),
          ('uct-11', '11', 'Obz Square via FHS'),
          ('uct-13-14', '13/14', 'Residence loops'),
        ],
      );
      expect(times(store, 'UC NORTH', day(12, 25)), ['07:26 1', '12:01 1']);

      now = DateTime.utc(2027, 1, 11, 8);
      final later = await open(sheets: [], saved: null);
      expect(later.routes, isEmpty);
    });

    test('for 13 and 14 together serve two sheets', () async {
      final loops = termSheets()[2];
      final store = await open(
        sheets: [
          for (final number in ['13', '14'])
            ShuttleRoute(
              id: number,
              number: number,
              name: 'Loop $number',
              notice: loops.notice,
              sourceUrl: loops.sourceUrl,
              tabs: loops.tabs,
            ),
        ],
      );
      await store.syncShuttles();
      final board = jammieBoard(
        store.routes,
        'UC NORTH',
        DateTime.utc(2026, 12, 27, 7),
      );
      expect(board.trips.map((trip) => trip.time), contains('09:41'));
      expect(board.outOfPeriod, isEmpty);
    });
  });

  group('a saved route', () {
    test('has one id as a sheet and as a PDF', () async {
      final store = await open(
        saved: {
          'favorites': ['route:0', 'route:6'],
        },
      );
      final before = [for (final route in store.routes) route.favoriteId];
      await store.syncShuttles();
      expect([for (final route in store.routes) route.favoriteId], before);
      for (final trip in jammieDay(store.routes, 'TUGWELL', day(12, 27))) {
        expect(before, contains(trip.route.favoriteId));
      }
      expect(
        store.isFavorite(store.routes.first.on(day(12, 23)).favoriteId),
        isTrue,
      );
    });

    test('keeps the id of the sheet when only the PDF is left', () async {
      final store = await open();
      await store.syncShuttles();
      store.routes = [];
      expect([for (final route in store.routes) route.id], ['0', '4', '6']);
      // Also after a start of Ridge without the sheets.
      final next = await open(sheets: [], saved: null);
      expect([for (final route in next.routes) route.id], ['0', '4', '6']);
    });

    test('of a visitor keeps its id when the sheets arrive', () async {
      final visitor = await open(sheets: []);
      await visitor.syncShuttles();
      await visitor.toggleFavorite(visitor.routes.first.favoriteId);
      expect(visitor.favorites, {'route:uct-1'});

      // They sign in, and UCT's guide lists its sheets.
      uct.sheets = true;
      final student = await open(sheets: [], saved: null);
      student.content.guides['23012'] = [
        for (final number in ['1', '9', '11/12'])
          GuideItem.fromJson({
            'itemNo': 'item$number',
            'desc': '$number. Sample',
            'htmlContent':
                '<iframe src="https://docs.google.com/spreadsheets/d/e/'
                'sample${number.length}$number/pubhtml"></iframe>',
          }, menuId: '23012'),
      ];
      await student.guide();
      expect(
        [for (final route in student.routes) (route.number, route.favoriteId)],
        [
          ('1', 'route:uct-1'),
          ('9', 'route:pgitem9'),
          ('11/12', 'route:uct-11'),
          ('13/14', 'route:uct-13-14'),
        ],
      );
      expect(student.isFavorite(student.routes.first.favoriteId), isTrue);
    });

    test('never shares its id with another', () async {
      uct
        ..files['14'] = pdfFile('q Q')
        ..page = vacationPage({
          'Route 13: One loop $vacationWords': '13',
          'Route 14: Other loop $vacationWords': '14',
        });
      for (final sheets in [termSheets(), <ShuttleRoute>[]]) {
        final store = await open(sheets: termSheets());
        store.routes = sheets;
        await store.syncShuttles();
        final ids = [for (final route in store.routes) route.id];
        expect(ids.toSet(), hasLength(ids.length));
        expect(ids, contains('6'));
      }
    });

    test('stays when its PDF is refused, with or without a sheet', () async {
      uct.files['1'] = pdfFile('q Q');
      for (final sheets in [termSheets(), <ShuttleRoute>[]]) {
        final store = await open(sheets: sheets);
        await store.syncShuttles();
        final route = store.routes.firstWhere((route) => route.number == '1');
        expect(route.covers(day(12, 23)), isFalse);
        expect(route.on(day(12, 23)).sourceUrl, 'https://uct.ac.za/media/1');
        expect(
          jammieSheetDates(route, day(12, 23))!.contains(day(12, 23)),
          isTrue,
        );
      }
    });
  });

  group('a day', () {
    ShuttleRoute edition(DateTime start, DateTime end, {bool read = true}) =>
        ShuttleRoute(
          id: '0',
          number: '1',
          name: 'Claremont',
          notice: '',
          sourceUrl: 'https://uct.ac.za/media/${start.day}-${end.day}',
          tabs: read ? termSheets().first.tabs : const [],
          dates: ShuttleServicePeriod(start, end),
        );

    test('goes by the dates that begin last, and then by the shorter', () {
      final weeks = edition(day(12, 21), day(1, 10));
      final days = edition(day(12, 24), day(12, 28));
      final short = edition(day(12, 21), day(12, 22));
      for (final editions in [
        [weeks, days, short],
        [short, days, weeks],
      ]) {
        final route = termSheets().first.withEditions(editions);
        expect(route.on(day(12, 20)), route);
        expect(route.on(day(12, 21)), short);
        expect(route.on(day(12, 23)), weeks);
        expect(route.on(day(12, 24)), days);
        expect(route.on(day(12, 29)), weeks);
        expect(route.on(day(1, 11)), route);
        expect(route.covers(day(1, 11)), isFalse);
      }
    });

    test('stays with UCT’s sheet when a PDF has the same dates', () {
      final route = termSheets(dates: '21 DECEMBER 2026 - 10 JANUARY 2027')
          .first
          .withEditions([edition(day(12, 21), day(1, 10))]);
      expect(route.on(day(12, 23)), route);
    });

    test('with a PDF that Ridge cannot read has no times at all', () {
      for (final dates in ['', '14 - 20 DECEMBER 2026']) {
        final route = termSheets(dates: dates).first
            .withEditions([edition(day(12, 21), day(1, 10), read: false)]);
        expect(route.covers(day(12, 23)), isFalse);
        expect(jammieTrips(route, 'UC SOUTH', day(12, 23)), isEmpty);
        expect(
          jammieDateRange(jammieSheetDates(route, day(12, 23))!),
          '21 December to 10 January',
        );
      }
    });

    test('in the term goes back to the sheet by itself', () {
      final route = termSheets(dates: '11 - 31 JANUARY 2027').first
          .withEditions([edition(day(12, 21), day(1, 10))]);
      expect(route.on(day(1, 10)).isPdf, isTrue);
      expect(route.on(day(1, 11)).isPdf, isFalse);
      expect(route.covers(day(1, 11)), isTrue);
    });
  });

  test('the planner, the board and the summary go by the PDFs', () async {
    final store = await open(
      saved: {
        'jammieStops': ['UC NORTH'],
      },
    );
    await store.syncShuttles();
    final at = DateTime.utc(2026, 12, 23, 9, 30);
    final [first, ...] = planShuttleJourneys(
      routes: store.routes,
      origins: {'UC NORTH'},
      destinations: {'FOREST HILL'},
      after: at,
    );
    expect(first.legs.single.run.route.isPdf, isTrue);
    expect(clockTime(first.departure), '09:46');

    final look = jammieLook(store, at);
    expect(look.standing, JammieStanding.leaving);
    expect(look.trips.first.fromPdf, isTrue);
    expect(look.trips.first.destination, 'Tugwell');
    expect(look.unread, isEmpty);

    // Route 11 lists nothing for public holidays, so nobody knows.
    final holiday = jammieBoard(
      store.routes,
      'UC NORTH',
      DateTime.utc(2026, 12, 25, 6),
    );
    expect(holiday.trips.first.time, '07:26');
    expect(holiday.unlisted.map((route) => route.number), ['11', '13/14']);

    expect(
      jammieLook(store, DateTime.utc(2026, 12, 23, 20)).standing,
      JammieStanding.gone,
    );
    expect(
      jammieLook(store, DateTime.utc(2027, 1, 11, 9)).standing,
      JammieStanding.otherDates,
    );
  });

  test('the summary knows what it cannot say', () async {
    uct.files['11'] = pdfFile('q Q');
    final at = DateTime.utc(2026, 12, 23, 9, 30);
    final store = await open(
      saved: {
        'jammieStops': ['OBZ SQUARE'],
      },
    );
    await store.syncShuttles();
    expect(jammieLook(store, at).standing, JammieStanding.onlyPdf);
    expect(jammieLook(store, at).unread.single.title, startsWith('Route 11'));

    await setJammieStop(store, 'CLAREMONT');
    expect(jammieLook(store, at).standing, JammieStanding.leaving);
    expect(jammieLook(store, at).unread, hasLength(1));

    final visitor = await open(sheets: []);
    expect(jammieLook(visitor, at).standing, JammieStanding.noTimes);
    await visitor.syncShuttles();
    expect(jammieLook(visitor, at).standing, JammieStanding.noStop);
  });
}
