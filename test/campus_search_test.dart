import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/search/campus_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

StudentEvent _class(String title, String code, int day) =>
    StudentEvent.fromJson({
      'description1': title,
      'courseCode': code,
      'start': '2026-10-${day}T10:00:00+02:00',
      'end': '2026-10-${day}T10:45:00+02:00',
      'locationDescription': 'Snape LT1',
    }, calendar: 'Classes');

void main() {
  test('Ranks a name before its beginning, its words and its other names', () {
    expect(searchRank('jammie', 'Jammie'), 0);
    expect(searchRank('jam', 'Jammie'), 1);
    expect(searchRank('library', 'Chancellor Oppenheimer Library'), 2);
    expect(searchRank('marks', 'Course results', more: 'marks grades'), 4);
    expect(searchRank('marks', 'Course results'), isNull);
    expect(searchRank('  ', 'Course results'), isNull);
  });

  test('Spaces and punctuation do not matter', () {
    expect(searchRank('csc 2002s', 'CSC2002S'), 0);
    expect(searchRank('10/17', 'Hiddingh', more: '10 / 17 jammie'), 4);
  });

  test('Every word has to be found', () {
    expect(searchRank('snape lt1', 'Snape LT1'), 0);
    expect(searchRank('snape lt9', 'Snape LT1'), isNull);
  });

  test('Marks what matched, short terms only where a word starts', () {
    String marked(String query, String text) {
      final buffer = StringBuffer();
      var at = 0;
      for (final match in searchMatches(query, text)) {
        buffer
          ..write(text.substring(at, match.start))
          ..write('[${text.substring(match.start, match.end)}]');
        at = match.end;
      }
      return '$buffer${text.substring(at)}';
    }

    expect(marked('snape lt', 'Snape LT1'), '[Snape] [LT]1');
    expect(marked('la', 'Leslie Law Clarinus'), 'Leslie [La]w Clarinus');
    expect(marked('brary', 'Bolus Library'), 'Bolus Li[brary]');
    expect(marked('zzz', 'Bolus Library'), 'Bolus Library');
  });

  test('A course appears once, with its next class', () {
    final events = [
      _class('Parallel programming', 'CSC2002S', 20),
      _class('Parallel programming', 'CSC2002S', 23),
      _class('Parallel programming', 'CSC2002S', 22),
      _class('Linear algebra', 'MAM2000W', 20),
    ];
    final now = DateTime.utc(2026, 10, 21, 9);
    final [(_, course)] = searchCourses(events, 'parallel', now);
    expect(course.code, 'CSC2002S');
    expect(course.next!.start!.toUtc().day, 22);

    final [(_, past)] = searchCourses(events, 'mam2000w', now);
    expect(past.next, isNull);
  });

  test('A route is found by its name, or by a stop it says it calls at', () {
    final route = ShuttleRoute(
      id: '0',
      number: '1',
      name: 'Claremont',
      notice: '',
      sourceUrl: '',
      tabs: [
        Timetable(
          label: 'Mon - Fri',
          gid: '0',
          rows: [
            ['UC SOUTH', 'TUGWELL'],
            ['08:00', '08:10'],
          ],
        ),
      ],
    );
    final [(_, byName)] = searchRoutes([route], 'clare');
    expect(byName.stop, isNull);
    final [(_, byStop)] = searchRoutes([route], 'tugwell');
    expect(byStop.stop, isNotNull);
    expect(searchRoutes([route], 'hiddingh'), isEmpty);
  });

  group('What the student added', () {
    late PersonalCalendar personal;
    final now = DateTime.utc(2026, 10, 21, 15);
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final portal = StudentPortal(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
      );
      addTearDown(portal.dispose);
      personal = PersonalCalendar(
        await SharedPreferences.getInstance(),
        portal,
      );
      addTearDown(personal.dispose);
      await personal.saveEntries([
        PersonalEntry(
          id: 'shift',
          title: 'Library shift',
          day: DateTime.utc(2026, 10, 7),
          from: 14 * 60,
          to: 15 * 60,
          place: 'Jagger',
          repeat: WeeklyRepeat(
            weekdays: const [3],
            until: DateTime.utc(2026, 11, 4),
          ),
        ),
        PersonalEntry(
          id: 'tut',
          title: 'Tutorial I give',
          day: DateTime.utc(2026, 10, 5),
          courseCode: 'MAM1000W',
        ),
      ]);
      await personal.saveTask(
        PersonalTask(
          id: 'book',
          title: 'Return library book',
          created: DateTime.utc(2026, 10, 1),
          done: DateTime.utc(2026, 10, 2),
        ),
      );
    });

    test('A repeat is found on the next day that is not over', () {
      final [(_, shift as OwnEntry), (_, book)] = searchOwn(
        personal,
        'library',
        now,
      );
      // It ended at 15:00 today.
      expect(shift.occurrence.day, DateTime.utc(2026, 10, 28));
      expect(shift.past, isFalse);
      expect(book.id, 'book');
      expect(book.past, isTrue);

      final [(_, today as OwnEntry)] = searchOwn(
        personal,
        'jagger',
        DateTime.utc(2026, 10, 21, 14, 59),
      );
      expect(today.id, 'shift@2026-10-21');
    });

    test('What is over is found by its course too, on the day it was', () {
      final [(_, tutorial as OwnEntry)] = searchOwn(personal, 'mam1000', now);
      expect(tutorial.past, isTrue);
      expect(tutorial.occurrence.day, DateTime.utc(2026, 10, 5));

      final [(_, shift as OwnEntry)] = searchOwn(
        personal,
        'shift',
        DateTime.utc(2026, 12, 1),
      );
      expect(shift.occurrence.day, DateTime.utc(2026, 11, 4));
      expect(shift.past, isTrue);
    });
  });
}
