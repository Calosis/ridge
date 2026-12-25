import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/data/campus_info/academic_dates.dart';
import 'package:ridge/data/campus_info/campus_events.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/campus_info/campus_words.dart' show shortLibraryName;
import 'package:ridge/data/campus_info/library_hours.dart';
import 'package:ridge/data/campus_info/open_libraries.dart' show LibrariesNow;
import 'package:ridge/data/campus_info/usual_hours.dart';
import 'package:ridge/data/campus_info/year_way.dart';
import 'package:ridge/features/shuttles/jammie_notes.dart' show jammieAdvice;
import 'package:ridge/features/today/coming_words.dart';
import 'package:ridge/features/today/today_facts.dart';
import 'package:ridge/features/today/today_forecast.dart';
import 'package:ridge/features/today/today_libraries.dart';

import 'support/campus_info_fixtures.dart';
import 'support/today_fixtures.dart';

void main() {
  /// What was read at [read] says this at [at].
  Future<TodayFacts> facts(DateTime at, {DateTime? read}) async {
    final live = todayLive(read ?? at);
    addTearDown(live.dispose);
    await readCampusInfo(live, libraryEvents: false);
    return TodayFacts.of(live, at);
  }

  final vacation = DateTime.utc(2026, 12, 22, 14, 5);

  group('The way to the next big date', () {
    test('leads through a vacation to the first day of the quarter', () async {
      final way = (await facts(vacation)).way!;
      expect(way.until.kind, AcademicKind.quarter);
      expect(way.until.first, DateTime.utc(2027, 2, 8));
      expect(way.first, DateTime.utc(2026, 12, 19));
      expect(way.days(vacation), 48);
    });

    test('leads to the next part of the year in term', () async {
      final day = DateTime.utc(2026, 10, 20, 10);
      final way = (await facts(day)).way!;
      expect(way.until.kind, AcademicKind.exams);
      expect(way.until.first, DateTime.utc(2026, 11, 2));
      expect(way.days(day), 13);
    });

    test('is never counted to a public holiday, nor names one', () async {
      final day = DateTime.utc(2026, 12, 14, 10);
      final found = await facts(day);
      expect(found.way!.until.kind, isNot(AcademicKind.holiday));
      expect(
        found.way!.stops.map((stop) => stop.kind),
        isNot(contains(AcademicKind.holiday)),
      );
      expect(found.holidays.single.name, 'Day of Reconciliation');
    });

    test('runs from its first day to the last', () {
      AcademicDate date(DateTime day) => AcademicDate(
        name: '1st quarter',
        kind: AcademicKind.quarter,
        first: day,
        last: day,
      );
      final first = DateTime.utc(2026, 12, 19), day = DateTime.utc(2027, 2, 8);
      final way = YearWay(until: date(day), first: first);
      expect(way.gone(first), 0);
      expect(way.gone(DateTime.utc(2027, 1, 13, 12)), .5);
      expect(way.gone(DateTime.utc(2027, 3)), 1);
      expect(YearWay(until: date(day), first: day).gone(day), 1);
      expect(YearWay(until: date(day)).gone(first), isNull);
    });
  });

  test('An old copy says nothing', () async {
    final found = await facts(
      vacation,
      read: vacation.subtract(const Duration(days: 200)),
    );
    expect(found.year, isNull);
    expect(found.way, isNull);
    expect(found.libraries, isNull);
    expect(found.gym, isNull);
    expect(found.events, isEmpty);
    expect(found.holidays, isEmpty);
    expect(found.quarter, isNull);
    expect(found.guide, isNull);
  });

  test('Hours of the day before yesterday are gone, dates stay', () async {
    final found = await facts(
      vacation,
      read: vacation.subtract(const Duration(days: 2)),
    );
    expect(found.libraries, isNull);
    expect(found.gym, isNull);
    expect(found.way, isNotNull);
    expect(found.events.map((event) => event.title), [
      'Ethics at lunchtime',
      'Summer school open evening',
    ]);
  });

  test('Without any answer there is nothing at all', () {
    final live = silentLive();
    addTearDown(live.dispose);
    final found = TodayFacts.of(live, vacation);
    expect(found.year, isNull);
    expect(found.libraries, isNull);
    expect(found.events, isEmpty);
  });

  test('Two holidays in a row are one break, and a far one waits', () async {
    expect((await facts(vacation)).holidays.map((date) => date.name), [
      'Christmas Day',
      'Day of Goodwill',
    ]);
    expect((await facts(DateTime.utc(2026, 11, 20, 10))).holidays, isEmpty);
  });

  test('A week counts from the Monday of its quarter', () {
    final year = AcademicYear(
      terms: [
        AcademicDate(
          name: '4th quarter',
          kind: AcademicKind.quarter,
          first: DateTime.utc(2026, 9, 16),
          last: DateTime.utc(2026, 10, 23),
        ),
      ],
    );
    QuarterWeek? at(int month, int day) =>
        QuarterWeek.at(year, DateTime.utc(2026, month, day, 9));
    expect((at(9, 16)!.week, at(9, 16)!.of), (1, 6));
    expect(at(9, 21)!.week, 2);
    expect(at(10, 23)!.week, 6);
    expect(at(9, 15), isNull);
    expect(at(10, 24), isNull);
  });

  test('A guide is only there while UCT’s dates ask for it', () {
    GuideHint? at(AcademicKind kind, String name, int days) {
      final now = DateTime.utc(2027, 2, 10, 9);
      final first = DateTime.utc(2027, 2, 10).add(Duration(days: days));
      return guideFor(
        AcademicYear(
          terms: [
            AcademicDate(
              name: name,
              kind: kind,
              first: first,
              last: first.add(const Duration(days: 10)),
            ),
          ],
        ),
        now,
      );
    }

    expect(at(AcademicKind.quarter, '1st quarter', -3)!.topic, 'courses');
    expect(at(AcademicKind.quarter, '2nd quarter', -3), isNull);
    expect(at(AcademicKind.quarter, '1st quarter', 3), isNull);
    expect(at(AcademicKind.registration, 'Registration', 5)!.topic, 'parking');
    expect(at(AcademicKind.exams, 'Exams', 2)!.topic, 'exams');
    expect(at(AcademicKind.exams, 'Exams', 13), isNull);
    expect(at(AcademicKind.exams, 'Exams', -12), isNull);
    expect(at(AcademicKind.vacation, 'Vacation', 0), isNull);
  });

  group('The gym', () {
    UsualHours line(String period, String days, String time) =>
        UsualHours(period: period, days: days, time: time);
    final hours = [
      line('Term time', 'Monday - Friday', '06:00 - 20:00'),
      line('Term time', 'Saturday', '09:00 - 13:00'),
    ];
    late AcademicYear year;
    setUpAll(() async {
      year = (await facts(vacation)).year!;
    });

    test('has usual hours on an ordinary day', () {
      final gym = GymToday.of(hours, DateTime.utc(2026, 10, 20, 10), year)!;
      expect(gym.time, '06:00 - 20:00');
      expect(gym.until, 'until 20:00');
      expect(gym.runs(DateTime.utc(2026, 10, 20, 5, 59)), isFalse);
      expect(gym.runs(DateTime.utc(2026, 10, 20, 6)), isTrue);
      expect(gym.runs(DateTime.utc(2026, 10, 20, 19, 59)), isTrue);
      expect(gym.runs(DateTime.utc(2026, 10, 20, 20)), isFalse);
      final sunday = DateTime.utc(2026, 10, 25, 10);
      expect(GymToday.of(hours, sunday, year), isNull);
    });

    test('says nothing for a day that its page does not name', () {
      final christmas = DateTime.utc(2026, 12, 25, 10);
      expect(GymToday.of(hours, vacation, year), isNull);
      expect(GymToday.of(hours, christmas, year), isNull);
      final all = [
        ...hours,
        line('Vacations', 'Monday - Friday', '08:00 - 16:00'),
        line('', 'Public holidays', '09:00 - 12:00'),
      ];
      expect(GymToday.of(all, vacation, year)!.time, '08:00 - 16:00');
      final heritage = DateTime.utc(2026, 9, 24, 10);
      expect(GymToday.of(all, heritage, year)!.time, '09:00 - 12:00');
      // A public holiday in the vacation: the page speaks of one or the other.
      expect(GymToday.of(all, christmas, year), isNull);
      // And those of a vacation are not taken for a day in term.
      final term = DateTime.utc(2026, 10, 20, 10);
      expect(GymToday.of(all, term, year)!.time, '06:00 - 20:00');
    });

    test('says nothing while nobody knows what kind of day it is', () {
      expect(GymToday.of(hours, DateTime.utc(2026, 10, 20, 10), null), isNull);
    });
  });

  group('Which libraries are open', () {
    LibraryHours hours(
      List<String> monday, {
      List<String> names = const [],
      Map<int, int> rooms = const {},
    }) => libraryHoursSource.parse(
      reply(
        libraryFeed([
          for (final (i, words) in monday.indexed) ...[
            feedPlace(
              i + 1,
              names.elementAtOrNull(i) ?? 'Library ${i + 1}',
              usual: [words, for (var i = 0; i < 6; i++) '8:30am-5pm'],
            ),
            for (var room = 0; room < (rooms[i + 1] ?? 0); room++)
              feedPlace(
                100 * (i + 1) + room,
                'Room $room',
                parent: i + 1,
                usual: List.filled(7, '9am-5pm'),
              ),
          ],
        ]),
      ),
    );
    final monday = DateTime.utc(2027, 3, 15, 10);
    LibrariesToday at(List<String> day, [int hour = 10, int minute = 0]) =>
        LibrariesToday.of(hours(day), DateTime.utc(2027, 3, 15, hour, minute))!;
    (String, String) words(LibrariesToday found) => (found.title, found.detail);

    test('one leads, and the others follow by the hour they close', () {
      final found = at(['8am-10pm', '8am-6pm', '8am-10pm', 'closed']);
      expect(words(found), ('Library 1', 'Open until 22:00'));
      expect(found.isOpen, isTrue);
      expect(found.others.map((group) => (group.time, group.names.join())), [
        ('22:00', 'Library 3'),
        ('18:00', 'Library 2'),
      ]);
    });

    test('the one on the student’s campus leads, then the biggest', () {
      final all = hours(
        ['8am-10pm', '8am-9pm', '8am-6pm', 'closed'],
        rooms: {2: 3, 3: 1, 4: 5},
      );
      String lead([String? onCampus]) => LibrariesToday.of(
        all,
        monday,
        leads: onCampus == null ? null : (library) => library.name == onCampus,
      )!.title;
      expect(lead(), 'Library 2');
      expect(lead('Library 1'), 'Library 1');
      // The only one there is closed, so it cannot be the answer.
      expect(lead('Library 4'), 'Library 2');
    });

    test('how long is left only counts in the last two hours', () {
      expect(at(['8am-6pm'], 15, 59).detail, 'Open until 18:00');
      expect(at(['8am-6pm'], 16).detail, 'Open until 18:00, 2 hr left');
      expect(at(['8am-6pm'], 16, 25).detail, endsWith(', 1 hr 35 min left'));
      expect(at(['8am-6pm'], 17, 20).detail, 'Open until 18:00, 40 min left');
    });

    test('one hour for all of them is one sentence', () {
      final found = at(List.filled(8, '8am-5pm'));
      expect(words(found), ('Library 1', 'Open until 17:00'));
      expect(found.note, 'All eight are open until 17:00');
      expect(found.others, isEmpty);
      // One has not said, or is closed: then it is not all of them.
      for (final other in ['', 'closed']) {
        expect(
          at([...List.filled(4, '8am-5pm'), other]).note,
          'Four libraries are open until 17:00',
        );
      }
    });

    test('none, and which opens first', () {
      final found = at(['closed', '11am-6pm', '12pm-6pm']);
      expect(found.title, 'All closed');
      expect(found.detail, contains('11:00'));
      expect(found.isOpen, isFalse);
      // On a Monday, when they usually open.
      final day = at(['closed', 'closed']);
      expect(day.title, 'UCT libraries are closed today');
      expect(day.detail, contains('tomorrow at 08:30'));
      expect(day.unusual, isTrue);
    });

    test('closed libraries stay closed when a room inside is open', () {
      final hours = libraryHoursSource.parse(
        reply(libraryFeed(roomsEveningPlaces()), checkedAt: roomsEvening),
      );
      final late = LibrariesToday.of(hours, roomsEvening)!;
      expect(words(late), ('Closed now', 'They open tomorrow at 08:30'));
      expect(late.note, 'You can still study until midnight in 3 rooms.');
      expect(late.isOpen, isFalse);

      final after = LibrariesToday.of(hours, DateTime.utc(2026, 12, 24, 0, 8))!;
      expect(words(after), ('All closed', 'They open at 08:30'));
      expect(after.note, 'Libraries close at 12:30 today');
      // The page of the libraries never says anything else.
      for (final now in [roomsEvening, DateTime.utc(2026, 12, 24, 0, 8)]) {
        final page = LibrariesNow.of(hours, now);
        final home = LibrariesToday.of(hours, now)!;
        expect((page.title, page.isOpen), (home.title, home.isOpen));
      }
    });

    test('never that all are closed when one has not said', () {
      expect(LibrariesToday.of(hours(['closed', '']), monday), isNull);
    });

    test('one that stays open does not close at midnight', () {
      final found = LibrariesToday.of(
        libraryHoursSource.parse(
          reply(
            libraryFeed([
              feedPlace(1, 'Library 1', usual: List.filled(7, '8am-9pm')),
              feedPlace(2, 'Library 2', usual: List.filled(7, '24')),
              feedPlace(3, 'Library 3', usual: List.filled(7, '8am-12am')),
            ]),
          ),
        ),
        monday,
      )!;
      expect(found.others.map((group) => (group.time, group.names.single)), [
        ('24 hours', 'Library 2'),
        ('midnight', 'Library 3'),
      ]);
      // The day after it opens in the morning again.
      expect(at(['24']).detail, 'Open until midnight');
    });

    test('three hours at most, and the rest is earlier', () {
      final found = at([
        '8am-11pm', '8am-10pm', '8am-9pm', '8am-8pm', '8am-7pm', //
      ]);
      expect(found.others.map((group) => (group.time, group.names.length)), [
        ('22:00', 1),
        ('21:00', 1),
        ('Earlier', 2),
      ]);
    });

    test('a name loses what all of them are called', () {
      for (final (name, short) in [
        ('Bolus Music Library', 'Music'),
        ('Mthatha Building Health Sciences Library', 'Health Sciences'),
        ('Main Library', 'Main'),
        ('Jagger Reading Room', 'Jagger Reading Room'),
      ]) {
        expect(shortLibraryName(name), short);
      }
    });
  });

  group('The next dates', () {
    DateTime day(int day) => DateTime.utc(2026, 12, day);
    ComingDate holiday(int at) =>
        ComingHoliday(day(at), 'Holiday $at', last: day(at));
    ComingDate exam(int at) =>
        ComingOther(day(at), 'Exam $at', detail: '09:00', source: at);
    ComingDate event(int at) => ComingEvent(
      CampusEvent(
        title: 'Event $at',
        page: Uri.parse('https://uct.ac.za/events/$at'),
        first: day(at),
        last: day(at),
      ),
    );
    List<String> titles(List<ComingDate> dates) => [
      for (final date in dates) date.title,
    ];

    test('stand in the order of their days', () {
      expect(titles(nextDates([exam(9), event(3), holiday(5)])), [
        'Event 3',
        'Holiday 5',
        'Exam 9',
      ]);
      expect(nextDates([]), isEmpty);
    });

    test('are few, and an event never pushes out an exam', () {
      expect(
        titles(
          nextDates([
            event(1),
            event(2),
            exam(9),
            exam(10),
            exam(11),
            exam(12),
          ]),
        ),
        ['Exam 9', 'Exam 10', 'Exam 11', 'Exam 12'],
      );
      expect(titles(nextDates([event(1), event(2), exam(9)], most: 2)), [
        'Event 1',
        'Exam 9',
      ]);
    });
  });

  group('An event of many days', () {
    final now = DateTime.utc(2026, 12, 22, 14);
    ComingEvent between(DateTime first, DateTime last, {String summary = ''}) =>
        ComingEvent(
          CampusEvent(
            title: 'Something',
            page: Uri.parse('https://uct.ac.za/events/something'),
            first: first,
            last: last,
            place: 'Room 1',
            summary: summary,
          ),
        );

    test('is on until its last day, such as an exhibition', () {
      expect(
        ComingWords.of(
          between(DateTime.utc(2027, 1, 18), DateTime.utc(2027, 2, 26)),
          now,
        ).detail,
        'Until 26 February · Room 1',
      );
    });

    test('is only its next day when it is a series', () {
      // As UCT's list has a monthly talk: the next one, and the very last.
      final talk = between(
        DateTime.utc(2027, 1, 5),
        DateTime.utc(2027, 12, 7),
        summary: 'Join us the first Tuesday of every month.',
      );
      final words = ComingWords.of(talk, now);
      expect((words.day, words.detail), ('Tuesday', 'Room 1'));
    });

    test('is only its next day when nobody has said what it is', () {
      final course = between(
        DateTime.utc(2027, 1, 5),
        DateTime.utc(2027, 11, 12),
      );
      expect(ComingWords.of(course, now).detail, 'Room 1');
    });
  });

  test('The Jammie’s new timetables come from UCT’s own page', () async {
    final live = todayLive(vacation);
    addTearDown(live.dispose);
    await live.feed(jammieAdvice).open();
    final sheets = live.feed(jammieAdvice).value.valueOrNull!.sheets;
    expect(sheets.map((sheet) => sheet.numbers), [
      {'1'},
      {'9A'},
    ]);
  });

  group('The one thing about the next hours', () {
    List<CampusHour> day(
      List<double> warmth, {
      Map<int, HourRain> rain = const {},
      Map<int, int> wind = const {},
    }) => [
      for (final (i, temperature) in warmth.indexed)
        CampusHour(
          time: DateTime.utc(2026, 10, 20, 9 + i),
          temperature: temperature,
          kind: CampusWeatherKind.clear,
          rain: rain[i] ?? HourRain.dry,
          wind: wind[i] ?? 15,
        ),
    ];

    test('is rain first', () {
      const warm = [16.0, 18.0, 22.0, 21.0];
      const wet = HourRain.rain;
      expect(
        forecastWords(day(warm, rain: {2: wet, 3: wet}, wind: {1: 60})),
        allOf(startsWith('Rain'), contains('from about 11:00')),
      );
      expect(
        forecastWords(day(warm, rain: {0: wet, 1: wet})),
        allOf(startsWith('Rain'), contains('until about 11:00')),
      );
      expect(
        forecastWords(day(warm, rain: {for (var i = 0; i < 4; i++) i: wet})),
        allOf(startsWith('Rain'), contains('until after 12:00')),
      );
      expect(forecastWords(day(warm)), 'Dry, up to 22° at 11:00');
    });

    test('then strong wind', () {
      const flat = [16.0, 18.0, 22.0];
      expect(
        forecastWords(day(flat, wind: {1: strongWind})),
        allOf(startsWith('Strong wind'), contains('10:00')),
      );
      expect(
        forecastWords(day(flat, wind: {0: 50})),
        allOf(startsWith('Strong wind'), contains('50 km/h')),
      );
    });

    test('then how warm it gets', () {
      expect(forecastWords(day([24, 20, 17])), 'Dry, down to 17° by 11:00');
      expect(
        forecastWords(day([18, 18.4, 18])),
        allOf(startsWith('Dry'), contains('18°')),
      );
    });
  });
}
