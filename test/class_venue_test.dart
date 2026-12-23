import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/data/schedule/schedule_calendar.dart';

import 'support/personal_fixture.dart';

/// UCT's timetable for the weeks from 19 October 2026, to change at will.
class _Uct extends PersonalPortal {
  _Uct() : super(student: 'student-1');

  List<StudentEvent> events = [];

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async =>
      CalendarFeed(
        events: [
          for (final event in events)
            if (!event.start!.isBefore(start) && event.start!.isBefore(end))
              event,
        ],
        errors: const [],
        calendars: const ['Timetable PI'],
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final monday = DateTime.utc(2026, 10, 19);
  late _Uct uct;
  late CampusStore store;

  /// A class of 45 minutes on [day] at [hour], on campus.
  StudentEvent at(
    DateTime day,
    int hour, {
    String code = 'CSC2042S',
    String kind = 'LEC',
    String venue = '',
  }) => lesson(
    code,
    kind,
    day.add(Duration(hours: hour)),
    day.add(Duration(hours: hour, minutes: 45)),
    venue: venue,
  );

  DateTime day(int number, [int month = 10]) =>
      DateTime.utc(2026, month, number);

  /// Lectures on Monday and Wednesday at 10:00 for three weeks, and a tutorial
  /// after each on Wednesday. UCT gives no venue.
  List<StudentEvent> series({String wednesday = ''}) => [
    for (final week in [0, 7, 14]) ...[
      at(monday.add(Duration(days: week)), 10),
      at(monday.add(Duration(days: week + 2)), 10, venue: wednesday),
      at(monday.add(Duration(days: week + 2)), 11, kind: 'TUT'),
    ],
  ];

  Future<void> open({Map<String, Object> saved = const {}}) async {
    FlutterSecureStorage.setMockInitialValues({});
    uct = _Uct()..events = series();
    store = await personalStore(
      portal: uct,
      saved: saved,
      now: () => campusInstant(personalNow),
    );
  }

  Future<List<StudentEvent>> load() async {
    final feed = await store.classes.fetch(monday, weeks: 3);
    await store.classes.open();
    return feed.events;
  }

  Future<PersonalChange> place(
    StudentEvent event,
    String name, {
    Set<ClassSlot>? slots,
    bool once = false,
  }) => store.personal.placeClass(
    ClassVenue.forClass(
      ClassKey.of(event)!,
      id: store.personal.newId(),
      name: name,
      slots: slots,
      once: once,
    ),
    instead: store.personal.venueOf(event),
  );

  /// "21 LT 2" for every class with a venue.
  List<String> venues() => [
    for (final week in store.classes.weeksFrom(monday))
      for (final event in week.events)
        if (event.location.isNotEmpty)
          '${uctTime(event.start!).day}/${uctTime(event.start!).hour} '
              '${event.location}',
  ];

  group('which classes a venue is for', () {
    setUp(() async {
      await open();
      await load();
    });

    test('every week at that time, or only one day', () async {
      final wednesday = uct.events[1];
      await place(wednesday, 'LT 2');
      expect(venues(), ['21/10 LT 2', '28/10 LT 2', '4/10 LT 2']);

      // One day elsewhere comes before what holds for every week.
      await place(uct.events[4], 'LT 9', once: true);
      expect(venues(), ['21/10 LT 2', '28/10 LT 9', '4/10 LT 2']);
      expect(store.personal.venueOf(uct.events[4])!.day, day(28));
    });

    test('every lecture of the course, and one of them changed', () async {
      final wednesday = uct.events[1];
      final all = store.classes.seriesOf(wednesday).all!;
      expect(all, hasLength(2));
      await place(wednesday, 'LT 2', slots: all);
      expect(venues(), hasLength(6));

      await place(uct.events[0], 'LT 3');
      expect(venues().take(2), ['19/10 LT 3', '21/10 LT 2']);
      expect(store.personal.venues, hasLength(2));
    });

    test('a choice only where the timetable shows one', () async {
      final tutorial = uct.events[2];
      expect(store.classes.seriesOf(tutorial).weekly, (
        weekday: 3,
        minute: 11 * 60,
      ));
      expect(store.classes.seriesOf(tutorial).all, isNull);

      // UCT gives a venue for one of the lectures, so they are not all alike.
      uct.events = series(wednesday: 'Menzies 10');
      await load();
      expect(store.classes.seriesOf(uct.events[0]).all, isNull);

      // Nothing says that this happens again.
      final once = StudentEvent.fromJson({
        'desc1': 'CSC2042S guest talk',
        'start': '2026-10-23T13:00:00+02:00',
      }, calendar: 'Timetable PI');
      expect(store.classes.seriesOf(once).weekly, isNull);
    });

    test('undo, change and remove', () async {
      final wednesday = uct.events[1];
      final added = await place(wednesday, 'LT 2');
      await added.undo();
      expect(venues(), isEmpty);

      await place(wednesday, 'LT 2');
      final changed = await place(wednesday, 'LT 5');
      expect(store.personal.venues, hasLength(1));
      expect(venues().first, '21/10 LT 5');
      await changed.undo();
      expect(venues().first, '21/10 LT 2');

      final removed = await store.personal.removeVenue(
        store.personal.venueOf(wednesday)!,
      );
      expect(venues(), isEmpty);
      await removed.undo();
      expect(venues(), hasLength(3));
    });
  });

  group('it is the same class', () {
    test('whatever its title says, but not at another time', () async {
      await open();
      await place(at(day(21), 10), 'LT 2');
      final renamed = StudentEvent.fromJson({
        'desc1': 'CSC2042S Machine Learning/LEC',
        'desc2': 'CSC2042S',
        'start': '2026-10-28T10:00:00+02:00',
      }, calendar: 'Timetable PI');
      String of(StudentEvent event) =>
          store.classes.placedEvent(event).location;

      expect(of(renamed), 'LT 2');
      expect(of(at(day(28), 12)), isEmpty, reason: 'it moved');
      expect(of(at(day(29), 10)), isEmpty, reason: 'it moved');
      expect(of(at(day(28), 10, kind: 'TUT')), isEmpty);
      expect(of(at(day(28), 10, code: 'CSC2002S')), isEmpty);
    });

    test('not in the next semester, or a year later', () async {
      await open();
      await place(at(day(21), 10), 'LT 2');
      StudentEvent placed(DateTime day) =>
          store.classes.placedEvent(at(day, 10));

      expect(placed(DateTime.utc(2026, 11, 25)).location, 'LT 2');
      expect(placed(DateTime.utc(2027, 3, 3)).location, isEmpty);
      expect(placed(DateTime.utc(2027, 10, 20)).location, isEmpty);
    });

    test('what is left of an earlier semester goes with the next', () async {
      await open();
      final old = ClassVenue.forClass(
        ClassKey.of(at(DateTime.utc(2025, 10, 22), 10))!,
        id: 'old',
        name: 'LT 1',
      );
      await store.personal.placeClass(old);
      final change = await place(at(day(21), 10), 'LT 2');
      expect(store.personal.venues.values.single.name, 'LT 2');
      await change.undo();
      expect(store.personal.venues.keys, ['old']);
    });

    test('never an exam', () async {
      final exam = StudentEvent.fromJson({
        'desc1': 'CSC2042S/EXAM',
        'desc2': 'CSC2042S',
        'start': '2026-11-11T10:00:00+02:00',
      }, calendar: 'Examinations');
      expect(ClassKey.of(exam), isNull);

      await open();
      await place(at(DateTime.utc(2026, 11, 11), 10, kind: 'EXAM2'), 'LT 2');
      expect(store.classes.placedEvent(exam).location, isEmpty);
    });
  });

  group('UCT gives a venue later', () {
    late StudentEvent now;

    setUp(() async {
      await open();
      await load();
      await place(uct.events[1], 'LT 2');
      uct.events = series(wednesday: 'Menzies 10');
      now = (await load())[1];
    });

    test('it counts, and the student hears of it once', () async {
      expect(now.location, 'Menzies 10');
      expect(now.hasOwnVenue, isFalse);
      expect(now.ownVenue, 'LT 2', reason: 'nothing is lost');
      expect(venues().first, '21/10 Menzies 10');

      final own = store.personal.venueOf(now)!;
      expect(own.knowsOf('Menzies 10'), isFalse);
      await store.personal.answerVenue(own, 'Menzies 10');
      expect(store.personal.venueOf(now)!.knowsOf('menzies  10'), isTrue);
      expect(store.classes.placedEvent(now).location, 'Menzies 10');
      expect(store.personal.venueOf(now)!.knowsOf('Menzies 12'), isFalse);
    });

    test('the student keeps their own, against that venue only', () async {
      await store.personal.answerVenue(
        store.personal.venueOf(now)!,
        'Menzies 10',
        keep: true,
      );
      expect(venues().first, '21/10 LT 2');
      final kept = store.classes.placedEvent(now);
      expect(kept.givenLocation, 'Menzies 10');
      expect(kept.hasOwnVenue, isTrue);

      uct.events = series(wednesday: 'Beattie 114');
      expect((await load())[1].location, 'Beattie 114');

      uct.events = series(wednesday: 'Menzies 10');
      await store.personal.answerVenue(
        store.personal.venueOf(now)!,
        'Menzies 10',
        keep: false,
      );
      expect((await load())[1].location, 'Menzies 10');
    });

    test('the same place is no news', () {
      final own = store.personal.venueOf(now)!;
      expect(own.knowsOf(' lt  2 '), isTrue);
    });
  });

  test('who already holds classes hears of a venue', () async {
    await open();
    final briefing = CampusBriefing(uct, classes: store.classes);
    final calendar = ScheduleCalendar(uct, classes: store.classes);
    addTearDown(briefing.dispose);
    addTearDown(calendar.dispose);
    await calendar.showWeek(monday);
    briefing.events = [for (final event in calendar.feed!.events) event];
    briefing.eventsAt = personalNow;

    final added = await place(uct.events[1], 'LT 2');
    expect(briefing.events[1].location, 'LT 2');
    expect(calendar.feed!.events[1].location, 'LT 2');
    await added.undo();
    expect(briefing.events[1].location, isEmpty);
    expect(calendar.feed!.events[1].location, isEmpty);
  });

  test('the saved timetable keeps to what UCT said', () async {
    await open();
    await place(at(day(21), 10), 'LT 2');
    await load();
    await pumpEventQueue();
    final saved = await const FlutterSecureStorage().read(
      key: 'uct.timetable.v1',
    );
    expect(saved, contains('CSC2042S'));
    expect(saved, isNot(contains('LT 2')));
  });

  test('a venue leaves the reminder as it is', () async {
    await open();
    final starts = at(day(21), 14);
    final placed = StudentEvent.placed(starts, ownVenue: 'LT 2');
    List<PlannedReminder> plan(StudentEvent event) => [
      for (final reminder in planReminders(
        [event],
        const {'Timetable PI': 15},
        DateTime.utc(2026, 10, 21, 6),
      ))
        PlannedReminder.uct(reminder, exam: false),
    ];
    final before = plan(starts).single, after = plan(placed).single;
    expect(after.id, before.id);
    expect(after.at, before.at);
    expect(after.body, contains('LT 2'));
  });

  group('on this phone', () {
    test('per account, and gone with it', () async {
      await open();
      await place(at(day(21), 10), 'LT 2');
      expect(await store.personal.find(), ['class venues']);

      uct.signIn('student-2');
      await pumpEventQueue();
      expect(store.personal.venues, isEmpty);
      expect(store.classes.placedEvent(at(day(21), 10)).location, isEmpty);

      uct.leave();
      store.personal.signedOut();
      expect(store.personal.venues, isEmpty);
      expect(await store.personal.find('student-1'), ['class venues']);

      uct.signIn('student-1');
      await pumpEventQueue();
      expect(store.classes.placedEvent(at(day(21), 10)).location, 'LT 2');
      await store.personal.delete();
      expect(store.personal.venues, isEmpty);
      expect(await store.personal.find('student-1'), isEmpty);
    });

    test('an older document opens, and a damaged venue goes alone', () {
      final older = PersonalDocument.decode('{"version":1,"entries":[]}');
      expect(older.document.venues, isEmpty);

      final key = ClassKey.of(at(day(21), 10))!;
      final good = ClassVenue.forClass(
        key,
        id: 'a',
        name: 'LT 2',
        once: true,
      ).answered('Menzies 10', keep: true);
      final read = PersonalDocument.decode(
        jsonEncode({
          'version': 1,
          'venues': [
            good.toJson(),
            {...good.toJson(), 'id': 'b', 'name': ' '},
            {
              ...good.toJson(),
              'id': 'c',
              'slots': [
                [9, 600],
              ],
            },
            'nonsense',
          ],
        }),
      );
      expect(read.unread, 3);
      final kept = read.document.venues.values.single;
      expect(kept.toJson(), good.toJson());
      expect(kept.day, day(21));
      expect(kept.keepsOver('menzies 10'), isTrue);
      expect(kept.matches(key), isTrue);
      expect(
        PersonalDocument.decode(read.document.encode())
            .document
            .venues
            .values
            .single
            .toJson(),
        good.toJson(),
      );
    });
  });
}
