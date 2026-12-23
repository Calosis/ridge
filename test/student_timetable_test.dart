import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/data/schedule/student_timetable.dart';

const _classes = 'Timetable', _tests = 'Tests';

StudentEvent _event(
  String title,
  DateTime start, {
  String calendar = _classes,
}) => StudentEvent.fromJson({
  'desc1': title,
  'locationDescription': 'Leslie Social 2A',
  'start': start.toIso8601String(),
  'end': start.add(const Duration(minutes: 45)).toIso8601String(),
}, calendar: calendar);

CalendarFeed _feed(
  List<StudentEvent> events, {
  List<String> errors = const [],
  List<String> calendars = const [_classes, _tests],
}) => CalendarFeed(events: events, errors: errors, calendars: calendars);

/// A made-up student on a made-up connection.
class _Portal extends StudentPortal {
  _Portal([this._state = StudentSession.unconfirmed, this._who = '1001']);

  StudentSession _state;
  String? _who;
  int _version = 0;
  bool asked = true;
  Future<CalendarFeed> Function(DateTime start, DateTime end)? answer;

  void become(StudentSession state, {String? who = '1001'}) {
    _version++;
    _state = state;
    _who = who;
    authenticated = state == StudentSession.active;
    notifyListeners();
  }

  @override
  StudentSession get session => _state;
  @override
  String? get account => _who;
  @override
  int get generation => _version;
  @override
  bool get offline => _state == StudentSession.unconfirmed && asked;
  @override
  Future<bool> restore() async => authenticated;
  @override
  Future<List<CampusAlert>> alerts() async => const [];
  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) =>
      answer?.call(start, end) ?? Future.error(Exception('No connection'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Wednesday 21 October 2026, 08:12 in Cape Town.
  var now = DateTime.utc(2026, 10, 21, 6, 12);
  final monday = DateTime.utc(2026, 10, 19);
  final lecture = _event('CSC2002S/LEC', DateTime.utc(2026, 10, 21, 7));
  final test1 = _event(
    'STA2020S Class Test',
    DateTime.utc(2026, 10, 23, 11),
    calendar: _tests,
  );

  setUp(() {
    now = DateTime.utc(2026, 10, 21, 6, 12);
    FlutterSecureStorage.setMockInitialValues({});
  });

  StudentTimetable open(_Portal portal) {
    final timetable = StudentTimetable(portal, now: () => now);
    addTearDown(timetable.dispose);
    addTearDown(portal.dispose);
    return timetable;
  }

  /// What the phone holds after UCT gave [feed] for two weeks at [now].
  Future<void> remember(CalendarFeed feed, {String who = '1001'}) async {
    final portal = _Portal(StudentSession.visitor, null);
    final timetable = open(portal);
    portal.answer = (_, _) async => feed;
    portal.become(StudentSession.active, who: who);
    await timetable.fetch(monday, weeks: 2);
    await timetable.open();
  }

  Future<String?> saved() async {
    await pumpEventQueue();
    return const FlutterSecureStorage().read(key: 'uct.timetable.v1');
  }

  List<String> titles(Iterable<StudentEvent>? events) => [
    for (final event in events ?? const <StudentEvent>[]) event.title,
  ];

  test('a start without a connection still has the classes', () async {
    await remember(_feed([lecture, test1]));
    now = now.add(const Duration(days: 1));

    final timetable = open(_Portal());
    await timetable.open();
    final week = timetable.week(DateTime.utc(2026, 10, 22))!;
    expect(titles(week.events), ['CSC2002S/LEC', 'STA2020S Class Test']);
    expect(week.events.first.location, 'Leslie Social 2A');
    expect(week.events.last.calendar, _tests);
    expect(week.savedAt, DateTime.utc(2026, 10, 21, 6, 12));
    expect(week.complete, isTrue);

    // Asked for and empty is an answer. Never asked for is not.
    expect(timetable.week(DateTime.utc(2026, 10, 28))!.events, isEmpty);
    expect(timetable.week(DateTime.utc(2026, 11, 2)), isNull);
  });

  test('weeks that are being asked for are not asked for again', () async {
    final portal = _Portal(StudentSession.active)..authenticated = true;
    final timetable = open(portal);
    final reply = Completer<CalendarFeed>();
    var asked = 0;
    portal.answer = (_, _) {
      asked++;
      return reply.future;
    };
    final both = timetable.fetch(monday, weeks: 2);
    final first = timetable.fetch(monday);
    final second = timetable.fetch(monday.add(const Duration(days: 7)));
    expect(asked, 1);
    reply.complete(_feed([lecture, test1]));
    expect(titles((await both).events), hasLength(2));
    expect(titles((await first).events), hasLength(2));
    expect((await second).events, isEmpty);

    await timetable.fetch(monday);
    expect(asked, 2, reason: 'that one is over');
  });

  test(
    'a calendar that did not load is filled in from shortly before',
    () async {
      final portal = _Portal(StudentSession.active)..authenticated = true;
      final timetable = open(portal);
      portal.answer = (_, _) async => _feed([lecture, test1]);
      await timetable.fetch(monday);
      await pumpEventQueue();

      portal.answer = (_, _) async =>
          _feed([lecture], errors: ['Couldn’t load $_tests.']);
      now = now.add(const Duration(days: 1));
      final filled = await timetable.fetch(monday);
      expect(titles(filled.events), ['CSC2002S/LEC', 'STA2020S Class Test']);
      expect(gapWords(filled), isNull);

      now = now.add(const Duration(days: 2));
      final gap = await timetable.fetch(monday);
      expect(titles(gap.events), ['CSC2002S/LEC']);
      expect(gapWords(gap), contains('a class may be missing here'));
    },
  );

  test('the briefing tries again by itself, later every time', () async {
    final portal = _Portal(StudentSession.active)..authenticated = true;
    final timetable = open(portal);
    final briefing = CampusBriefing(portal, classes: timetable, now: () => now);
    addTearDown(briefing.dispose);
    var asked = 0;
    portal.answer = (_, _) async {
      asked++;
      throw http.ClientException('offline');
    };
    await briefing.refresh();
    expect(asked, 1);
    Future<int> after(Duration pause) async {
      now = now.add(pause);
      await briefing.keepUp();
      return asked;
    }

    expect(await after(const Duration(seconds: 50)), 1);
    expect(await after(const Duration(seconds: 10)), 2);
    expect(await after(const Duration(minutes: 1)), 2);
    expect(await after(const Duration(minutes: 2)), 3);
    portal.answer = (_, _) async {
      asked++;
      return _feed([lecture]);
    };
    expect(await after(const Duration(minutes: 10)), 4);
    expect(briefing.error, isNull);
    expect(await after(const Duration(minutes: 20)), 4);
    expect(await after(const Duration(minutes: 10)), 5);
  });

  test('only the student whose classes they are sees them', () async {
    await remember(_feed([lecture]));

    final portal = _Portal(StudentSession.unconfirmed, '2002');
    final timetable = open(portal);
    await timetable.open();
    expect(timetable.week(monday), isNull);
    expect(await saved(), isNull);
  });

  test('signing out removes them, also when Ridge closes too soon', () async {
    await remember(_feed([lecture]));
    final portal = _Portal();
    final timetable = open(portal);
    await timetable.open();
    expect(timetable.week(monday), isNotNull);

    portal.become(StudentSession.visitor, who: null);
    expect(timetable.week(monday), isNull);
    await timetable.open();
    expect(await saved(), isNull);

    await remember(_feed([lecture]));
    await open(_Portal(StudentSession.visitor, null)).open();
    expect(await saved(), isNull);
  });

  test(
    'an ended session hides them and the same student has them back',
    () async {
      await remember(_feed([lecture]));
      final portal = _Portal();
      final timetable = open(portal);
      await timetable.open();

      portal.become(StudentSession.ended);
      expect(timetable.week(monday), isNull);
      portal.become(StudentSession.active);
      expect(titles(timetable.week(monday)?.events), ['CSC2002S/LEC']);
    },
  );

  test('an answer that arrives after an account switch is dropped', () async {
    final portal = _Portal(StudentSession.visitor, null);
    final timetable = open(portal);
    final late = Completer<CalendarFeed>();
    portal
      ..answer = ((_, _) => late.future)
      ..become(StudentSession.active);
    final asked = timetable.fetch(monday);

    portal.become(StudentSession.active, who: '2002');
    late.complete(_feed([lecture]));
    await asked;
    await timetable.open();
    expect(timetable.week(monday), isNull);
    expect(await saved(), isNull);
  });

  test('a new answer replaces the old one, and only a real one does', () async {
    await remember(_feed([lecture, test1]));
    final portal = _Portal(StudentSession.active);
    portal.authenticated = true;
    final timetable = open(portal);
    await timetable.open();

    // Neither a failure nor a reply that knows no calendars.
    await expectLater(timetable.fetch(monday), throwsException);
    portal.answer = (_, _) async => _feed([], calendars: []);
    await timetable.fetch(monday);
    await timetable.open();
    expect(timetable.week(monday)!.events, hasLength(2));

    // The lecture has moved, and the tests did not load this time.
    now = now.add(const Duration(hours: 3));
    portal.answer = (_, _) async => _feed(
      [_event('CSC2002S/LEC', DateTime.utc(2026, 10, 22, 9))],
      errors: ['Couldn’t load $_tests.'],
    );
    await timetable.fetch(monday);
    await timetable.open();
    final week = timetable.week(monday)!;
    expect(titles(week.events), ['CSC2002S/LEC', 'STA2020S Class Test']);
    expect(week.events.first.start, DateTime.utc(2026, 10, 22, 9));
    // As old as its oldest part.
    expect(week.savedAt, DateTime.utc(2026, 10, 21, 6, 12));

    // UCT says that the week is empty.
    portal.answer = (_, _) async => _feed([]);
    await timetable.fetch(monday);
    await timetable.open();
    expect(timetable.week(monday)!.events, isEmpty);
    expect(timetable.week(monday)!.complete, isTrue);
  });

  test('a calendar that never loaded leaves the week incomplete', () async {
    await remember(_feed([lecture], errors: ['Couldn’t load $_tests.']));
    final timetable = open(_Portal());
    await timetable.open();
    expect(timetable.week(monday)!.complete, isFalse);
    expect(timetable.week(monday)!.calendars, [_classes, _tests]);
  });

  test(
    'the portal says which calendar failed in words that are read',
    () async {
      http.Response json(Object value) => http.Response(jsonEncode(value), 200);
      final portal = StudentPortal(
        client: MockClient(
          (request) async => switch (request.url.path) {
            '/campusm/sso/state' => json({
              'personID': '1001',
              'profileID': studentProfileId,
              'firstname': 'Thandi',
              'authUserInfo': {'profileGroupId': '11769'},
            }),
            '/campusm/sso/calendars/CAL' => json({
              'calendars': [
                {'calType': 'one', 'description': _classes},
                {'calType': 'two', 'description': _tests},
                {'calType': 'three', 'description': 'Labs'},
              ],
            }),
            '/campusm/sso/cal2/one' => json({
              'events': [lecture.toJson()],
            }),
            '/campusm/sso/cal2/two' => http.Response('', 500),
            _ => json({
              'events': [
                {'desc1': 'A lab without a time'},
              ],
            }),
          },
        ),
        cookieReader: () async => 'uct=test',
        cookieWriter: (_, _) async {},
        cookieClearer: () async {},
      );
      final timetable = StudentTimetable(portal, now: () => now);
      addTearDown(timetable.dispose);
      addTearDown(portal.dispose);
      expect(await portal.restore(), isTrue);
      final feed = await timetable.fetch(monday);
      await timetable.open();

      expect(feed.errors, hasLength(2));
      final week = timetable.week(monday)!;
      expect(week.calendars, [_classes, 'Labs', _tests]);
      expect(titles(week.events), ['CSC2002S/LEC']);
      expect(week.complete, isFalse);

      // With the tests back, only the lab without a time is still in the way.
      final file = jsonDecode((await saved())!) as Map;
      final parts = (file['weeks'] as Map).values.single as Map;
      expect(parts['missing'], [_tests]);
      expect(parts['calendars']['Labs']['whole'], isFalse);
      expect(parts['calendars'][_classes]['whole'], isTrue);
    },
  );

  test('weeks begin on Monday at midnight in Cape Town', () async {
    await remember(
      _feed([
        // Sunday 25 October, 23:30, and Monday, 00:00.
        _event('Late', DateTime.utc(2026, 10, 25, 21, 30)),
        _event('Early', DateTime.utc(2026, 10, 25, 22)),
      ]),
    );
    final timetable = open(_Portal());
    await timetable.open();
    expect(titles(timetable.week(monday)?.events), ['Late']);
    expect(titles(timetable.week(DateTime.utc(2026, 10, 26))?.events), [
      'Early',
    ]);
  });

  group('the briefing', () {
    CampusBriefing briefed(_Portal portal, StudentTimetable classes) {
      final briefing = CampusBriefing(portal, classes: classes, now: () => now);
      addTearDown(briefing.dispose);
      return briefing;
    }

    test('has the saved classes until UCT answers', () async {
      await remember(_feed([lecture, test1]));
      final portal = _Portal();
      final classes = open(portal);
      final briefing = briefed(portal, classes);
      expect(briefing.events, isEmpty);
      expect(briefing.covers(monday), isFalse);

      now = now.add(const Duration(hours: 4));
      await classes.open();
      expect(briefing.events, hasLength(2));
      expect(briefing.savedAt, DateTime.utc(2026, 10, 21, 6, 12));
      expect(briefing.eventsAt, briefing.savedAt);
      expect(briefing.eventsUntil, DateTime.utc(2026, 11, 1, 22));
      // UCT was never asked about the first days of November.
      expect(briefing.covers(DateTime.utc(2026, 11, 1)), isTrue);
      expect(briefing.covers(DateTime.utc(2026, 11, 2)), isFalse);

      // The connection is back.
      final reply = Completer<CalendarFeed>();
      portal
        ..answer = ((_, _) => reply.future)
        ..become(StudentSession.active);
      expect(briefing.loading, isTrue);
      expect(briefing.events, hasLength(2));
      reply.complete(_feed([test1]));
      await pumpEventQueue();
      expect(titles(briefing.events), ['STA2020S Class Test']);
      expect(briefing.savedAt, isNull);
      expect(briefing.eventsAt, now);
      expect(briefing.covers(monday), isTrue);
    });

    test('keeps them, with their age, when the request fails', () async {
      await remember(_feed([lecture]));
      final portal = _Portal(StudentSession.active)..authenticated = true;
      final classes = open(portal);
      await classes.open();
      final briefing = briefed(portal, classes);
      await briefing.refresh();
      expect(briefing.trouble, isNotNull, reason: 'for a student who asked');
      expect(briefing.error, isNull);
      expect(titles(briefing.events), ['CSC2002S/LEC']);
      expect(briefing.savedAt, isNotNull);
    });

    test('drops them when the session has ended', () async {
      await remember(_feed([lecture]));
      final portal = _Portal();
      final classes = open(portal);
      await classes.open();
      final briefing = briefed(portal, classes);
      expect(briefing.events, isNotEmpty);
      portal.become(StudentSession.ended);
      expect(briefing.events, isEmpty);
      expect(briefing.eventsAt, isNull);
    });

    test('never takes next week for this one', () async {
      await remember(_feed([lecture]));
      // Two weeks later nothing is known about the present week.
      now = now.add(const Duration(days: 14));
      final portal = _Portal();
      final classes = open(portal);
      await classes.open();
      final briefing = briefed(portal, classes);
      expect(briefing.events, isEmpty);
      expect(briefing.savedAt, isNull);
      expect(briefing.covers(DateTime.utc(2026, 11, 4)), isFalse);
    });
  });
}
