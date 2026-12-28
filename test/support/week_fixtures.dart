import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/amathuba/amathuba_activity.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Made-up weeks. Every course, title and date of work is invented.

/// The Monday of the week that most tests look at.
final weekMonday = DateTime.utc(2026, 10, 19);

/// The Sunday evening before it, on campus.
final weekSunday = DateTime.utc(2026, 10, 18, 18, 5);

StudentEvent _event(
  String calendar,
  String title,
  DateTime day,
  String from,
  String to, {
  String code = '',
  String venue = '',
  String details = '',
}) {
  DateTime at(String clock) => campusInstant(
    day.add(
      Duration(
        hours: int.parse(clock.substring(0, 2)),
        minutes: int.parse(clock.substring(3)),
      ),
    ),
  );
  return StudentEvent.fromJson({
    'desc1': title,
    'desc3': details,
    'courseCode': code,
    'start': at(from).toIso8601String(),
    'end': at(to).toIso8601String(),
    'locationDescription': venue,
  }, calendar: calendar);
}

/// Fourteen classes and a test on Thursday evening, in the week of [monday].
/// Tuesday is the full day and Friday the light one.
List<StudentEvent> fullWeek(DateTime monday) => [
  for (final (day, title, from, to, venue) in const [
    (0, 'CSC2002S/LEC', '08:00', '08:45', 'Leslie Social 2A'),
    (0, 'STA2004S/LEC', '10:00', '10:45', 'PD Hahn 4'),
    (0, 'MAM2000W/LEC', '11:00', '11:45', 'New Lecture Theatre'),
    (1, 'CSC2002S/LEC', '08:00', '08:45', 'Leslie Social 2A'),
    (1, 'STA2004S/LEC', '10:00', '10:45', 'PD Hahn 4'),
    (1, 'MAM2000W/LEC', '11:00', '11:45', 'New Lecture Theatre'),
    (1, 'CSC2002S/LAB', '14:00', '17:00', 'Computer Science, Senior Lab'),
    (2, 'CSC2002S/LEC', '08:00', '08:45', 'Leslie Social 2A'),
    (2, 'MAM2000W/LEC', '11:00', '11:45', 'New Lecture Theatre'),
    (2, 'STA2004S/TUT', '14:00', '15:45', 'Menzies 10'),
    (3, 'CSC2002S/LEC', '08:00', '08:45', 'Leslie Social 2A'),
    (3, 'STA2004S/LEC', '10:00', '10:45', 'PD Hahn 4'),
    (3, 'MAM2000W/TUT', '14:00', '14:45', 'Mathematics M203'),
    (4, 'STA2004S/LEC', '10:00', '10:45', 'PD Hahn 4'),
  ])
    _event(
      'Class timetable',
      title,
      monday.add(Duration(days: day)),
      from,
      to,
      code: title.substring(0, 8),
      venue: venue,
    ),
  _event(
    'Tests',
    'STA2004S Class test 2',
    monday.add(const Duration(days: 3)),
    '17:30',
    '19:00',
    code: 'STA2004S',
    venue: 'Sports Centre',
  ),
];

StudentEvent examOn(
  DateTime day,
  String course,
  String subject,
  String from,
  String to, {
  String venue = 'Sports Centre',
}) => _event(
  'Examinations',
  '$course Exam',
  day,
  from,
  to,
  code: course,
  details:
      '$subject\nReading time: 0hrs 15min\nWriting time: 2hrs\n$venue\n'
      'Seat#: 114',
);

/// Three exams from Monday 2 November.
final examMonday = DateTime.utc(2026, 11, 2);
final examWeek = [
  examOn(examMonday, 'STA2004S', 'Statistical theory', '09:00', '11:15'),
  examOn(
    examMonday.add(const Duration(days: 3)),
    'CSC2002S',
    'Parallel programming',
    '14:00',
    '16:15',
  ),
  examOn(
    examMonday.add(const Duration(days: 5)),
    'MAM2000W',
    'Advanced calculus',
    '09:00',
    '12:15',
    venue: 'Sarah Baartman Hall',
  ),
];

/// [due] is what the clocks on campus show.
AmathubaActivity work(
  String title,
  String course,
  DateTime due, {
  bool completed = false,
}) => AmathubaActivity.fromJson({
  'id': title,
  'dueDate': campusInstant(due).toIso8601String(),
  'completed': completed,
  'source': {
    'name': title,
    'organization': {'id': course, 'name': course},
  },
});

final weekWork = [
  work(
    'Assignment 4: Threads that share',
    'CSC2002S 2026 | Computer Science 2B',
    DateTime.utc(2026, 10, 21, 23, 59),
  ),
  work(
    'Problem set 7',
    'MAM2000W 2026 | Mathematics 2',
    DateTime.utc(2026, 10, 23, 12),
  ),
];

final hockey = PersonalEntry(
  id: 'hockey',
  title: 'Hockey practice',
  day: DateTime.utc(2026, 9, 8),
  from: 18 * 60 + 30,
  to: 20 * 60,
  kind: PersonalKind.sport,
  place: 'Green Mile',
  repeat: WeeklyRepeat(
    weekdays: const [DateTime.tuesday],
    until: DateTime.utc(2026, 11, 28),
  ),
);

final fundingForm = PersonalTask(
  id: 'form',
  title: 'Send in the funding form',
  created: DateTime.utc(2026, 10, 12),
  dueDay: DateTime.utc(2026, 10, 22),
);

/// A student whose UCT gives [events], or nobody.
class WeekPortal extends StudentPortal {
  WeekPortal({String? student, this.events = const [], this.missing = false})
    : super(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
      ) {
    if (student != null) become(StudentSession.active, student);
  }

  List<StudentEvent> events;

  /// The calendar with the tests does not load.
  bool missing;

  /// UCT gives no answer at all.
  bool fails = false;

  StudentSession _session = StudentSession.visitor;
  String? _account;
  int _sessions = 0;

  /// Another session, as the app tells them apart.
  @override
  int get generation => super.generation + _sessions;

  @override
  StudentSession get session => _session;

  @override
  bool get offline => session == StudentSession.unconfirmed;

  @override
  String? get account => _account;

  void become(StudentSession session, String? student) {
    _sessions++;
    _session = session;
    _account = student;
    authenticated = session == StudentSession.active;
    personId = authenticated ? student : null;
    if (student == null) examEvents = const [];
    notifyListeners();
  }

  void giveExams(List<StudentEvent> exams, DateTime at) {
    examEvents = exams;
    examsUpdated = at;
    notifyListeners();
  }

  /// What the portal does when the student signs out.
  @override
  Future<void> signOut() async => become(StudentSession.visitor, null);

  @override
  Future<bool> restore() async => false;

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async {
    if (fails) throw const PortalException('No answer');
    return CalendarFeed(
      events: [
        for (final event in events)
          if (!event.start!.isBefore(start) && event.start!.isBefore(end))
            event,
      ],
      errors: [if (missing) 'Couldn’t load Tests.'],
      calendars: const ['Class timetable', 'Tests', 'Examinations'],
    );
  }
}

/// A store of a made-up student, or of a visitor without [student]. [now] is
/// an instant.
Future<CampusStore> weekStore({
  required DateTime Function() now,
  String? student = 'student-1',
  List<StudentEvent> events = const [],
  bool missing = false,
  bool fails = false,
  LiveData? live,
  Iterable<PersonalEntry> entries = const [],
  Iterable<PersonalTask> tasks = const [],
  Map<String, Object> saved = const {},
}) async {
  SharedPreferences.setMockInitialValues(saved);
  final store = CampusStore(
    await SharedPreferences.getInstance(),
    portal: WeekPortal(student: student, events: events, missing: missing)
      ..fails = fails,
    client: MockClient((_) async => http.Response('', 503)),
    secondarySignOut: () async {},
    live: live,
    now: now,
  );
  await store.personal.saveEntries(entries);
  for (final task in tasks) {
    await store.personal.saveTask(task);
  }
  return store;
}

/// The store's classes for this week and the next, as the app has them.
Future<CampusBriefing> weekBriefing(
  CampusStore store,
  DateTime Function() now,
) async {
  final briefing = CampusBriefing(store.studentPortal, now: now);
  await briefing.refresh();
  return briefing;
}
