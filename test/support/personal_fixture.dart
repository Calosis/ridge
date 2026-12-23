import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/data/amathuba/amathuba_activity.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wednesday 21 October 2026, 10:18 on campus. Every name here is made up.
final personalNow = DateTime.utc(2026, 10, 21, 10, 18);

StudentEvent lesson(
  String code,
  String kind,
  DateTime start,
  DateTime end, {
  String venue = 'Leslie Social 2A',
}) => StudentEvent.fromJson({
  'desc1': '$code/$kind',
  'desc2': code,
  'desc3': kind,
  'locationDescription': venue,
  'start': campusInstant(start).toIso8601String(),
  'end': campusInstant(end).toIso8601String(),
}, calendar: 'Timetable PI');

/// Two lectures and a lab on every Wednesday and Thursday.
class PersonalPortal extends StudentPortal {
  PersonalPortal({String? student}) {
    if (student != null) signIn(student);
  }

  /// Fails like UCT's calendar does when it cannot be reached.
  bool fails = false;

  /// The classes arrive, the tests do not.
  bool testsFail = false;
  int requests = 0;

  StudentSession _session = StudentSession.visitor;
  String? _account;

  @override
  StudentSession get session => _session;

  @override
  String? get account => _account;

  void _become(StudentSession session, String? student) {
    _session = session;
    _account = student;
    authenticated = session == StudentSession.active;
    personId = authenticated ? student : null;
    notifyListeners();
  }

  void signIn(String student) => _become(StudentSession.active, student);

  /// UCT no longer accepts the session. Nobody signed out.
  void expire() => _become(StudentSession.ended, _account);

  /// A start without a signal, on a phone where [student] is signed in.
  void startOffline(String student) =>
      _become(StudentSession.unconfirmed, student);

  /// What the portal does when the student signs out.
  void leave() => _become(StudentSession.visitor, null);

  @override
  Future<void> signOut() async => leave();

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async {
    requests++;
    if (fails) throw Exception('offline');
    final first = campusDay(uctTime(start));
    final events = <StudentEvent>[];
    for (var i = 0; i < 7; i++) {
      final day = first.add(Duration(days: i));
      if (day.weekday != 3 && day.weekday != 4) continue;
      DateTime at(int hour, [int minute = 0]) =>
          day.add(Duration(hours: hour, minutes: minute));
      events.addAll([
        lesson('CSC2002S', 'LEC', at(9), at(9, 45)),
        lesson('STA2020S', 'LEC', at(11), at(11, 45), venue: 'Menzies 10'),
        lesson('CSC2042S', 'LAB', at(14), at(17), venue: 'PD Hahn 5'),
      ]);
    }
    return CalendarFeed(
      events: events,
      errors: [if (testsFail) 'Couldn’t load Tests.'],
      calendars: const ['Timetable PI', 'Tests'],
    );
  }
}

/// A phone that answers without being asked.
class FakePermission extends NotificationPermission {
  FakePermission(this.granted);

  final bool granted;

  @override
  Future<bool> request() async => granted;
}

Future<CampusStore> personalStore({
  String? student = 'student-1',
  PersonalPortal? portal,
  Map<String, Object> saved = const {},
  DateTime Function()? now,
}) async {
  SharedPreferences.setMockInitialValues(saved);
  final store = CampusStore(
    await SharedPreferences.getInstance(),
    portal: portal ?? PersonalPortal(student: student),
    // UCT's website, out of reach.
    client: MockClient((_) async => http.Response('', 503)),
    secondarySignOut: () async {},
    now: now,
  );
  store.content.positions = {
    for (final (id, name) in const [
      ('leslie', 'Leslie Social Science Building'),
      ('jagger', 'Jagger Library'),
      ('menzies', 'Menzies Building'),
      ('hahn', 'PD Hahn Building'),
      ('sports', 'UCT Sports Centre'),
      ('snape', 'Snape Building'),
    ])
      id: CampusPosition.fromJson(id, {
        'desc': name,
        'latitude': '-33.957',
        'longitude': '18.461',
      }),
  };
  final permission = NotificationPermission.instance;
  NotificationPermission.instance = FakePermission(true);
  addTearDown(() {
    NotificationPermission.instance = permission;
    CourseworkFeed.instance.clear();
    store.dispose();
  });
  return store;
}

PersonalTask task(
  String id,
  String title, {
  DateTime? day,
  int? time,
  String course = '',
  int? remind,
  DateTime? done,
}) => PersonalTask(
  id: id,
  title: title,
  created: DateTime.utc(2026, 10, 1),
  dueDay: day,
  dueTime: time,
  courseCode: course,
  remind: remind,
  done: done,
);

final workShift = PersonalEntry(
  id: 'shift',
  title: 'Shift at the bookshop',
  day: DateTime.utc(2026, 10, 21),
  from: 17 * 60,
  to: 20 * 60 + 30,
  kind: PersonalKind.work,
  place: 'Main Road, Rondebosch',
  remind: 60,
  note: 'Bring the storeroom key.',
  repeat: WeeklyRepeat(
    weekdays: const [DateTime.wednesday, DateTime.saturday],
    until: DateTime.utc(2026, 11, 28),
  ),
);

final studyGroup = PersonalEntry(
  id: 'group',
  title: 'Project group',
  day: DateTime.utc(2026, 10, 22),
  from: 12 * 60,
  to: 13 * 60 + 30,
  kind: PersonalKind.study,
  place: 'Jagger Library',
  placeId: 'jagger',
  courseCode: 'CSC2042S',
);

/// Enough for every group of the task page.
Future<void> addTasks(CampusStore store) async {
  for (final item in [
    task(
      'late',
      'Return the calculator to the lab',
      day: DateTime.utc(2026, 10, 20),
    ),
    task(
      'tut',
      'Tutorial 9, questions 1 to 4',
      day: DateTime.utc(2026, 10, 21),
      time: 16 * 60,
      course: 'STA2020S',
      remind: 60,
    ),
    task(
      'read',
      'Read chapter 7 before the lab',
      day: DateTime.utc(2026, 10, 22),
      course: 'CSC2042S',
    ),
    task(
      'form',
      'Residence form for next year',
      day: DateTime.utc(2026, 11, 13),
    ),
    task('email', 'Ask about the deferred test'),
    task('old', 'Print the poster', done: DateTime.utc(2026, 10, 19, 12)),
  ]) {
    await store.personal.saveTask(item);
  }
}

AmathubaActivity coursework(
  String id,
  String title,
  String course,
  DateTime due, {
  bool completed = false,
}) => AmathubaActivity.fromJson({
  'id': id,
  'completed': completed,
  'dueDate': campusInstant(due).toIso8601String(),
  'source': {
    'name': title,
    'url': 'https://amathuba.uct.ac.za/d2l/$id',
    'organization': {'id': course, 'name': course},
  },
});

void publishCoursework() => CourseworkFeed.instance.publish([
  coursework(
    'a1',
    'Assignment 3: model selection',
    'CSC2042S',
    DateTime.utc(2026, 10, 23, 23, 55),
  ),
  coursework('a2', 'Quiz 5', 'STA2020S', DateTime.utc(2026, 10, 21, 20)),
], campusInstant(personalNow));

/// The campus clock standing still, for `MaterialApp.builder`.
TransitionBuilder clockAt(DateTime now) {
  final clock = CampusClock()..value = now;
  addTearDown(clock.dispose);
  return (context, child) => ClockScope(clock: clock, child: child!);
}
