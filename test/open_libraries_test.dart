import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/campus_info/campus_words.dart';
import 'package:ridge/data/campus_info/library_hours.dart';
import 'package:ridge/data/campus_info/open_libraries.dart';

import 'support/campus_info_fixtures.dart';

void main() {
  LibraryHours read(List<Map<String, Object?>> places, DateTime at) =>
      parseLibraryHours(reply(libraryFeed(places), checkedAt: at));
  final vacation = read(vacationPlaces(), vacationEvening);
  final exams = read(examPlaces(), examAfternoon);
  final rooms = read(roomsEveningPlaces(), roomsEvening);
  DateTime december(int day, [int hour = 12, int minute = 0]) =>
      DateTime.utc(2026, 12, day, hour, minute);
  DateTime may(int day, [int hour = 12, int minute = 0]) =>
      DateTime.utc(2027, 5, day, hour, minute);

  /// "title: hours = names; hours = names", one line for each part.
  List<String> parts(LibraryHours hours, DateTime day, {DateTime? now}) => [
    for (final part in libraryParts(
      hours,
      DateTime.utc(day.year, day.month, day.day),
      now: now,
    ))
      '${part.title}: ${[for (final group in part.groups) '${group.hours} = ${group.places.map((place) => libraryRowName(place.name)).join(', ')}'].join('; ')}',
  ];
  (String, String, bool) answer(LibraryHours hours, DateTime now) {
    final answer = LibrariesNow.of(hours, now);
    return (answer.title, answer.detail, answer.isOpen);
  }

  group('the answer', () {
    test('says until when, and where', () {
      expect(answer(exams, examAfternoon), (
        'Open until 02:00',
        'Main Library. Four others close earlier.',
        true,
      ));
      expect(answer(exams, may(15, 12, 30)), (
        'Open until 22:00',
        'Main Library. Two others close earlier.',
        true,
      ));
      expect(answer(vacation, december(23, 13)), (
        'Open until 17:00',
        'Seven libraries',
        true,
      ));
      expect(answer(vacation, december(23, 11)), (
        'Open until 17:00',
        'Seven libraries. One other closes earlier.',
        true,
      ));
    });

    test('says when the first opens if none is open', () {
      expect(answer(vacation, vacationEvening), (
        'All closed',
        'Open tomorrow from 08:30',
        false,
      ));
      expect(answer(vacation, december(23, 7)), (
        'All closed',
        'Open today from 08:30',
        false,
      ));
      expect(answer(vacation, december(24, 18)), (
        'All closed',
        'UCT hasn’t said when they open again.',
        false,
      ));
    });

    test('a room that is still open does not make its library open', () {
      // 23 December, 23:08: every library closed at five or before.
      expect(answer(rooms, roomsEvening), (
        'Closed now',
        'You can still study until midnight in 3 rooms.',
        false,
      ));
      // At 18:30 a fourth room is open, but not for as long.
      expect(answer(rooms, december(23, 18, 30)), answer(rooms, roomsEvening));
      expect(answer(rooms, december(23, 16)).$1, 'Open until 17:00');
    });

    test('after midnight the rooms are closed too, if UCT says so', () {
      expect(answer(rooms, december(24, 0)), (
        'All closed',
        'Open today from 08:30',
        false,
      ));
      expect(answer(rooms, december(24, 0, 8)), answer(rooms, december(24, 0)));
    });

    test('a room that goes on after midnight says so', () {
      // The Main Library closes at 02:00 and opens again at 08:00.
      final all = read([
        for (final place in examPlaces())
          if (place['lid'] != 7) place,
      ], examAfternoon);
      expect(answer(all, may(14, 2, 30)), (
        'Closed now',
        'You can still study all night in Night Study Hall, Main Library.',
        false,
      ));
      expect(
        answer(exams, may(14, 2, 30)).$1,
        'Six of seven closed',
        reason: 'one has not said',
      );
      expect(
        answer(exams, may(16, 9)).$2,
        'You can study day and night in Night Study Hall, Main Library.',
      );
      String until(DateTime until, DateTime now) =>
          untilWords(LibraryOpen(until: until), now);
      expect(until(december(24, 0), roomsEvening), 'until midnight');
      expect(until(december(24, 2), roomsEvening), 'until 02:00');
      expect(until(december(24, 8), roomsEvening), 'all night, until 08:00');
      expect(until(december(25, 0), december(24, 0, 8)), 'all night');
      expect(until(december(25, 0), december(24, 9)), 'until midnight');
      expect(until(december(24, 8), december(24, 5)), 'until 08:00');
      expect(until(december(26, 0), december(24, 9)), 'day and night');
    });

    test('what nobody has said is not closed', () {
      final some = read([
        feedPlace(1, 'Main Library', usual: List.filled(7, 'closed')),
        feedPlace(2, 'Law Library', usual: List.filled(7, '')),
      ], campusInfoNow);
      expect(answer(some, campusInfoNow).$1, 'One of two closed');
      final none = read([
        feedPlace(1, 'Main Library', usual: List.filled(7, 'By appointment')),
      ], campusInfoNow);
      expect(answer(none, campusInfoNow).$1, 'No hours for today');
    });
  });

  group('the days', () {
    test('closed ones are one choice, in words', () {
      final days = vacation.daysFromNow(vacationEvening);
      expect(
        [for (final day in days) day.label(vacationEvening)],
        ['Today', 'Tomorrow', 'Fri 25 to Thu 31, closed'],
      );
      expect(days.last.contains(december(28, 0)), isTrue);
      expect(
        vacation.daysFromNow(december(27, 9)).single.label(december(27, 9)),
        'Today to Thu 31, closed',
      );
    });

    test('a room that is open keeps a day from being closed', () {
      expect(exams.daysFromNow(may(16, 9)).any((days) => days.closed), isFalse);
    });

    test('the page starts with the day that helps', () {
      DateTime? shown(LibraryHours hours, DateTime now) =>
          hours.dayToShow(hours.daysFromNow(now), now)?.first;
      expect(shown(vacation, december(23, 9)), december(23, 0));
      expect(shown(vacation, december(23, 7)), december(23, 0));
      expect(shown(vacation, vacationEvening), december(24, 0));
      expect(shown(vacation, december(24, 0, 5)), december(24, 0));
      expect(shown(vacation, december(24, 18)), december(24, 0));
    });

    test('a closure is announced once, a week ahead', () {
      final closure = vacation.closedAfter(december(24, 0))!;
      expect(
        closureWords(closure, vacationEvening),
        'Closed from Friday 25 to Thursday 31 December. '
        'UCT hasn’t said when it opens again.',
      );
      expect(closureDays(closure, december(26)), 'Until Thursday 31 December');
      expect(closureWords(closure, december(31)), startsWith('Closed today.'));
      expect(exams.closedAfter(may(13, 0)), isNull);

      final easter = read(libraryPlaces(), campusInfoNow);
      final days = easter.closedAfter(DateTime.utc(2027, 3, 25))!;
      expect(days.first, DateTime.utc(2027, 3, 26));
      expect(days.last, DateTime.utc(2027, 3, 29));
      expect(days.opens, DateTime.utc(2027, 3, 30, 8));
    });
  });

  group('the libraries of a day', () {
    test('stand together by the hours they share', () {
      expect(parts(vacation, december(24), now: vacationEvening), [
        ': 08:30 to 17:00 = Main Library, Law Library, Built Environment, '
            'Health Sciences, Garden Hall, Child Health, Music Library; '
            '10:00 to 12:00 = Fynbos Herbarium',
      ]);
    });

    test('while it runs, those open now come first and last longest', () {
      expect(parts(exams, may(13), now: examAfternoon), [
        'Open now: Until 02:00 = Main Library; '
            'Until 22:00 = Law Library, Health Sciences; '
            'Until 17:00 = Built Environment, Music Library',
        'Closed now: Opens tomorrow at 10:00 = Fynbos Herbarium',
        'No hours to show: No hours yet = Child Health',
      ]);
    });

    test('early and in a break it says what still comes', () {
      expect(parts(exams, may(13), now: may(13, 13)), [
        startsWith('Open now: Until 02:00 = Main Library'),
        'Opens later: 13:30 to 17:00 = Music Library',
        startsWith('Closed now'),
        startsWith('No hours to show'),
      ]);
      expect(parts(exams, may(13), now: may(13, 7)).take(2), [
        'Study rooms open now: Day and night = Night Study Hall',
        startsWith(
          'Opens later: 08:00 to 02:00 = Main Library; 08:00 to 22:00 = Law',
        ),
      ], reason: 'no library is open yet');
    });

    test('after midnight the night of yesterday is still open', () {
      expect(
        parts(exams, may(14), now: may(14, 1)).first,
        'Open now: Until 02:00 = Main Library',
      );
    });

    test('rooms that are still open come first, and are said once', () {
      expect(parts(rooms, december(23), now: roomsEvening), [
        'Study rooms open now: '
            'Until midnight = Acacia Commons, Yellowwood Study Area, '
            'Law 24/7 Study Room',
        startsWith(
          'Closed now: Opens tomorrow at 08:30 = Main Library, Fynbos',
        ),
      ]);
      for (final library in rooms.libraries) {
        expect(
          roomsOpenLonger(rooms, library, december(23, 0), now: roomsEvening),
          isEmpty,
        );
      }
      expect(
        parts(rooms, december(23), now: december(23, 18, 30)).first,
        endsWith('Law 24/7 Study Room; Until 22:00 = Clinic Junction'),
      );
      // While a library is open, a room stands with its library again.
      expect(
        parts(rooms, december(23), now: december(23, 16)).first,
        startsWith('Open now: Until 17:00'),
      );
    });

    test('after midnight on that night only the morning is left', () {
      expect(parts(rooms, december(24), now: december(24, 0, 8)), [
        startsWith('Today: 08:30 to 12:30 = Main Library, Fynbos Herbarium'),
      ]);
      expect(parts(exams, may(14), now: may(14, 2, 30)).take(2), [
        'Study rooms open now: Day and night = Night Study Hall',
        startsWith('Opens later: 08:00 to 02:00 = Main Library'),
      ]);
    });

    test('an old copy says what was published, and nothing about now', () {
      final all = parts(exams, may(13)).join('\n');
      expect(all, contains('08:30 to 12:30, 13:30 to 17:00 = Music Library'));
      expect(all, contains('No hours yet = Child Health'));
      expect(all, isNot(contains('Until')));
    });

    test('hours that cannot be read are never called closed', () {
      final hours = read([
        feedPlace(1, 'Main Library', usual: List.filled(7, '8am-10pm')),
        feedPlace(2, 'Law Library', usual: List.filled(7, '8am-late')),
        feedPlace(3, 'Music Library', usual: List.filled(7, '24'))
          ..remove('weeks'),
      ], campusInfoNow);
      expect(parts(hours, campusInfoNow, now: campusInfoNow), [
        'Open now: Until 22:00 = Main Library',
        'No hours to show: 8am - late = Law Library; '
            'Ridge can’t read these hours = Music Library',
      ]);
    });

    test('name a room only when it is open longer', () {
      final main = exams.libraries.first;
      expect(roomsOpenLonger(exams, main, may(13, 0), now: examAfternoon), [
        'Night Study Hall open day and night',
      ]);
      expect(roomsOpenLonger(exams, main, may(15, 0), now: examAfternoon), [
        'Night Study Hall all day and night',
      ]);
    });
  });

  group('the weeks of one library', () {
    List<String> weeks(LibraryPlace place, DateTime now) => [
      for (final week in libraryWeeks(place, now))
        '${week.title(now)} ${week.dates(now)}: '
            '${[for (final row in week.rows) '${row.days} ${hoursWords(row.hours)}'].join('; ')}',
    ];

    test('equal days are one line, and equal weeks one table', () {
      expect(weeks(exams.libraries.first, examAfternoon), [
        'Every week until 6 June: Monday to Friday 08:00 to 02:00; '
            'Saturday 09:00 to 22:00; Sunday 10:00 to 18:00',
      ]);
    });

    test('closed days and unpublished ones are plain to see', () {
      expect(weeks(vacation.libraries.first, vacationEvening), [
        'This week 21 to 27 December: Monday to Thursday 08:30 to 17:00; '
            'Friday to Sunday Closed',
        'Next week 28 December to 3 January: Monday to Thursday Closed; '
            'Friday to Sunday No hours yet',
      ]);
    });

    test('a week with a change stands by itself', () {
      final main = read(libraryPlaces(), campusInfoNow).libraries.first;
      expect(weeks(main, campusInfoNow).map((week) => week.split(':').first), [
        'This week 15 to 21 March',
        'Next week 22 to 28 March',
        '29 March to 4 April ',
        '5 to 11 April ',
      ]);
    });
  });
}
