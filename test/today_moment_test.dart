import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/campus_info/academic_dates.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/today/today_arrangement.dart';
import 'package:ridge/features/today/today_facts.dart';
import 'package:ridge/features/today/today_moment.dart';
import 'package:ridge/features/today/today_plan.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/campus_info_fixtures.dart';
import 'support/today_fixtures.dart';

StudentEvent _class(DateTime day, String from, String to) =>
    StudentEvent.fromJson({
      'desc1': 'CSC2002S/LEC',
      'start': '${'$day'.substring(0, 10)}T$from:00+02:00',
      'end': '${'$day'.substring(0, 10)}T$to:00+02:00',
    }, calendar: 'Class timetable');

void main() {
  group('What kind of time it is', () {
    late AcademicYear year;
    setUpAll(() async {
      final now = DateTime.utc(2026, 10, 20, 10);
      final live = todayLive(now);
      addTearDown(live.dispose);
      await readCampusInfo(live, libraryEvents: false);
      year = TodayFacts.of(live, now).year!;
    });

    TodayMoment at(
      DateTime now, {
      List<(String, String)> classes = const [],
      String? exam,
      bool known = true,
    }) => TodayMoment.of(
      TodayPlan(
        now: now,
        events: [for (final (from, to) in classes) _class(now, from, to)],
        exams: [
          if (exam != null)
            StudentEvent.fromJson({
              'description1': 'CSC2002S Exam',
              'courseCode': 'CSC2002S',
              'start': '$exam:00+02:00',
            }, calendar: 'Examinations'),
        ],
      ),
      known ? year : null,
    );
    // A Tuesday in term.
    DateTime tuesday(int hour, [int minute = 0]) =>
        DateTime.utc(2026, 10, 20, hour, minute);
    const day = [('09:00', '09:45'), ('14:00', '14:45')];

    test('a lecture day has classes, a gap and an evening', () {
      expect(at(tuesday(8), classes: day), TodayMoment.classes);
      expect(at(tuesday(9, 20), classes: day), TodayMoment.classes);
      expect(at(tuesday(10), classes: day), TodayMoment.gap);
      // Time to walk over there.
      expect(at(tuesday(13, 30), classes: day), TodayMoment.classes);
      expect(at(tuesday(15), classes: day), TodayMoment.evening);
    });

    test('a morning before the first class is not a gap', () {
      expect(
        at(tuesday(8), classes: [('14:00', '14:45')]),
        TodayMoment.classes,
      );
    });

    test('a day without classes', () {
      expect(at(tuesday(10)), TodayMoment.free);
      expect(at(tuesday(19)), TodayMoment.evening);
      expect(at(DateTime.utc(2026, 10, 24, 10)), TodayMoment.weekend);
      expect(at(DateTime.utc(2026, 10, 24, 19)), TodayMoment.weekend);
      // On a Sunday evening the week begins.
      expect(at(DateTime.utc(2026, 10, 25, 19)), TodayMoment.evening);
    });

    test('exams, from UCT’s dates or from the student’s own', () {
      expect(at(DateTime.utc(2026, 11, 4, 10)), TodayMoment.exams);
      expect(at(DateTime.utc(2026, 10, 27, 10)), TodayMoment.exams);
      expect(at(tuesday(10), exam: '2026-10-23T09:00'), TodayMoment.exams);
      expect(at(tuesday(10), exam: '2026-11-20T09:00'), TodayMoment.free);
    });

    test('vacation and public holidays, only from UCT’s calendar', () {
      final christmas = DateTime.utc(2026, 12, 25, 10);
      final vacation = DateTime.utc(2026, 12, 22, 14);
      expect(at(christmas), TodayMoment.holiday);
      expect(at(vacation), TodayMoment.vacation);
      expect(at(christmas, known: false), TodayMoment.free);
      expect(at(vacation, known: false), TodayMoment.free);
    });
  });

  group('The order of the tiles', () {
    test('has every tile once, at every time', () {
      for (final moment in TodayMoment.values) {
        final order = suggestedOrder(moment);
        expect(order.toSet(), TodayTile.values.toSet(), reason: '$moment');
        expect(order, hasLength(TodayTile.values.length), reason: '$moment');
      }
    });

    test('keeps what belongs together together', () {
      for (final moment in TodayMoment.values) {
        for (final pressing in [
          <TodayTile>{},
          {TodayTile.due, TodayTile.libraries, TodayTile.notices},
        ]) {
          final sections = todaySections(
            suggestedOrder(moment, pressing: pressing),
          );
          expect(sections.map((section) => section.group), TodayGroup.values);
          expect(sections.map((section) => section.heading), [
            '',
            'On campus',
            'Coming up',
            '',
          ]);
        }
      }
    });

    test('follows the time within a group', () {
      TodayTile campus(TodayMoment moment) =>
          suggestedOrder(moment)
              .firstWhere((tile) => tile.group == TodayGroup.campus);
      expect(campus(TodayMoment.classes), TodayTile.jammie);
      expect(campus(TodayMoment.gap), TodayTile.libraries);
      expect(campus(TodayMoment.weekend), TodayTile.weather);
      expect(campus(TodayMoment.exams), TodayTile.libraries);
      expect(suggestedOrder(TodayMoment.exams).first, TodayTile.study);
      expect(suggestedOrder(TodayMoment.classes).first, TodayTile.due);
    });

    test('lets what is pressing go first in its group', () {
      final order = suggestedOrder(
        TodayMoment.exams,
        pressing: {TodayTile.due, TodayTile.weather},
      );
      expect(order.first, TodayTile.due);
      expect(
        order.firstWhere((tile) => tile.group == TodayGroup.campus),
        TodayTile.weather,
      );
    });

    test('stays while somebody looks at it', () {
      const before = [TodayTile.due, TodayTile.weather, TodayTile.jammie];
      expect(settledOrder(null, before), before);
      expect(
        settledOrder(before, const [
          TodayTile.libraries,
          TodayTile.jammie,
          TodayTile.due,
        ]),
        [TodayTile.due, TodayTile.jammie, TodayTile.libraries],
      );
    });

    test('puts what arrives later at the end of its group', () {
      const before = [TodayTile.due, TodayTile.jammie, TodayTile.notices];
      expect(
        settledOrder(before, const [
          TodayTile.due,
          TodayTile.mail,
          TodayTile.libraries,
          TodayTile.jammie,
          TodayTile.dates,
          TodayTile.notices,
        ]),
        [
          TodayTile.due,
          TodayTile.mail,
          TodayTile.jammie,
          TodayTile.libraries,
          TodayTile.dates,
          TodayTile.notices,
        ],
      );
    });

    test('has no headings once a student has mixed the groups', () {
      final sections = todaySections([
        TodayTile.weather,
        TodayTile.mail,
        TodayTile.libraries,
        TodayTile.dates,
      ]);
      expect(sections, hasLength(4));
      expect(sections.map((section) => section.heading).toSet(), {''});
      expect(todaySections([]), isEmpty);
    });
  });

  test('Two small tiles share a row, all others have their own', () {
    List<String> rows(List<TodayTile> tiles) => [
      for (final row in tileRows(
        tiles,
        isSmall: (tile) => tile == .mail || tile == .study,
      ))
        row.map((tile) => tile.id).join(' '),
    ];
    expect(rows([.due, .mail, .study, .weather]), [
      'due',
      'mail study',
      'weather',
    ]);
    expect(rows([.mail, .weather, .study]), ['mail', 'weather', 'study']);
    expect(rows([]), isEmpty);
  });

  group('A student’s own arrangement', () {
    Future<SharedPreferences> preferences([String? saved]) {
      SharedPreferences.setMockInitialValues({'today.arrangement.v1': ?saved});
      return SharedPreferences.getInstance();
    }

    final suggested = suggestedOrder(TodayMoment.classes);

    test('is Ridge’s until somebody changes it', () async {
      final fresh = TodayArrangement(await preferences());
      expect(fresh.isUntouched, isTrue);
      expect(fresh.all(suggested), suggested);
      expect(TodayTile.values.every(fresh.shows), isTrue);
    });

    test('is still there the next time', () async {
      final saved = await preferences();
      final first = TodayArrangement(saved);
      await first.show(TodayTile.libraries, false);
      expect(first.isOwnOrder, isFalse, reason: 'the time still decides');
      await first.setOrder([.weather, .mail]);

      final again = TodayArrangement(saved);
      expect(again.shows(TodayTile.libraries), isFalse);
      expect(again.isOwnOrder, isTrue);
      expect(again.all(suggested).take(2), [TodayTile.weather, TodayTile.mail]);
      expect(again.all(suggested).toSet(), TodayTile.values.toSet());

      await again.reset();
      expect(again.isUntouched, isTrue);
      expect(saved.containsKey('today.arrangement.v1'), isFalse);
      expect(TodayArrangement(saved).shows(TodayTile.libraries), isTrue);
    });

    test('survives another version of Ridge and broken data', () async {
      final other = TodayArrangement(
        await preferences(
          jsonEncode({
            'order': ['mail', 'a-tile-of-tomorrow', 'mail', 'week'],
            'off': ['gone', 'jammie'],
          }),
        ),
      );
      expect(other.all(suggested).take(2), [TodayTile.mail, TodayTile.week]);
      expect(other.all(suggested), hasLength(TodayTile.values.length));
      expect(other.shows(TodayTile.jammie), isFalse);

      for (final broken in ['', '[]', '{', '{"order":3,"off":{}}']) {
        final arrangement = TodayArrangement(await preferences(broken));
        expect(arrangement.isUntouched, isTrue, reason: broken);
      }
    });

    group('from when the student card was a tile', () {
      // As Ridge saved it: every tile in the student's order.
      const order = [
        'week', 'card', 'jammie', 'due', 'start', 'mail', 'study', 'guide', //
        'weather', 'libraries', 'event', 'notices',
      ];

      test('keeps the order of everything else', () async {
        for (final off in [
          <String>[],
          ['card', 'mail'],
        ]) {
          final saved = await preferences(
            jsonEncode({'order': order, 'off': off}),
          );
          final arrangement = TodayArrangement(saved);
          expect(arrangement.all(suggested).map((tile) => tile.id), [
            ...order.where((id) => id != 'card'),
          ]);
          expect(arrangement.shows(TodayTile.mail), off.isEmpty);
          expect(arrangement.hidCard, off.isNotEmpty);

          // Also after the next change, and without the card in it.
          await arrangement.show(TodayTile.guide, false);
          final again = TodayArrangement(saved);
          expect(again.all(suggested), arrangement.all(suggested));
          expect(again.hidCard, off.isNotEmpty);
        }
      });

      test('is untouched where only the card was hidden', () async {
        final saved = await preferences(
          jsonEncode({
            'off': ['card'],
          }),
        );
        final arrangement = TodayArrangement(saved);
        // Edit Home has nothing to reset.
        expect(arrangement.isUntouched, isTrue);
        await arrangement.show(TodayTile.mail, false);
        await arrangement.reset();
        expect(arrangement.isUntouched, isTrue);
        expect(TodayArrangement(saved).hidCard, isTrue);
      });
    });
  });
}
