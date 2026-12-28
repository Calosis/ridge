import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/course_names.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/data/amathuba/amathuba_overview.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/mail/mail_models.dart';
import 'package:ridge/data/personal/personal_models.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/data/student_card/student_card.dart';
import 'package:ridge/features/amathuba/amathuba_overview.dart';
import 'package:ridge/features/amathuba/courses/amathuba_course_page.dart';
import 'package:ridge/features/amathuba/forget_amathuba.dart';
import 'package:ridge/features/campus/live_campus_page.dart';
import 'package:ridge/features/campus_info/academic_dates_page.dart';
import 'package:ridge/features/campus_info/campus_events_page.dart';
import 'package:ridge/features/campus_info/library_hours_page.dart';
import 'package:ridge/features/clubs/clubs_page.dart';
import 'package:ridge/features/exams/exams_page.dart';
import 'package:ridge/features/mail/mail_glance.dart';
import 'package:ridge/features/mail/outlook_page.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/features/shuttles/shuttles_page.dart';
import 'package:ridge/features/status/status_page.dart';
import 'package:ridge/features/student/results_view.dart';
import 'package:ridge/features/student_card/student_card_page.dart';
import 'package:ridge/features/today/tiles/tile_weather.dart';
import 'package:ridge/features/today/today_page.dart';
import 'package:ridge/features/week/week_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/landscape/welcome_scene.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../academic_year_fixture.dart';
import '../mail_fixture.dart';
import '../shuttle_widgets_test.dart' show ShuttleTestStore;
import '../support/amathuba_fixtures.dart';
import '../support/campus_info_fixtures.dart';
import '../support/clubs_fixtures.dart';
import '../support/status_fixtures.dart';
import '../support/student_card_fixtures.dart';
import '../support/today_fixtures.dart';
import 'campus_fixture.dart';
import 'gallery.dart';

/// The pictures of the README. Renew them all with
///
///     flutter test test/gallery/readme_pictures_test.dart \
///       --dart-define=RIDGE_SCREENSHOTS=true
///
/// Without the flag it skips them: the pages have galleries of their own.
///
/// Only Apple's simulator can draw the widgets of the iPhone. The workflow
/// .github/workflows/ios.yml does, and this lays its pictures out when it is
/// told where they are: `--dart-define=RIDGE_IPHONE_PICTURES=<folder>`.
///
/// They show the app's own pages on one Tuesday in October, and the week ahead
/// on the Sunday before. The student, their
/// classes, marks and messages are invented, and the map is a drawing.
const _folder = 'docs/screenshots';
const _iphone = String.fromEnvironment('RIDGE_IPHONE_PICTURES');

/// 10:12 on Tuesday 20 October 2026, the day on the pictures of the widgets.
final _now = DateTime.utc(2026, 10, 20, 10, 12);
final _instant = _now.subtract(const Duration(hours: 2));

const _name = 'Matthew Example';
const _phone = Size(384, 832);

/// Tall enough for the pins on Home.
const _tallPhone = Size(384, 880);

const _courses = {
  'CSC2002S': 'Parallel and concurrent programming',
  'INF2011S': 'Systems analysis',
  'STA2020S': 'Applied statistics',
  'PHI2043S': 'Business ethics',
};

// The student's week.

StudentEvent _class(
  int day,
  String from,
  String to,
  String code,
  String kind,
  String venue,
) => StudentEvent.fromJson({
  'desc1': '$code/$kind',
  'desc2': code,
  'courseCode': code,
  'locationDescription': venue,
  'start': '2026-10-${day}T$from:00+02:00',
  'end': '2026-10-${day}T$to:00+02:00',
}, calendar: 'Class timetable');

final _classes = [
  _class(19, '09:00', '09:45', 'CSC2002S', 'LEC', 'Leslie Social 2A'),
  _class(19, '11:00', '11:45', 'STA2020S', 'LEC', 'New Science LT 1'),
  _class(20, '08:00', '08:45', 'STA2020S', 'LEC', 'New Science LT 1'),
  _class(20, '10:00', '10:45', 'CSC2002S', 'LEC', 'Leslie Social 2A'),
  _class(20, '12:00', '12:45', 'INF2011S', 'LEC', 'Computer Science 302'),
  _class(20, '14:00', '15:30', 'PHI2043S', 'TUT', 'Beattie 114'),
  _class(21, '09:00', '09:45', 'PHI2043S', 'LEC', 'Leslie Social 2B'),
  _class(21, '14:00', '16:00', 'STA2020S', 'PRAC', 'PD Hahn 5'),
  _class(22, '10:00', '10:45', 'INF2011S', 'LEC', 'Computer Science 302'),
  _class(23, '10:00', '10:45', 'CSC2002S', 'LEC', 'Leslie Social 2A'),
];

StudentEvent _exam(
  String code,
  String day,
  String venue,
  String seat, {
  String from = '09:00',
  String to = '11:15',
}) => StudentEvent.fromJson({
  'description1': '$code Exam',
  'description2': '$code Paper 1',
  'description3':
      '${_courses[code]}\nReading time: 0hrs 15min\nWriting time: 2hrs\n'
      'Total duration: 2hrs 15min\n$venue\nSeat#: $seat',
  'courseCode': code,
  'start': '${day}T$from:00+02:00',
  'end': '${day}T$to:00+02:00',
}, calendar: 'Examinations');

final _exams = [
  _exam('CSC2002S', '2026-11-04', 'Sports Centre Hall 2', '214'),
  _exam(
    'STA2020S',
    '2026-11-09',
    'Sports Centre Hall 1',
    '87',
    from: '14:00',
    to: '16:15',
  ),
  _exam('INF2011S', '2026-11-16', 'Sports Centre Hall 2', '142'),
];

final _hockey = PersonalEntry(
  id: 'hockey',
  title: 'Hockey practice',
  day: DateTime.utc(2026, 10, 20),
  from: 17 * 60 + 30,
  to: 19 * 60,
  kind: PersonalKind.sport,
  place: 'Green Mile',
);

final _books = PersonalTask(
  id: 'books',
  title: 'Return library books',
  created: DateTime.utc(2026, 10, 12),
  dueDay: DateTime.utc(2026, 10, 23),
);

Map<String, dynamic> _work(String title, String code, String due) => {
  'id': title,
  'completed': false,
  'dueDate': '${due}T21:59:00Z',
  'source': {'name': title, 'organization': _site(code)},
};

final _due = [
  _work('Quiz 4: threads and locks', 'CSC2002S', '2026-10-20'),
  _work('Group report, first draft', 'INF2011S', '2026-10-22'),
  _work('Essay: Who owns a mistake?', 'PHI2043S', '2026-10-26'),
];

Map<String, dynamic> _site(String code) => {
  'id': graphId(_courses.keys.toList().indexOf(code) + 1),
  'name': '$code 2026 | ${_courses[code]}',
};

Map<String, dynamic> _update(
  String id,
  String code,
  String message,
  String at, {
  bool announcement = false,
}) => {
  'id': id,
  'message': message,
  'date': at,
  'organization': _site(code),
  if (announcement) 'announcementId': id else 'gradeId': id,
};

/// Everything to hand in for the first course.
const _folders = [
  ('Quiz 4: threads and locks', '2026-10-20T21:59:00Z'),
  ('Assignment 3: A faster search', '2026-10-30T21:59:00Z'),
  ('Practical 5', '2026-10-13T21:59:00Z'),
];

final _updates = [
  _update(
    'room',
    'CSC2002S',
    'Practical test moves to Scilab D',
    '2026-10-20T06:15:00Z',
    announcement: true,
  ),
  _update('test', 'STA2020S', 'Class test 2', '2026-10-19T13:20:00Z'),
];

final _notices = [
  CampusAlert.fromJson({
    'code': 'n1',
    'title': 'No water on Thursday morning',
    'message': 'From 07:00 to 11:00.',
    'date': '2026-10-20T08:12:00+02:00',
  }),
];

ShuttleRoute _route(
  String number,
  String name,
  List<String> stops,
  List<int> minutes, {
  required int first,
  required int every,
}) => ShuttleRoute(
  id: number,
  number: number,
  name: name,
  notice: 'Valid 7 September to 23 October 2026',
  sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
  checkedAt: DateTime.utc(2026, 10, 20, 8, 5),
  tabs: [
    Timetable(
      label: 'Mon - Fri',
      gid: '0',
      rows: [
        stops,
        for (var start = first; start < 22 * 60; start += every)
          [for (final after in minutes) _clock(start + after)],
      ],
    ),
  ],
);

String _clock(int minutes) =>
    '${'${minutes ~/ 60}'.padLeft(2, '0')}:${'${minutes % 60}'.padLeft(2, '0')}';

final _routes = [
  _route(
    '9A',
    'Claremont',
    ['UC SOUTH', 'ROCHESTER', 'CLAREMONT'],
    [0, 12, 24],
    first: 6 * 60 + 35,
    every: 15,
  ),
  _route(
    '2',
    'Tugwell',
    ['UC SOUTH', 'KRAMER', 'TUGWELL'],
    [0, 6, 15],
    first: 6 * 60 + 45,
    every: 20,
  ),
  _route(
    '8',
    'Hiddingh Campus',
    ['UC SOUTH', 'HIDDINGH CAMPUS'],
    [0, 24],
    first: 7 * 60 + 10,
    every: 60,
  ),
];

/// The invented student, signed in.
class _Student extends StudentPortal {
  _Student()
    : super(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
      ) {
    authenticated = true;
    personId = account;
    displayName = _name;
    updateExams(_exams);
    examsUpdated = _instant;
  }

  @override
  StudentSession get session => StudentSession.active;

  @override
  String? get account => '1001';

  @override
  Future<List<CampusAlert>> alerts() async => _notices;

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async =>
      CalendarFeed(
        events: [
          for (final event in _classes)
            if (!event.start!.isBefore(start) && event.start!.isBefore(end))
              event,
        ],
        errors: const [],
        calendars: const ['Class timetable'],
      );
}

Future<CampusStore> _studentStore({LiveData? live}) async {
  SharedPreferences.setMockInitialValues({
    'ridgeWelcomed': true,
    'jammieStops': ['UC SOUTH'],
  });
  FlutterSecureStorage.setMockInitialValues({});
  final store = CampusStore(
    await SharedPreferences.getInstance(),
    client: MockClient((_) async => http.Response('', 503)),
    portal: _Student(),
    live: live,
    now: () => _instant,
  )..routes = _routes;
  addTearDown(store.dispose);
  await store.personal.saveEntries([_hockey]);
  await store.personal.saveTask(_books);
  CourseNames.instance.fromAmathuba(_courses);
  addTearDown(CourseNames.instance.clear);
  return store;
}

// The pages.

Widget _docked(int index, Widget page) => Scaffold(
  resizeToAvoidBottomInset: false,
  body: RidgeDockLayout(
    index: index,
    onSelect: (_) {},
    onSearch: () {},
    child: page,
  ),
);

ScrollController _scroll() {
  final scroll = ScrollController();
  addTearDown(scroll.dispose);
  return scroll;
}

Future<Widget> _home(WidgetTester tester) async {
  final live = todayLive(_now);
  // Large pages are read off the main thread.
  await tester.runAsync(() => readCampusInfo(live, libraryEvents: false));
  final store = await _studentStore(live: live);
  await store.notices.refresh();
  CourseworkFeed.instance.publish([
    for (final item in _due) AmathubaActivity.fromJson(item),
  ], _instant);
  addTearDown(CourseworkFeed.instance.clear);
  MailGlance.writer(store.studentPortal).inboxLoaded(
    generation: store.studentPortal.generation,
    inbox: const MailFolder(id: 'i', name: 'Inbox', unread: 2, total: 40),
    messages: const [],
  );
  final briefing = CampusBriefing(store.studentPortal)
    ..events = _classes
    ..eventsAt = _instant
    ..eventsUntil = DateTime.utc(2026, 11, 1, 22)
    ..updatedAt = DateTime.now();
  final weather = CampusWeatherController(
    client: MockClient(
      (_) async => http.Response(
        jsonEncode(weatherReply(_now, code: 2, high: 24, low: 13, wind: 14)),
        200,
      ),
    ),
  );
  await weather.refresh();
  addTearDown(briefing.dispose);
  addTearDown(weather.dispose);
  return _docked(
    0,
    TodayPage(
      store: store,
      briefing: briefing,
      weather: weather,
      scrollController: _scroll(),
      onNavigate: (_) {},
      onProfile: () {},
      onSafety: () {},
      onSignIn: () {},
      onShuttle: () {},
    ),
  );
}

Future<Widget> _schedule(WidgetTester tester) async {
  final store = await _studentStore(live: await academicYearLive());
  await store.classes.open();
  final briefing = CampusBriefing(store.studentPortal, classes: store.classes);
  final sync = ExamSync(
    store.studentPortal,
    () => throw StateError('Not requested'),
  );
  final reminders = CalendarReminders(store.preferences, briefing);
  addTearDown(briefing.dispose);
  addTearDown(sync.dispose);
  addTearDown(reminders.dispose);
  return _docked(
    1,
    SchedulePage(
      store: store,
      briefing: briefing,
      examSync: sync,
      reminders: reminders,
      scrollController: _scroll(),
      onSignIn: () {},
    ),
  );
}

Future<Widget> _examPlan(WidgetTester tester) async {
  final store = await _studentStore(live: await academicYearLive());
  final sync = ExamSync(
    store.studentPortal,
    () => throw StateError('Not requested'),
    now: () => _instant,
  );
  addTearDown(sync.dispose);
  return ExamsPage(sync: sync, store: store);
}

/// The Amathuba tab with the time of the pictures. The page itself goes by the
/// clock of the computer.
Future<Widget> _amathuba(WidgetTester tester) async {
  final overview = (await tester.runAsync(() async {
    final overview = AmathubaOverviewController(
      await _learning(),
      now: () => _instant,
    );
    await overview.refresh();
    return overview;
  }))!;
  addTearDown(overview.dispose);
  return _docked(
    4,
    Builder(
      builder: (context) => RidgePage.tab(
        title: 'Amathuba',
        view: LandscapeView.amathuba,
        subtitle: 'Updated 10:12',
        scrollKey: 'amathuba-overview',
        maxWidth: RidgeSpace.maxWide,
        children: AmathubaOverview(
          controller: overview,
          open: (_, {from}) {},
          openWork: (_) {},
        ).sections(context),
      ),
    ),
  );
}

/// Amathuba as the student sees it.
Future<AmathubaClient> _learning() => learningClient((request) async {
  if (request.url.path.endsWith('/dropbox/folders/')) {
    return learningResponse([
      for (final (index, (title, due)) in _folders.indexed)
        {'Id': index + 1, 'Name': title, 'DueDate': due},
    ]);
  }
  if (request.url.path != '/graphql') return learningResponse([]);
  final body = jsonDecode(request.body) as Map;
  return learningResponse({
    'data': switch (body['operationName']) {
      'EnrollmentPage' => {
        'enrollmentPage': {
          'enrollments': [
            for (final (index, code) in _courses.keys.indexed)
              {
                'pinned': false,
                if (index == 0)
                  'notifications': {
                    'assignmentsCount': 1,
                    'discussionsCount': 2,
                  },
                'organization': {
                  ..._site(code),
                  'code': '${code}_2026',
                  'isActive': true,
                  'homeUrl': courseHome(index + 1),
                  'hasGradesEnabled': true,
                  'semester': {'name': 'Second semester'},
                },
              },
          ],
          'next': null,
        },
      },
      'ActivitiesSnapshot' => {
        'previous': <Object>[],
        'recent': <Object>[],
        'upcoming': _due,
      },
      'Activities' => {'activities': _due},
      'UpdateAlertsPage' => {
        'updateAlertsPage': {'alerts': _updates, 'next': null},
      },
      'UserGrade' => {
        'userGrade': {'id': 'test', 'name': 'Class test 2', 'value': '78%'},
      },
      _ => <String, dynamic>{},
    },
  });
});

Future<Widget> _course(WidgetTester tester) async {
  await tester.runAsync(forgetAmathuba);
  addTearDown(() => tester.runAsync(forgetAmathuba));
  final client = (await tester.runAsync(_learning))!;
  final courses = (await tester.runAsync(client.courses))!;
  return AmathubaCoursePage(course: courses.first, client: client);
}

/// The first year, which is over.
Future<Widget> _results(WidgetTester tester) async => RidgePage(
  title: 'Course results',
  subtitle: 'Your final course marks from PeopleSoft',
  maxWidth: RidgeSpace.maxWide,
  actions: [
    RidgeRoundButton(
      icon: PhosphorIconsRegular.arrowClockwise,
      label: 'Refresh course results',
      onTap: () {},
    ),
  ],
  children: [
    Builder(
      builder: (context) => resultsContent(context, [
        for (final (code, title, mark) in const [
          ('CSC1015F', 'Introduction to programming', '74'),
          ('CSC1016S', 'Objects and data', '69'),
          ('MAM1031F', 'Mathematics 1A', '58'),
          ('PHI1024F', 'Introduction to philosophy', '81'),
          ('STA1000S', 'Introductory statistics', '66'),
        ])
          CourseResult.fromJson({
            'courseCode': code,
            'courseTitle': title,
            'gradeFinal': mark,
          }),
      ]),
    ),
  ],
);

/// The Sunday evening before, when the week ahead is on Home.
final _sunday = DateTime.utc(2026, 10, 18, 18, 5);

Future<Widget> _week(WidgetTester tester) async {
  final live = await academicYearLive();
  await tester.runAsync(live.openAcademicYear);
  final store = await _studentStore(live: live);
  CourseworkFeed.instance.publish([
    for (final item in _due) AmathubaActivity.fromJson(item),
  ], campusInstant(_sunday));
  addTearDown(CourseworkFeed.instance.clear);
  final briefing = CampusBriefing(store.studentPortal)
    ..events = _classes
    ..eventsAt = campusInstant(_sunday)
    ..eventsUntil = DateTime.utc(2026, 11, 1, 22)
    ..updatedAt = campusInstant(_sunday);
  addTearDown(briefing.dispose);
  return WeekPage(store: store, briefing: briefing);
}

/// The IT department says that Amathuba has a problem.
Future<Widget> _down(WidgetTester tester) async {
  const problem = (
    'Problem affecting access to Amathuba',
    'Tue, 10/20/2026 - 09:41',
  );
  final pages = StatusPages(
    news: [
      problem,
      ('New laptops for student loans', 'Mon, 10/12/2026 - 11:02'),
    ],
    articles: {
      problem.$1: articlePage(problem.$1, [
        'Some students can’t sign in to Amathuba, and pages load slowly for '
            'others.',
        'We are working on it and will post an update when it is solved.',
      ], changed: '2026-10-20T10:05:00+0200'),
    },
    now: () => _instant,
  );
  DateTime ago(int minutes) => _instant.subtract(Duration(minutes: minutes));
  seeReach(
    answered: {
      'amathuba.uct.ac.za': ago(130),
      'graph.microsoft.com': ago(12),
      'uct.ombiel.co.uk': ago(4),
      'examtimetable.uct.ac.za': ago(5),
    },
    failed: {'amathuba.uct.ac.za': ago(3)},
  );
  final store = await _studentStore(live: pages.live);
  await tester.runAsync(store.status.look);
  return StatusPage(store: store);
}

Future<Widget> _mail(WidgetTester tester) async {
  final mailbox = FakeMailbox();
  for (final (id, name, subject, preview, at, read, files) in [
    (
      'test',
      'Naledi Mokoena',
      'Practical test moves to Scilab D',
      'Dear Class, the practical test moves to Scilab D on Friday at 14:00. Please bring your student card.',
      '2026-10-20T06:15:00Z',
      false,
      true,
    ),
    (
      'council',
      'Science Student Council',
      'Four questions about tutoring',
      'Help us make tutoring work better for you. It takes four minutes and closes on Friday.',
      '2026-10-20T05:30:00Z',
      false,
      false,
    ),
    (
      'news',
      'UCT Newsroom',
      'This week at UCT',
      'Plaza Day returns on Thursday, and the Baxter has student rush tickets.',
      '2026-10-20T04:00:00Z',
      true,
      false,
    ),
    (
      'group',
      'Liam Example',
      'Re: Group report',
      'I have done the interviews. Can we meet in the library after the lecture?',
      '2026-10-19T14:10:00Z',
      true,
      true,
    ),
    (
      'library',
      'UCT Libraries',
      'Two books are due on Friday',
      'Introduction to Algorithms and one other book are due back. Renew them online or at any branch.',
      '2026-10-19T07:00:00Z',
      true,
      false,
    ),
    (
      'hockey',
      'Hockey Club',
      'Away game on Saturday',
      'The bus leaves from the Sports Centre at 08:15. Bring both shirts.',
      '2026-10-16T09:20:00Z',
      true,
      false,
    ),
  ]) {
    mailbox.add(
      id,
      name: name,
      address: '$id@example.test',
      subject: subject,
      at: at,
      read: read,
      attachments: files,
      flagged: id == 'group',
      conversation: id,
    )['bodyPreview'] = preview;
  }
  FlutterSecureStorage.setMockInitialValues({});
  await tester.runAsync(mailbox.open);
  addTearDown(mailbox.close);
  return OutlookPage(portal: mailbox.portal, client: mailbox.client);
}

Future<Widget> _jammie(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({
    'jammieStops': ['UC SOUTH', 'TUGWELL'],
    'favorites': ['route:9A'],
  });
  final store = ShuttleTestStore(
    await SharedPreferences.getInstance(),
    notesReadAt: _instant,
  )..routes = _routes;
  addTearDown(store.dispose);
  return ShuttlesPage(store: store);
}

Future<Widget> _campus(WidgetTester tester) async {
  final store = await campusStore(saved: ['upper-2', 'upper-13']);
  addTearDown(store.dispose);
  return _docked(
    2,
    LiveCampusPage(store: store, tileProvider: SyntheticTiles()),
  );
}

Future<Widget> _libraries(WidgetTester tester) async {
  List<String> week(String day, String saturday, [String sunday = 'closed']) =>
      [for (var i = 0; i < 5; i++) day, saturday, sunday];
  final monday = DateTime.utc(2026, 10, 19);
  final live = campusInfoLive(
    now: () => _instant,
    instead: {
      'api_hours_grid': () => http.Response(
        libraryFeed([
          for (final (id, name, parent, hours) in [
            (1, 'Main Library', null, week('8am-12am', '9am-5pm')),
            (11, '24/7 Study Hall', 1, week('24', '24', '24')),
            (2, 'Law Library', null, week('8am-10pm', '9am-5pm')),
            (
              3,
              'Health Sciences Library',
              null,
              week('8:30am-10pm', '9am-1pm'),
            ),
            (
              4,
              'Built Environment Library',
              null,
              week('8:30am-5pm', 'closed'),
            ),
            (5, 'Music Library', null, week('8:30am-4:30pm', 'closed')),
          ])
            feedPlace(id, name, parent: parent, usual: hours, monday: monday),
        ]),
        200,
      ),
    },
  );
  await tester.runAsync(live.libraryHours.open);
  return LibraryHoursPage(store: await _studentStore(live: live));
}

Future<Widget> _dates(WidgetTester tester) async => AcademicDatesPage(
  store: await _studentStore(live: await academicYearLive(at: _instant)),
);

Future<Widget> _events(WidgetTester tester) async {
  final live = todayLive(_now);
  await tester.runAsync(() => readCampusInfo(live));
  return CampusEventsPage(store: await _studentStore(live: live));
}

Future<Widget> _clubs(WidgetTester tester) async {
  final store = await campusStore(live: clubsLive());
  addTearDown(store.dispose);
  await tester.runAsync(() => readClubs(store.live));
  for (final id in ['society.eveningchoir', 'sport.hockey']) {
    await store.followedClubs.set(id, followed: true);
  }
  return ClubsPage(store: store);
}

Future<Widget> _card(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  CardVault().install();
  final portal = CardPortal()..open('14', name: _name);
  final sources = FakeCardSources(portal)
    ..mail = () async => 'XMPMAT001@myuct.ac.za';
  final store = CampusStore(
    preferences,
    portal: portal,
    card: StudentCard(
      preferences,
      portal,
      sources: sources,
      now: () => _instant,
    ),
  );
  addTearDown(store.dispose);
  return StudentCardPage(store: store);
}

// Drawing.

/// Shows [page] on a screen with round corners and returns what it looks like.
Future<ui.Image> _draw(
  WidgetTester tester,
  Future<Widget> Function(WidgetTester tester) page, {
  Brightness look = Brightness.light,
  DateTime? now,
  Size size = _phone,
  double corner = 34,
  double sharpness = 1.3,
  (String, {double at})? heading,
  Future<void> Function()? then,
}) async {
  final child = await page(tester);
  final clock = CampusClock()..value = now ?? _now;
  addTearDown(clock.dispose);
  final shape = ridgeShape(corner);
  await pumpGallery(
    tester,
    child,
    brightness: look,
    size: size,
    insets: const EdgeInsets.only(top: 26, bottom: 18),
    settle: false,
    builder: (context, child) => ClockScope(
      clock: clock,
      child: RidgeSkyScope(
        weather: CampusWeatherKind.partlyCloudy,
        campusLight: true,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(
            shape: ridgeShape(
              corner,
              side: BorderSide(color: context.rc.line, width: 1.5),
            ),
          ),
          child: ClipPath(
            clipper: ShapeBorderClipper(shape: shape),
            child: child,
          ),
        ),
      ),
    ),
  );
  // Some pages ask outside the clock of the test.
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(Durations.short1));
    await tester.pumpAndSettle();
  }
  if (heading case (final text, :final at)) await _scrollTo(tester, text, at);
  if (then != null) {
    await then();
    await tester.pumpAndSettle();
  }
  expect(tester.takeException(), isNull);
  final image = await _capture(tester, sharpness);
  await tester.pumpWidget(const SizedBox());
  return image;
}

/// Scrolls the page until [heading] stands [at] this height.
Future<void> _scrollTo(WidgetTester tester, String heading, double at) async {
  final text = find.text(heading);
  final page = tester.state<ScrollableState>(find.byType(Scrollable).first);
  while (text.evaluate().isEmpty) {
    page.position.jumpTo(page.position.pixels + 200);
    await tester.pump();
  }
  page.position.jumpTo(page.position.pixels + tester.getTopLeft(text).dy - at);
  // The scenes move once when they come into view.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
  await tester.pumpAndSettle();
}

/// What is on the screen now, with [sharpness] pixels for each logical one.
Future<ui.Image> _capture(WidgetTester tester, double sharpness) async {
  tester.view
    ..physicalSize =
        tester.view.physicalSize / tester.view.devicePixelRatio * sharpness
    ..devicePixelRatio = sharpness;
  await tester.pumpAndSettle();
  return (await tester.runAsync(() {
    final view = tester.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    return layer.toImage(
      Offset.zero & view.size * view.flutterView.devicePixelRatio,
    );
  }))!;
}

Future<void> _save(WidgetTester tester, ui.Image image, String name) async {
  if (galleryShots) {
    await tester.runAsync(() async {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('$_folder/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
    });
  }
  image.dispose();
}

Widget _screen(ui.Image image, double width) {
  final height = width * image.height / image.width;
  return DecoratedBox(
    decoration: ShapeDecoration(
      shape: ridgeShape(34 * width / _phone.width),
      shadows: [
        BoxShadow(
          color: const Color(0xFF0B1018).withValues(alpha: .22),
          blurRadius: 34,
          offset: const Offset(0, 14),
        ),
      ],
    ),
    child: SizedBox(
      width: width,
      height: height,
      child: RawImage(
        image: image,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
      ),
    ),
  );
}

void main() {
  setUpAll(loadGalleryFonts);
  // The binding checks this after every test.
  void picture(String name, Future<void> Function(WidgetTester tester) draw) =>
      testWidgets(name, skip: !galleryShots, (tester) async {
        await draw(tester);
        debugDisableShadows = true;
      });

  final pages = <String, Future<Widget> Function(WidgetTester tester)>{
    'schedule': _schedule,
    'exams': _examPlan,
    'amathuba': _amathuba,
    'course': _course,
    'results': _results,
    'down': _down,
    'mail': _mail,
    'jammie': _jammie,
    'campus': _campus,
    'clubs': _clubs,
    'card': _card,
    'dates': _dates,
    'libraries': _libraries,
    'events': _events,
  };
  for (final MapEntry(key: name, value: page) in pages.entries) {
    picture(name, (tester) async {
      await _save(tester, await _draw(tester, page), name);
    });
  }

  picture('week', (tester) async {
    await _save(tester, await _draw(tester, _week, now: _sunday), 'week');
  });

  picture('weather', (tester) async {
    final image = await _draw(
      tester,
      _home,
      look: Brightness.dark,
      heading: ('On campus', at: 247),
      then: () => tester.tap(find.byType(SkyNow)),
    );
    await _save(tester, image, 'weather');
  });

  // The scene of the welcome page, as wide as the README. The dassie sits on it
  // by day and the owl by night.
  for (final (name, look, time) in [
    ('ridge', Brightness.light, _now),
    ('ridge-night', Brightness.dark, DateTime.utc(2026, 10, 20, 21, 40)),
  ]) {
    picture(name, (tester) async {
      const size = Size(1000, 440);
      await pumpGallery(
        tester,
        Builder(
          builder: (context) => ClipPath(
            clipper: ShapeBorderClipper(shape: ridgeShape(28)),
            child: WelcomeScene(
              frame: WelcomeFrame(
                size,
                insets: const EdgeInsets.only(top: 26),
                crest: size.height - 30,
              ),
              hour: WelcomeHour(time, look, context.rc.canvas),
              opening: const AlwaysStoppedAnimation(1),
            ),
          ),
        ),
        brightness: look,
        size: size,
        insets: EdgeInsets.zero,
      );
      await _save(tester, await _capture(tester, 1.7), name);
    });
  }

  // Home by day and by night, from its first screen down to the posters. The
  // background is clear, so that it suits both looks of GitHub.
  picture('home', (tester) async {
    final phones = [
      await _draw(tester, _home, size: _tallPhone, sharpness: 1.7),
      await _draw(
        tester,
        _home,
        size: _tallPhone,
        sharpness: 1.7,
        // The dock then covers a picture and no words.
        heading: ('On campus', at: 247),
      ),
      await _draw(
        tester,
        _home,
        size: _tallPhone,
        look: Brightness.dark,
        sharpness: 1.7,
      ),
      await _draw(
        tester,
        _home,
        size: _tallPhone,
        look: Brightness.dark,
        sharpness: 1.7,
        heading: ('Coming up', at: 112),
      ),
    ];
    await pumpGallery(
      tester,
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 22,
        children: [for (final image in phones) _screen(image, 222)],
      ),
      size: const Size(1000, 576),
      insets: EdgeInsets.zero,
    );
    await _save(tester, await _capture(tester, 1.7), 'home');
    for (final image in phones) {
      image.dispose();
    }
  });

  // The previews that Android shows in its list of widgets, and the app's icon.
  picture('widgets', (tester) async {
    const res = 'android/app/src/main/res';
    final images = (await tester.runAsync(
      () => Future.wait([
        for (final file in [
          for (final name in ['today', 'up_next', 'coursework', 'jammie'])
            '$res/drawable-xhdpi/widget_preview_$name.webp',
          'assets/branding/ridge-icon.png',
        ])
          File(file).readAsBytes().then(decodeImageFromList),
      ]),
    ))!;
    final [today, next, work, jammie] = [
      for (final image in images.take(4)) RawImage(image: image, scale: 2),
    ];
    final icon = SizedBox(
      width: 170,
      height: 176,
      child: Center(
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: ridgeShape(20)),
          child: RawImage(
            image: images.last,
            width: 76,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ),
    );
    Widget pair(Widget above, Widget below) => Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [above, below],
    );
    await pumpGallery(
      tester,
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [today, pair(next, work), pair(jammie, icon)],
      ),
      size: const Size(910, 372),
      insets: EdgeInsets.zero,
    );
    await _save(tester, await _capture(tester, 1.25), 'widgets');
    for (final image in images) {
      image.dispose();
    }
  });

  if (_iphone != '') {
    picture('widgets-iphone', (tester) async {
      final images = (await tester.runAsync(
        () => Future.wait([
          for (final name in [
            'today-large',
            'up-next-medium',
            'coursework-medium',
            'jammie-small',
            'today-small',
          ])
            File('$_iphone/$name-day.png')
                .readAsBytes()
                .then(decodeImageFromList),
        ]),
      ))!;
      final [today, next, work, jammie, small] = [
        for (final image in images)
          RawImage(image: image, scale: 3, filterQuality: FilterQuality.medium),
      ];
      Widget pair(Widget above, Widget below) => Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [above, below],
      );
      await pumpGallery(
        tester,
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [today, pair(next, work), pair(jammie, small)],
        ),
        size: const Size(910, 354),
        insets: EdgeInsets.zero,
      );
      await _save(tester, await _capture(tester, 1.25), 'widgets-iphone');
      for (final image in images) {
        image.dispose();
      }
    });
  }

  picture('tablet', (tester) async {
    await _save(
      tester,
      await _draw(
        tester,
        _home,
        // So high that the dock stands between two cards and covers neither.
        size: const Size(1194, 834),
        corner: 26,
        sharpness: 1.1,
      ),
      'tablet',
    );
  });
}
