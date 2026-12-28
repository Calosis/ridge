import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/app/ridge_links.dart';
import 'package:ridge/core/home_widgets/widget_facts.dart';
import 'package:ridge/core/home_widgets/widget_timeline.dart';
import 'package:ridge/data/live/public_holidays.dart';
import 'package:ridge/data/portal/student_models.dart' show uctTime;
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/shuttles/next_jammie.dart';

import 'support/uct_vacation.dart';

/// An instant, written as campus time.
DateTime sast(String text) => DateTime.parse('$text:00+02:00').toUtc();

WidgetEvent lecture(
  String start, {
  String? end,
  String code = 'CSC2002S',
  String place = 'Leslie Social 2A',
  String name = '',
}) => WidgetEvent(
  title: code,
  code: code,
  name: name,
  start: sast(start),
  end: end == null ? null : sast(end),
  detail: 'Lecture',
  place: place,
);

WidgetFacts student({
  List<WidgetEvent>? classes = const [],
  List<WidgetEvent> exams = const [],
  List<WidgetWork>? work,
  String synced = '2026-10-20T08:12',
  String until = '2026-11-02T00:00',
  bool partial = false,
}) => WidgetFacts(
  owner: 'someone',
  classes: classes,
  classesAt: classes == null ? null : sast(synced),
  classesUntil: classes == null ? null : sast(until),
  partial: partial,
  exams: exams,
  work: work,
  workAt: work == null ? null : sast(synced),
);

ShuttleRoute route(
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
  sourceUrl: 'https://example.org/$number',
  tabs: [Timetable(label: days, gid: '0', rows: rows)],
  checkedAt: checkedAt,
);

typedef Json = Map<String, dynamic>;

/// What Kotlin does: the last frame that has started.
Json frameAt(Json timeline, String time) {
  final at = sast(time).millisecondsSinceEpoch;
  return (timeline['frames'] as List).cast<Json>().lastWhere(
    (frame) => frame['at'] as int <= at,
  );
}

void main() {
  final now = sast('2026-10-20T08:30');

  Json snapshot(
    WidgetFacts facts, {
    DateTime? at,
    List<WidgetEvent> entries = const [],
    List<WidgetWork> tasks = const [],
    List<ShuttleRoute> routes = const [],
    String? stop,
    PublicHolidays? holidays,
  }) => widgetSnapshot(
    facts: facts,
    now: at ?? now,
    entries: entries,
    tasks: tasks,
    routes: routes,
    stop: stop,
    holidays: holidays,
  );

  group('Up next', () {
    final facts = student(
      classes: [
        lecture('2026-10-20T08:00', end: '2026-10-20T08:25', code: 'STA1000S'),
        lecture('2026-10-20T10:00', end: '2026-10-20T10:45'),
        lecture('2026-10-20T14:00', end: '2026-10-20T16:00', code: 'INF2011S'),
        lecture('2026-10-21T09:00', end: '2026-10-21T09:45', code: 'MAM2000W'),
        lecture('2026-10-26T09:00', end: '2026-10-26T09:45', code: 'MAM2000W'),
      ],
    );
    final day = snapshot(facts)['day'] as Json;
    String head(Json frame) =>
        ((day['events'] as List)[frame['head'] as int] as Json)['title']
            as String;

    test('moves from one class to the next and into tomorrow by itself', () {
      void expectFrame(String time, String title, String label) {
        final frame = frameAt(day, time);
        expect((head(frame), frame['label']), (title, label), reason: time);
      }

      expectFrame('2026-10-20T08:30', 'CSC2002S', 'Next');
      expectFrame('2026-10-20T09:59', 'CSC2002S', 'Next');
      expectFrame('2026-10-20T10:00', 'CSC2002S', 'Now');
      expectFrame('2026-10-20T10:44', 'CSC2002S', 'Now');
      expectFrame('2026-10-20T10:45', 'INF2011S', 'Next');
      expectFrame('2026-10-20T16:00', 'MAM2000W', 'Tomorrow');
      expectFrame('2026-10-21T00:00', 'MAM2000W', 'Next');
      expectFrame('2026-10-21T09:45', 'MAM2000W', 'Monday');
      expectFrame('2026-10-25T23:59', 'MAM2000W', 'Tomorrow');
    });

    test('what is over is not in the file at all', () {
      expect(
        (day['events'] as List).map((e) => (e as Json)['title']),
        isNot(contains('STA1000S')),
      );
    });

    test('lists the rest of the day and when it is done', () {
      final frame = frameAt(day, '2026-10-20T09:00');
      expect(frame['then'], [1]);
      expect(frame['done'], 'Done at 16:00');
      expect(frameAt(day, '2026-10-20T11:00')['then'], isNull);
    });

    test('nothing changes while a class is on', () {
      final during = (day['frames'] as List).cast<Json>().where((frame) {
        final at = DateTime.fromMillisecondsSinceEpoch(
          frame['at'] as int,
          isUtc: true,
        );
        return at.isAfter(sast('2026-10-20T10:00')) &&
            at.isBefore(sast('2026-10-20T10:45'));
      });
      expect(during, isEmpty);
      expect(frameAt(day, '2026-10-20T10:31')['label'], 'Now');
    });

    test('says so when a day is done, or free from the start', () {
      expect(frameAt(day, '2026-10-20T09:00'), isNot(contains('calm')));
      expect(frameAt(day, '2026-10-20T16:00')['calm'], 'Done for today');
      expect(frameAt(day, '2026-10-21T10:00')['calm'], 'Done for today');
      // None on Thursday. But by then this is an old copy.
      expect(frameAt(day, '2026-10-22T09:00'), isNot(contains('calm')));
    });

    test('a day is only called free when that is certain', () {
      Object? calm(WidgetFacts facts, String time) =>
          frameAt(snapshot(facts)['day'] as Json, time)['calm'];
      final next = [lecture('2026-10-28T09:00', end: '2026-10-28T09:45')];
      // Nothing all week may mean that the timetable is not out yet.
      expect(calm(student(classes: next), '2026-10-21T09:00'), isNull);
      expect(calm(student(classes: next), '2026-10-27T09:00'), isNull);
      expect(
        calm(
          student(classes: next, synced: '2026-10-27T08:00'),
          '2026-10-27T09:00',
        ),
        'A free day',
      );
      expect(
        calm(
          student(classes: next, synced: '2026-10-27T08:00', partial: true),
          '2026-10-27T09:00',
        ),
        isNull,
      );
      // Something all day long is on that day.
      final away = snapshot(
        student(classes: next, synced: '2026-10-27T08:00'),
        entries: [
          WidgetEvent(
            title: 'Field trip',
            start: sast('2026-10-27T00:00'),
            allDay: true,
          ),
        ],
      );
      expect(frameAt(away['day'] as Json, '2026-10-27T09:00')['calm'], isNull);
    });

    test('times are campus times, whatever the phone is set to', () {
      final event = (day['events'] as List).first as Json;
      expect((event['from'], event['to']), ('10:00', '10:45'));
      expect(
        event['speak'],
        'CSC2002S, Lecture, 10:00 to 10:45, Leslie Social 2A',
      );
      // Half past midnight in Cape Town is still yesterday in UTC.
      final late =
          snapshot(
                student(
                  classes: [
                    lecture('2026-10-21T00:30', end: '2026-10-21T01:00'),
                  ],
                ),
              )['day']
              as Json;
      final link = RidgeLink.parse(
        ((late['events'] as List).single as Json)['link'] as String,
      )!;
      expect(link.date, DateTime.utc(2026, 10, 21));
      expect(link.id, 'at-${sast('2026-10-21T00:30').millisecondsSinceEpoch}');
    });

    test('an unknown finish is never shown', () {
      final open =
          snapshot(student(classes: [lecture('2026-10-20T10:00')]))['day']
              as Json;
      expect((open['events'] as List).single, isNot(contains('to')));
      final frame = frameAt(open, '2026-10-20T10:10');
      expect(frame['label'], 'Now');
      expect(frame, isNot(contains('done')));
      expect(frameAt(open, '2026-10-20T10:45'), contains('say'));
    });

    test('a course name leads and its code moves to the details', () {
      final named =
          snapshot(
                student(
                  classes: [
                    lecture('2026-10-20T10:00', name: 'Parallel programming'),
                  ],
                ),
              )['day']
              as Json;
      final event = (named['events'] as List).single as Json;
      expect(event['title'], 'Parallel programming');
      expect(event['short'], 'CSC2002S');
      expect(event['detail'], 'CSC2002S · Lecture');
    });

    test('an exam wins over its copy in the class timetable', () {
      final exam = WidgetEvent(
        title: 'CSC2002S',
        code: 'CSC2002S',
        detail: 'Exam',
        start: sast('2026-10-23T09:00'),
        end: sast('2026-10-23T12:00'),
        place: 'Sports Centre',
        exam: true,
      );
      final both =
          snapshot(
                student(
                  classes: [
                    lecture('2026-10-20T10:00', end: '2026-10-20T10:45'),
                    lecture('2026-10-23T09:00', place: ''),
                  ],
                  exams: [exam],
                ),
              )['day']
              as Json;
      expect(both['events'], hasLength(2));
      expect(
        (frameAt(both, '2026-10-20T09:00')['exam'] as Json)['label'],
        'Exam in 3 days',
      );
      expect(
        (frameAt(both, '2026-10-22T09:00')),
        isNot(contains('exam')),
        reason: 'It leads the widget itself by then.',
      );
      final link = ((both['events'] as List)[1] as Json)['link'] as String;
      expect(RidgeLink.parse(link)!.place, RidgePlace.exams);
    });

    test('personal entries take their place, all-day ones come last', () {
      final mixed =
          snapshot(
                facts,
                entries: [
                  WidgetEvent(
                    id: 'abc@2026-10-20',
                    title: 'Rowing',
                    start: sast('2026-10-20T17:00'),
                    end: sast('2026-10-20T18:00'),
                  ),
                  WidgetEvent(
                    id: 'def@2026-10-20',
                    title: 'Diwali',
                    allDay: true,
                    start: sast('2026-10-20T00:00'),
                    end: sast('2026-10-21T00:00'),
                  ),
                ],
              )['day']
              as Json;
      final events = (mixed['events'] as List).cast<Json>();
      final frame = frameAt(mixed, '2026-10-20T09:00');
      expect(
        [for (final i in frame['then'] as List) events[i as int]['title']],
        ['INF2011S', 'Rowing', 'Diwali'],
      );
      expect(
        events.firstWhere((e) => e['title'] == 'Diwali')['from'],
        'All day',
      );
      final rowing = events.firstWhere((e) => e['title'] == 'Rowing');
      expect(RidgeLink.parse(rowing['link'] as String)!.id, 'abc@2026-10-20');
    });
  });

  group('Nothing to show', () {
    String say(WidgetFacts facts, String time, {String part = 'day'}) =>
        ((frameAt(snapshot(facts)[part] as Json, time)['say'] as Json)['title'])
            as String;

    test('signed out, never synced, clear and out of date are different', () {
      const soon = '2026-10-20T09:00', later = '2026-11-02T00:00';
      expect(say(const WidgetFacts(), soon), 'Your day, right here');
      expect(say(student(classes: null), soon), 'Not loaded yet');
      expect(
        say(const WidgetFacts(owner: 'someone', lapsed: true), soon),
        'Sign in again',
      );
      expect(say(student(), soon), 'Nothing coming up');
      expect(say(student(), later), 'Classes may have changed');
    });

    test('a clear timetable says how far it was checked', () {
      final frame = frameAt(
        snapshot(student())['day'] as Json,
        '2026-10-20T09:00',
      );
      expect(
        (frame['say'] as Json)['detail'],
        'Nothing on your timetable up to 1 Nov.',
      );
    });

    test('an old timetable keeps its classes and says how old it is', () {
      final day =
          snapshot(
                student(
                  classes: [
                    lecture('2026-10-23T09:00', end: '2026-10-23T09:45'),
                  ],
                ),
              )['day']
              as Json;
      expect(frameAt(day, '2026-10-21T09:00')['note'], isNull);
      expect(frameAt(day, '2026-10-22T09:00')['note'], 'Checked 2 days ago');
      expect(frameAt(day, '2026-10-23T08:00')['note'], 'Checked 3 days ago');
    });

    test('a partial timetable admits it', () {
      final day =
          snapshot(
                student(classes: [lecture('2026-10-20T10:00')], partial: true),
              )['day']
              as Json;
      expect(
        frameAt(day, '2026-10-20T09:00')['note'],
        'Some calendars didn’t load',
      );
    });
  });

  group('Coursework', () {
    WidgetWork work(String due, {String title = 'Quiz', bool own = false}) =>
        WidgetWork(
          id: 'https://activity.example/$title',
          title: title,
          due: sast(due),
          course: 'CSC2002S',
          own: own,
        );
    Json rowAt(Json timeline, String time) =>
        (frameAt(timeline, time)['rows'] as List).first as Json;

    test('counts days, then shows the deadline itself', () {
      final timeline =
          snapshot(student(work: [work('2026-10-24T17:00')]))['work'] as Json;
      (Object?, Object?, Object?, Object?) at(String time) {
        final row = rowAt(timeline, time);
        return (row['figure'], row['unit'], row['when'], row['soon']);
      }

      expect(at('2026-10-20T09:00'), ('4', 'days', 'Saturday, 17:00', null));
      expect(at('2026-10-20T16:59'), ('4', 'days', 'Saturday, 17:00', null));
      expect(at('2026-10-20T17:00'), ('3', 'days', 'Saturday, 17:00', null));
      expect(at('2026-10-22T16:59'), ('2', 'days', 'Saturday, 17:00', null));
      expect(at('2026-10-22T17:00'), ('17:00', 'Saturday', null, null));
      expect(at('2026-10-23T09:00'), ('17:00', 'tomorrow', null, null));
      expect(at('2026-10-23T17:01'), ('17:00', 'tomorrow', null, true));
      expect(at('2026-10-24T09:00'), ('17:00', 'today', null, true));
      expect(frameAt(timeline, '2026-10-24T17:00'), contains('say'));
    });

    test('comes soonest first and says when it was checked', () {
      final timeline =
          snapshot(
                student(
                  work: [
                    work('2026-10-24T17:00', title: 'Later'),
                    work('2026-10-21T10:00', title: 'Sooner'),
                    work('2026-10-18T10:00', title: 'Missed'),
                  ],
                ),
              )['work']
              as Json;
      final items = (timeline['items'] as List).cast<Json>();
      expect(items.map((item) => item['title']), ['Sooner', 'Later']);
      expect(
        frameAt(timeline, '2026-10-20T09:00')['note'],
        'Checked 08:12, 1 overdue',
      );
      expect(
        frameAt(timeline, '2026-10-22T09:00')['note'],
        'Checked 2 days ago, 1 overdue',
        reason: 'What fell due since may have been handed in.',
      );
      // The smallest widgets keep the half that matters most.
      expect(frameAt(timeline, '2026-10-20T09:00')['brief'], '1 overdue');
      expect(
        frameAt(timeline, '2026-10-22T09:00')['brief'],
        'Checked 2 days ago',
      );
    });

    test('"nothing due" reaches as far as Amathuba looked, never further', () {
      final timeline = snapshot(student(work: []))['work'] as Json;
      Json say(String time) => frameAt(timeline, time)['say'] as Json;
      expect(say('2026-10-20T09:00')['title'], 'Nothing due');
      expect(
        say('2026-10-20T09:00')['detail'],
        'No deadlines on Amathuba before 27 Oct.',
      );
      expect(say('2026-10-27T08:12')['title'], 'Deadlines may have changed');
      final never = snapshot(student())['work'] as Json;
      expect(
        (frameAt(never, '2026-10-20T09:00')['say'] as Json)['title'],
        'What’s due, right here',
      );
    });

    test('a task without a time is due on its day', () {
      final timeline =
          snapshot(
                student(work: []),
                tasks: [
                  WidgetWork(
                    id: 'task1',
                    title: 'Return books',
                    due: sast('2026-10-22T00:00')
                        .subtract(const Duration(seconds: 1)),
                    own: true,
                    wholeDay: true,
                  ),
                ],
              )['work']
              as Json;
      final tomorrow = rowAt(timeline, '2026-10-20T09:00');
      expect((tomorrow['figure'], tomorrow['unit']), ('1', 'day'));
      expect(rowAt(timeline, '2026-10-21T09:00')['figure'], 'Today');
      expect(
        frameAt(timeline, '2026-10-22T09:00')['note'],
        'Checked 2 days ago, 1 overdue',
      );
      final link = RidgeLink.parse(
        ((timeline['items'] as List).single as Json)['link'] as String,
      )!;
      expect((link.place, link.id), (RidgePlace.schedule, 'task1'));
      expect(link.date, DateTime.utc(2026, 10, 21));
    });

    test('an id that Ridge would refuse is left out of the link', () {
      final timeline =
          snapshot(
                student(
                  work: [
                    WidgetWork(
                      id: 'x' * 201,
                      title: 'Essay',
                      due: sast('2026-10-21T10:00'),
                    ),
                  ],
                ),
              )['work']
              as Json;
      final item = (timeline['items'] as List).single as Json;
      expect(item['link'], 'ridge://open/amathuba');
    });
  });

  group('Jammie', () {
    final checked = sast('2026-10-20T07:00');
    final routes = [
      route('1', [
        ['UPPER CAMPUS', 'KRAMER', 'TUGWELL'],
        for (var hour = 7; hour < 22; hour++)
          for (final minute in ['05', '35'])
            [
              '${'$hour'.padLeft(2, '0')}:$minute',
              '${'$hour'.padLeft(2, '0')}:${int.parse(minute) + 6}',
              '${'$hour'.padLeft(2, '0')}:${int.parse(minute) + 14}',
            ],
      ], checkedAt: checked),
      route(
        '9',
        [
          ['UPPER CAMPUS', 'CLAREMONT'],
          ['09:10', '09:25'],
          ['17:10', '17:25'],
        ],
        days: 'Daily',
        checkedAt: checked,
      ),
    ];
    const stop = 'UPPER CAMPUS';
    final timeline =
        snapshot(student(), routes: routes, stop: stop)['jammie'] as Json;

    test('agrees with the board in the app at every minute of the week', () {
      final trips = (timeline['trips'] as List).cast<Json>();
      final random = math.Random(4);
      for (var i = 0; i < 400; i++) {
        final at = now.add(Duration(seconds: random.nextInt(7 * 86400 - 1)));
        final board = jammieBoard(routes, stop, uctTime(at));
        final frame = (timeline['frames'] as List).cast<Json>().lastWhere(
          (frame) => frame['at'] as int <= at.millisecondsSinceEpoch,
        );
        final first = frame['trip'] as int, count = frame['count'] as int;
        expect(
          [for (final trip in trips.skip(first).take(count)) trip['at']],
          [for (final trip in board.trips.take(8)) trip.time],
          reason: '$at',
        );
        expect(frame.containsKey('label'), !board.today, reason: '$at');
      }
    });

    test('never claims more than a published time', () {
      for (final frame in (timeline['frames'] as List).cast<Json>()) {
        if (frame['note'] case final String note) {
          expect(note, startsWith('Timetable times'));
        }
      }
      expect(jsonEncode(timeline), isNot(contains('live')));
      expect(frameAt(timeline, '2026-10-20T09:00')['note'], 'Timetable times');
      expect(
        frameAt(timeline, '2026-10-23T09:00')['note'],
        'Timetable times, checked 3 days ago',
      );
      expect(
        frameAt(timeline, '2026-10-23T09:00')['brief'],
        'Timetable, 3 days old',
      );
    });

    test('moves on to the next day with buses, and says so', () {
      final evening = frameAt(timeline, '2026-10-20T22:00');
      expect(evening['label'], 'Tomorrow');
      expect(evening['why'], 'Today’s last Jammie has gone');
    });

    test('a holiday declared once has holiday times, as in the app', () {
      final election = PublicHolidays({
        DateTime.utc(2026, 10, 21): 'Local government elections',
      });
      List<Object?> widgetTimes(PublicHolidays? holidays) {
        final timeline =
            snapshot(
                  student(),
                  routes: routes,
                  stop: stop,
                  holidays: holidays,
                )['jammie']
                as Json;
        final frame = frameAt(timeline, '2026-10-21T08:30');
        expect(
          (frame['note'] as String).contains('public holiday'),
          holidays != null,
        );
        return [
          for (final trip
              in (timeline['trips'] as List)
                  .cast<Json>()
                  .skip(frame['trip'] as int)
                  .take(frame['count'] as int))
            trip['at'],
        ];
      }

      List<Object?> appTimes(PublicHolidays? holidays) => [
        for (final trip in jammieBoard(
          routes,
          stop,
          uctTime(sast('2026-10-21T08:30')),
          published: holidays,
        ).trips.take(8))
          trip.time,
      ];
      expect(widgetTimes(election), appTimes(election));
      expect(widgetTimes(null), appTimes(null));
      expect(widgetTimes(election), isNot(widgetTimes(null)));
    });

    test('ends by asking to be opened', () {
      final last = (timeline['frames'] as List).last as Json;
      expect((last['say'] as Json)['title'], 'Jammie times may have changed');
      expect(
        last['at'],
        now.add(const Duration(days: 7)).millisecondsSinceEpoch,
      );
    });

    test('says where a bus goes on to, and never its route’s name', () {
      List<String> trips(String stop, String at) {
        final timeline =
            snapshot(
                  student(),
                  at: sast(at),
                  routes: uctVacation,
                  stop: stop,
                )['jammie']
                as Json;
        return [
          for (final trip
              in (timeline['trips'] as List)
                  .cast<Json>()
                  .skip(frameAt(timeline, at)['trip'] as int)
                  .take(4))
            [trip['at'], trip['route'], trip['to'], trip['via']].join(' | '),
        ];
      }

      expect(trips('TUGWELL', '2026-12-24T12:05'), [
        '12:20 | 1 | To Upper Campus South | No arrival time',
        '12:20 | 5 | To Upper Campus North | No arrival time',
        '12:50 | 5 | To Forest Hill | via Mowbray',
        '13:00 | 11 | To Health Sciences | via Obz Square',
      ]);
      expect(
        trips('UC NORTH', '2026-12-24T09:40').first,
        '09:45 | 1/5 | To Tugwell | via Upper Campus South, Claremont, '
        'Mowbray, Forest Hill',
      );
      expect(
        trips('TUGWELL', '2026-12-27T09:12').first,
        '09:15 | 13/14 | Route 13/14 | Later stops not listed',
      );
    });

    test('without a stop it asks for one', () {
      final none = snapshot(student(), routes: routes)['jammie'] as Json;
      final say = frameAt(none, '2026-10-20T09:00')['say'] as Json;
      expect(say['detail'], contains('Choose your stop'));
    });

    test('on a public holiday does not claim that no bus runs', () {
      Json frame(String days, String time) => frameAt(
        snapshot(
              student(),
              // A Saturday, and the Day of Goodwill.
              at: DateTime.parse('2026-12-26T06:00:00+02:00'),
              stop: stop,
              routes: [
                route('13/14', [
                  ['UPPER CAMPUS', 'TUGWELL'],
                  ['09:10', '09:25'],
                ], days: 'Saturday & Sunday'),
                if (days.isNotEmpty)
                  route('1', [
                    ['UPPER CAMPUS', 'TUGWELL'],
                    ['08:10', '08:25'],
                  ], days: days),
              ],
            )['jammie']
            as Json,
        time,
      );
      final only = frame('', '2026-12-26T08:00');
      expect(only['label'], 'Tomorrow');
      expect(only['why'], 'Public holiday today');
      expect(
        frame('Weekend & Public Holiday', '2026-12-26T10:00')['why'],
        'The last listed Jammie has gone',
      );
    });

    test('published dates that have ended are not "no buses"', () {
      Json say(String notice, String days) =>
          frameAt(
                snapshot(
                      student(),
                      stop: stop,
                      routes: [
                        route(
                          '1',
                          [
                            ['UPPER CAMPUS', 'TUGWELL'],
                            ['09:10', '09:25'],
                          ],
                          notice: notice,
                          days: days,
                        ),
                      ],
                    )['jammie']
                    as Json,
                '2026-10-20T09:00',
              )['say']
              as Json;
      final over = say('1 FEBRUARY - 30 JUNE 2026', 'Daily');
      expect(over['title'], 'No Jammie times right now');
      expect(
        over['detail'],
        'UCT’s times from Upper Campus ended on 30 June. '
        'Look in Ridge for newer ones.',
      );
      expect((over['short'], over['brief']), ('Jammie times', 'Ended 30 Jun'));
      final ahead = say('1 NOVEMBER - 20 DECEMBER 2026', 'Daily');
      expect(ahead['detail'], contains('for this week'));
      expect(say('', 'On request')['title'], 'No Jammie this week');
    });

    test('no time is shown once the last sheet is over', () {
      // Written while the sheets were still on, and read days later.
      final all =
          snapshot(
                student(),
                stop: stop,
                routes: [
                  for (final number in ['1', '9'])
                    route(
                      number,
                      [
                        ['UPPER CAMPUS', 'TUGWELL'],
                        ['09:10', '09:25'],
                      ],
                      notice: '1 AUGUST - 22 OCTOBER 2026',
                      days: 'Daily',
                    ),
                ],
              )['jammie']
              as Json;
      expect(frameAt(all, '2026-10-22T09:00'), contains('trip'));
      for (final time in ['2026-10-22T09:11', '2026-10-24T08:00']) {
        final frame = frameAt(all, time);
        expect(frame, isNot(contains('trip')), reason: time);
        final say = frame['say'] as Json;
        expect(say['title'], 'No Jammie times right now');
        expect(
          say['brief'],
          time.contains('-22T') ? 'They end 22 Oct' : 'Ended 22 Oct',
        );
      }
    });

    test('two days after sheets that ended on 20 December', () {
      final all = snapshot(
        student(),
        at: DateTime.parse('2026-12-22T10:00:00+02:00'),
        stop: stop,
        routes: [
          for (final number in ['1', '9'])
            route(
              number,
              [
                ['UPPER CAMPUS', 'TUGWELL'],
                ['09:10', '09:25'],
                ['17:10', '17:25'],
              ],
              notice: '1 AUGUST - 20 DECEMBER 2026',
              days: 'Daily',
            ),
        ],
      );
      final frames = ((all['jammie'] as Json)['frames'] as List).cast<Json>();
      expect(frames.length, greaterThan(1));
      for (final frame in frames) {
        expect(frame, isNot(contains('trip')));
        expect(jsonEncode(frame), isNot(matches(RegExp(r'\d\d:\d\d'))));
        final say = frame['say'] as Json;
        // After a week without Ridge it is the widget itself that is old.
        if (frame == frames.last) {
          expect(say['brief'], 'Open Ridge');
          continue;
        }
        expect(say['detail'], contains('ended on 20 December'));
        expect(say['brief'], 'Ended 20 Dec');
      }
    });

    test('in a vacation goes by UCT’s PDFs, and ends with their dates', () {
      Json jammie({required bool read}) =>
          snapshot(
                student(),
                at: DateTime.parse('2027-01-08T10:00:00+02:00'),
                stop: stop,
                routes: [
                  route(
                    '1',
                    [
                      ['UPPER CAMPUS', 'TUGWELL'],
                      ['11:10', '11:25'],
                    ],
                    notice: '1 AUGUST - 20 DECEMBER 2026',
                    days: 'Daily',
                  ).withEditions([
                    ShuttleRoute(
                      id: '1',
                      number: '1',
                      name: 'Route 1',
                      notice: '',
                      sourceUrl: 'https://uct.ac.za/media/1',
                      dates: ShuttleServicePeriod(
                        DateTime.utc(2026, 12, 21),
                        DateTime.utc(2027, 1, 10),
                      ),
                      tabs: [
                        if (read)
                          Timetable(
                            label: 'Monday - Sunday',
                            gid: 'pdf-0',
                            rows: [
                              ['UPPER CAMPUS', 'TUGWELL'],
                              ['12:20', '12:35'],
                            ],
                          ),
                      ],
                    ),
                  ]),
                ],
              )['jammie']
              as Json;

      final all = jammie(read: true);
      expect(
        {for (final trip in (all['trips'] as List).cast<Json>()) trip['at']},
        {'12:20'},
      );
      expect(frameAt(all, '2027-01-10T09:00'), contains('trip'));
      for (final time in ['2027-01-10T12:21', '2027-01-11T09:00']) {
        final frame = frameAt(all, time);
        expect(frame, isNot(contains('trip')), reason: time);
        expect((frame['say'] as Json)['title'], 'No Jammie times right now');
      }

      final refused = jammie(read: false);
      final say = frameAt(refused, '2027-01-08T10:00')['say'] as Json;
      expect(say['title'], 'Today’s times are in a PDF');
      expect(say['brief'], 'In UCT’s PDF');
      expect(jsonEncode(refused), isNot(contains('11:10')));
    });

    test('a shorter form is there for every message', () {
      for (final all in [
        snapshot(const WidgetFacts()),
        snapshot(const WidgetFacts(owner: 'someone', lapsed: true)),
        snapshot(const WidgetFacts(owner: 'someone')),
        snapshot(student(classes: const [], work: const [])),
        snapshot(student(), routes: routes, stop: stop),
        snapshot(student(), stop: stop),
      ]) {
        for (final part in ['day', 'work', 'jammie']) {
          for (final frame
              in ((all[part] as Json)['frames'] as List).cast<Json>()) {
            if (frame['say'] case final Json say) {
              final title = (say['short'] ?? say['title']) as String;
              expect(title.length, lessThan(15), reason: title);
              expect(say['brief'], isNotNull, reason: title);
              expect((say['brief'] as String).length, lessThan(20));
            }
            if (frame['warn'] == true) {
              expect((frame['least'] as String).length, lessThan(16));
            }
          }
        }
      }
    });
  });

  test('the mountain follows the sun and the date turns at midnight', () {
    final sky = snapshot(student())['sky'] as Json;
    String scene(String time) => frameAt(sky, time)['scene'] as String;
    expect(scene('2026-10-20T08:30'), 'day');
    expect(scene('2026-10-20T18:00'), 'golden');
    expect(scene('2026-10-20T21:00'), 'night');
    expect(scene('2026-10-21T05:30'), 'dawn');
    expect(frameAt(sky, '2026-10-20T23:59')['date'], '20 October');
    expect(frameAt(sky, '2026-10-21T00:00')['date'], '21 October');
    expect((sky['frames'] as List).last, isNot(contains('date')));
  });

  test('a navy header still knows how light it is outside', () {
    final sky =
        widgetSnapshot(facts: student(), now: now, campusLight: false)['sky']
            as Json;
    for (final (time, light) in [
      ('2026-10-20T08:30', 'day'),
      ('2026-10-20T21:00', 'night'),
    ]) {
      final frame = frameAt(sky, time);
      expect((frame['scene'], frame['light']), ('navy', light), reason: time);
    }
  });

  test('every frame starts later than the one before', () {
    final all = snapshot(
      student(
        classes: [lecture('2026-10-20T10:00', end: '2026-10-20T10:45')],
        work: [],
      ),
    );
    for (final part in ['day', 'work', 'jammie', 'sky']) {
      final starts = [
        for (final frame in (all[part] as Json)['frames'] as List)
          (frame as Json)['at'] as int,
      ];
      expect(starts.first, now.millisecondsSinceEpoch, reason: part);
      expect([...starts]..sort(), starts, reason: part);
      expect(starts.toSet(), hasLength(starts.length), reason: part);
    }
  });

  test('only deadlines and course names are kept for the next start', () {
    final facts =
        student(
          work: [
            WidgetWork(id: 'a', title: 'Quiz', due: sast('2026-10-21T10:00')),
          ],
        ).withDay(
          lapsed: false,
          classes: [lecture('2026-10-20T10:00', end: '2026-10-20T10:45')],
          classesAt: now,
          classesUntil: sast('2026-11-02T00:00'),
          partial: false,
          exams: const [],
          nameOf: (code) => 'Parallel programming',
        );
    final saved = jsonEncode(facts.toJson());
    expect(saved, isNot(contains('Leslie')));
    final again = WidgetFacts.fromJson(
      Map<String, dynamic>.from(jsonDecode(saved) as Map),
    );
    expect(again.toJson(), facts.toJson());
    expect(again.work!.single.due, sast('2026-10-21T10:00'));

    // The saved classes come back first, and the names later.
    final restored = again.withDay(
      lapsed: false,
      classes: [lecture('2026-10-20T10:00', end: '2026-10-20T10:45')],
      classesAt: now,
      classesUntil: sast('2026-11-02T00:00'),
      partial: false,
      exams: const [],
      nameOf: (code) => null,
    );
    expect(restored.classes!.single.name, 'Parallel programming');
  });
}
