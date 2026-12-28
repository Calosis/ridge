import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/exams/exam_day.dart';
import 'package:ridge/data/exams/exam_release.dart';
import 'package:ridge/data/exams/exam_rules.dart';
import 'package:ridge/data/exams/exam_start.dart';
import 'package:ridge/data/exams/exam_way.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/shuttles/shuttle_journeys.dart';
import 'package:ridge/data/shuttles/shuttle_places.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/exam_day_fixtures.dart';

DateTime _at(String time) => DateTime.parse('${time}Z');

PersonalOccurrence _typed(
  String title, {
  String day = '2026-10-20',
  int? from = 540,
  String code = '',
  PersonalKind kind = PersonalKind.event,
}) => PersonalOccurrence(
  PersonalEntry(
    id: title,
    title: title,
    day: DateTime.parse('${day}T00:00:00Z'),
    from: from,
    to: from == null ? null : from + 120,
    courseCode: code,
    place: 'Example Hall',
    kind: kind,
  ),
  DateTime.parse('${day}T00:00:00Z'),
);

void main() {
  group('the day of an exam', () {
    ExamDay? near(
      String now, {
      List<StudentEvent>? exams,
      List<PersonalOccurrence> own = const [],
    }) => ExamDay.near(
      _at(now),
      exams: exams ?? [examOn('2026-10-20')],
      own: own,
    );

    test('is there from five on the evening before until it is over', () {
      expect(near('2026-10-19T16:59'), isNull);
      expect(near('2026-10-19T17:00')!.daysAway, 1);
      expect(near('2026-10-19T23:59')!.isToday, isFalse);
      expect(near('2026-10-20T00:00')!.isToday, isTrue);
      expect(
        near('2026-10-20T11:14')!.lead.begunBy(_at('2026-10-20T11:14')),
        isTrue,
      );
      // It gives way, and asks nothing.
      expect(near('2026-10-20T11:15'), isNull);
    });

    test('goes on to the second exam, and then to nothing', () {
      final exams = [
        examOn('2026-10-20', code: 'MAM2000W', from: '14:00', to: '16:00'),
        examOn('2026-10-20'),
        examOn('2026-10-21', code: 'STA2020S'),
      ];
      final morning = near('2026-10-20T07:00', exams: exams)!;
      expect(morning.papers, hasLength(2));
      expect(morning.lead.event.courseCode, 'CSC2002S');
      expect(morning.later.single.event.courseCode, 'MAM2000W');
      final noon = near('2026-10-20T11:15', exams: exams)!;
      expect(noon.lead.event.courseCode, 'MAM2000W');
      expect(noon.later, isEmpty);
      expect(noon.has(exams[1]), isTrue);
      expect(noon.has(exams[2]), isFalse);
      expect(near('2026-10-20T16:00', exams: exams), isNull);
      // The evening belongs to tomorrow's.
      expect(
        near('2026-10-20T17:00', exams: exams)!.lead.event.courseCode,
        'STA2020S',
      );
    });

    test('knows no end that UCT does not give', () {
      final exam = examOn('2026-10-20', to: null);
      final day = near('2026-10-20T09:30', exams: [exam])!;
      expect(day.lead.end, isNull);
      expect(near('2026-10-20T12:00', exams: [exam]), isNull);
    });

    test('goes by the clocks at UCT, also late in the evening', () {
      final late = examOn('2026-10-20', from: '00:30', to: '01:30');
      expect(near('2026-10-20T00:10', exams: [late])!.isToday, isTrue);
    });

    test('tells a venue from an exam online and from none yet', () {
      ExamPaper paper(String venue) =>
          ExamPaper.uct(examOn('2026-10-20', venue: venue, seat: 'N/A'));
      expect(paper('Sports Centre').hasVenue, isTrue);
      expect(paper('Sports Centre').info.seat, isNull);
      for (final (venue, online) in [('Online', true), ('', false)]) {
        expect(paper(venue).hasVenue, isFalse);
        expect(paper(venue).isOnline, online);
      }
    });

    test('takes an exam that was typed in, and no other entry', () {
      final day = near(
        '2026-10-20T07:00',
        exams: [],
        own: [_typed('Statistics exam', code: 'STA2020S')],
      )!;
      expect(day.lead.isOwn, isTrue);
      expect(day.lead.info.subject, 'Statistics');
      expect(day.lead.info.venue, 'Example Hall');
      expect(day.lead.start, _at('2026-10-20T09:00'));
      expect(day.lead.isAtUct, isTrue);
      expect(ExamPaper.typed(_typed('Piano exam')).isAtUct, isFalse);
      for (final title in [
        'Study for the exam',
        'Exam results',
        'Drinks after exam',
        'Exam registration closes',
        'Example lecture',
      ]) {
        expect(isTypedExam(_typed(title)), isFalse, reason: title);
      }
      expect(isTypedExam(_typed('Exam', from: null)), isFalse);
      expect(
        isTypedExam(_typed('Maths exam', kind: PersonalKind.study)),
        isFalse,
      );
    });

    test('shows an exam once when UCT has it as well', () {
      for (final own in [
        _typed('CSC2002S exam', from: 780),
        _typed('My exam', from: 555),
      ]) {
        final day = near('2026-10-20T07:00', own: [own])!;
        expect(day.papers.single.isOwn, isFalse);
      }
      final both = near(
        '2026-10-20T07:00',
        own: [_typed('Piano exam', from: 900)],
      )!;
      expect(both.papers.map((paper) => paper.isOwn), [false, true]);
    });
  });

  group('when to leave', () {
    const venue = ShuttlePoint(-33.9570, 18.4600);
    const stops = [
      JourneyStop(
        id: 'UC SOUTH',
        name: 'Upper Campus South',
        point: ShuttlePoint(-33.9595, 18.4605),
      ),
      JourneyStop(id: 'CLAREMONT', name: 'Claremont'),
    ];
    const claremont = JourneyPlace(
      id: 'stop:CLAREMONT',
      name: 'Claremont',
      detail: '',
      stopId: 'CLAREMONT',
    );
    ExamWay? way(
      JourneyPlace from, {
      String now = '2026-10-19T18:00',
      String start = '2026-10-20T09:00',
      bool buses = true,
    }) => ExamWay.plan(
      start: _at(start),
      now: _at(now),
      from: from,
      venue: venue,
      stops: stops,
      routes: buses ? examRoutes() : const [],
    );
    JourneyPlace near(double north) => JourneyPlace(
      id: 'campus:hall',
      name: 'Example House',
      detail: '',
      point: ShuttlePoint(venue.latitude + north, venue.longitude),
    );

    test('on foot leaves half an hour of air', () {
      // 0.005 degrees are 556 metres in a straight line, 12 minutes on foot.
      final walk = way(near(.005))!;
      expect(walk.journey, isNull);
      expect(walk.walk, 12);
      expect(walk.aim, _at('2026-10-20T08:30'));
      expect(walk.leave, _at('2026-10-20T08:15'));
      expect(walk.isInTime, isTrue);
    });

    test('by Jammie takes the last one that is early enough', () {
      final bus = way(claremont)!;
      // The 07:50 is at the stop at 08:12, and five minutes from the venue.
      expect(bus.journey!.departure, _at('2026-10-20T07:50'));
      expect(bus.leave, _at('2026-10-20T07:45'));
      expect(bus.arrive, _at('2026-10-20T08:18'));
      expect(bus.isInTime, isTrue);
      expect(bus.earlier!.departure, _at('2026-10-20T07:20'));
    });

    test('later on is the way that is there first', () {
      final next = way(claremont, now: '2026-10-20T08:02')!;
      expect(next.journey!.departure, _at('2026-10-20T08:20'));
      expect(next.isInTime, isFalse);
      expect(way(claremont, now: '2026-10-20T08:40'), isNull);
      final walk = way(near(.005), now: '2026-10-20T08:40')!;
      expect((walk.leave, walk.isInTime), (_at('2026-10-20T08:40'), false));
    });

    test('is not known without buses, a weekday or a place', () {
      expect(way(claremont, buses: false), isNull);
      expect(way(claremont, start: '2026-10-24T09:00'), isNull);
      expect(
        way(const JourneyPlace(id: 'x', name: 'Somewhere', detail: '')),
        isNull,
      );
      expect(way(near(.09)), isNull);
    });
  });

  group('where a student leaves from', () {
    test('is theirs alone, and gone when they sign out', () async {
      SharedPreferences.setMockInitialValues({'personal.space': 'a'});
      final preferences = await SharedPreferences.getInstance();
      final portal = StudentPortal();
      final personal = PersonalCalendar(preferences, portal);
      final start = ExamStart(preferences, personal);
      await start.choose(
        const JourneyPlace(
          id: 'place',
          name: 'Example Street',
          detail: 'Claremont',
          point: ShuttlePoint(-33.98, 18.46),
        ),
      );
      final again = ExamStart(preferences, personal);
      expect(again.place!.name, 'Example Street');
      expect(again.place!.point!.latitude, -33.98);

      personal.signedOut();
      expect(start.place, isNull);
      expect(preferences.getString('exams.from'), isNull);
      start.dispose();
      again.dispose();

      await preferences.setString('exams.from', '{"of": 1}');
      final damaged = ExamStart(preferences, personal);
      expect(damaged.place, isNull);
      damaged.dispose();
      personal.dispose();
      portal.dispose();
    });
  });

  group('UCT’s rules', () {
    ExamRules? read(String text) => parseExamManual(LiveReply.text(text)).rules;

    test('are in UCT’s words, and keep their times', () {
      final rules = read(examRulesText)!;
      expect(ExamRule.values.where((rule) => rules[rule] == null), isEmpty);
      expect(rules.opensBefore, 15);
      expect(rules.closesAfter, 60);
      expect((rules.stayFirst, rules.stayLast), (60, 20));
      expect(
        rules[ExamRule.leaving],
        'You may not leave during the first sixty or the last twenty minutes '
        'of the examination.',
      );
      expect(rules.devices, [
        'cellphones',
        'smartphones',
        'calculators',
        'tablets',
        'laptops',
        'MP3 players',
        'iPods',
        'watches',
      ]);
      expect(
        rules[ExamRule.exceptions],
        'Exceptions may be granted by course convenors (e.g. non-programmable '
        'calculators).',
      );
    });

    test('are left out when UCT words them in another way', () {
      final rules = read(
        examRulesText
            .replaceAll('15 minutes before an', 'some time before an')
            .replaceAll('THE FIRST SIXTY', 'THE BEGINNING'),
      )!;
      expect(rules.opensBefore, isNull);
      expect(rules[ExamRule.doors], isNull);
      expect(rules[ExamRule.leaving], isNull);
      expect(rules[ExamRule.card], isNotNull);
      expect(
        () => read('# 5.2 Identification at examinations\nSee the website.'),
        throwsFormatException,
      );
    });
  });
}
