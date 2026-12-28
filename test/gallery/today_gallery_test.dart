import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/course_names.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/data/amathuba/amathuba_activity.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/personal/personal_models.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/data/mail/mail_models.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/data/study/focus_log.dart';
import 'package:ridge/features/mail/mail_glance.dart';
import 'package:ridge/features/notices/notices_feed.dart';
import 'package:ridge/features/notices/ridge_notice.dart';
import 'package:ridge/features/today/tiles/tile_frame.dart';
import 'package:ridge/features/today/tiles/tile_small.dart';
import 'package:ridge/features/today/today_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/campus_info_fixtures.dart' show readCampusInfo;
import '../support/today_fixtures.dart';
import 'gallery.dart';

/// Everything here is made up: names, venues, seats and notices.
class _Portal extends StudentPortal {
  _Portal()
    : super(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
      );

  StudentSession state = StudentSession.visitor;

  @override
  StudentSession get session => state;

  @override
  bool get offline => state == StudentSession.unconfirmed;

  /// Whose student card it is.
  @override
  String? get account =>
      state == StudentSession.visitor ? null : 'XMPNOM${person.length}';

  String person = '';

  /// Null when UCT does not answer.
  List<CampusAlert>? inbox;

  @override
  Future<List<CampusAlert>> alerts() async =>
      inbox ?? (throw const PortalException('No answer'));
}

class _Briefing extends CampusBriefing {
  _Briefing(super.portal, {this.savedAt});

  @override
  final DateTime? savedAt;
}

/// The student's inbox, and one thing that is past its deadline.
class _Notices extends NoticesFeed {
  _Notices({required super.portal, required super.preferences});

  @override
  List<RidgeNotice> get all => [
    RidgeNotice(
      key: 'late',
      kind: NoticeKind.overdue,
      from: 'CSC2002S',
      title: 'Lab report 4: Cache timing',
      date: DateTime.utc(2026, 10, 19, 21, 59),
      unread: true,
      item: _coursework.first,
    ),
    ...super.all,
  ];

  @override
  NoticesSummary get summary => NoticesSummary.of(all);
}

StudentEvent _class(
  String day,
  String from,
  String to,
  String title, {
  String venue = '',
  String code = '',
}) => StudentEvent.fromJson({
  'desc1': title,
  'courseCode': code,
  'start': '${day}T$from:00+02:00',
  'end': '${day}T$to:00+02:00',
  'locationDescription': venue,
}, calendar: 'Class timetable');

StudentEvent _exam(
  String day,
  String course,
  String subject,
  String venue,
) => StudentEvent.fromJson({
  'description1': '$course Exam',
  'description2': '$course Paper 1',
  'description3':
      '$subject\nReading time: 0hrs 15min\nWriting time: 2hrs\nTotal duration: 2hrs 15min\n$venue\nSeat#: 114',
  'courseCode': course,
  'start': '${day}T09:00:00+02:00',
  'end': '${day}T11:15:00+02:00',
}, calendar: 'Examinations');

final _tuesday = [
  _class('2026-10-20', '08:00', '08:45', 'STA2004F/LEC', venue: 'PD Hahn 4'),
  _class(
    '2026-10-20',
    '10:00',
    '10:45',
    'CSC2002S/LEC',
    venue: 'Leslie Social Science 2A',
  ),
  _class(
    '2026-10-20',
    '11:00',
    '11:45',
    'MAM2000W/LEC',
    venue: 'New Lecture Theatre',
  ),
  _class(
    '2026-10-20',
    '14:00',
    '16:00',
    'INF2011S/WKS',
    venue: 'Computer Science Building, Senior Lab',
  ),
  _class('2026-10-20', '16:15', '17:00', 'Mentor group'),
  _class('2026-10-21', '09:00', '09:45', 'PHI1024F/TUT', venue: 'Beattie 114'),
];

final _notices = [
  CampusAlert.fromJson({
    'code': 'n1',
    'title': 'Water interruption on Upper Campus on Thursday',
    'message': 'Maintenance teams will close the main supply between 07:00 and 11:00. Residences on Lower Campus are not affected.',
    'date': '2026-10-20T08:12:00+02:00',
  }),
  CampusAlert.fromJson({
    'code': 'n2',
    'title': 'Library hours change for the exam period',
    'message': 'Main Library opens until midnight from Monday.',
    'date': '2026-10-19T15:00:00+02:00',
  }),
  CampusAlert.fromJson({
    'code': 'n3',
    'title': 'Nominations for class representatives are open',
    'message': 'Send your nomination to your faculty office.',
    'date': '2026-10-12T09:00:00+02:00',
    'read': 'Y',
  }),
];

AmathubaActivity _work(String title, String course, String due) =>
    AmathubaActivity.fromJson({
      'id': title,
      'dueDate': due,
      'source': {
        'name': title,
        'organization': {'id': course, 'name': course},
      },
    });

final _coursework = [
  _work(
    'Assignment 3: Sorting in parallel',
    'CSC2002S 2026 | Computer Science 2B',
    '2026-10-20T21:59:00Z',
  ),
  _work(
    'Reading response on Kant and the limits of reason',
    'PHI1024F 2026 | Introduction to Philosophy',
    '2026-10-22T21:59:00Z',
  ),
  _work(
    'Tutorial 8 hand-in',
    'MAM2000W 2026 | Mathematics 2',
    '2026-10-23T10:00:00Z',
  ),
];

final _own = [
  PersonalEntry(
    id: 'e1',
    title: 'Hockey practice',
    day: DateTime.utc(2026, 10, 20),
    from: 18 * 60,
    to: 19 * 60 + 30,
    kind: PersonalKind.sport,
    place: 'Green Mile',
  ),
  PersonalEntry(
    id: 'e2',
    title: 'Call home',
    day: DateTime.utc(2026, 10, 20),
    from: 12 * 60 + 30,
    to: 13 * 60,
  ),
];

final _tasks = [
  PersonalTask(
    id: 't1',
    title: 'Return the statistics textbook',
    created: DateTime.utc(2026, 10, 12),
    dueDay: DateTime.utc(2026, 10, 19),
  ),
];

/// The phone of a student. Long enough, a picture shows the whole page.
const _hand = Size(384, 832);
const _all = Size(384, 2800);

const _courseNames = {
  'CSC2002S': 'Computer Science 2B',
  'MAM2000W': 'Mathematics 2',
  'STA2004F': 'Statistical Theory',
};

ShuttleRoute _route(String number, String name, List<List<String>> rows) =>
    ShuttleRoute(
      id: number,
      number: number,
      name: name,
      notice: 'Valid 14 September to 20 December 2026',
      sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
      checkedAt: DateTime.utc(2026, 10, 20, 7),
      tabs: [
        for (final (i, label) in ['Mon - Fri', 'Sat - Sun'].indexed)
          Timetable(label: label, gid: '$i', rows: rows),
      ],
    );

final _routes = [
  _route('1', 'Claremont', [
    ['UC SOUTH', 'CLAREMONT', 'TUGWELL'],
    for (final h in ['07', '10', '11', '14', '17', '19'])
      ['$h:30', '$h:45', '$h:55'],
  ]),
  _route('9A', 'Obs Square', [
    ['UC NORTH', 'OBSERVATORY SQUARE'],
    ['10:40', '10:55'],
  ]),
];

typedef _Scene = ({
  String name,
  DateTime now,
  int weather,
  List<StudentEvent> events,
  List<StudentEvent> exams,
  bool signedIn,
  bool stop,
  int? unread,
  List<CampusAlert> notices,
  String? error,
  bool loading,
  bool own,
  String person,
  StudentSession session,
});

_Scene _scene(
  String name, {
  required DateTime now,
  int weather = 2,
  List<StudentEvent>? events,
  List<StudentEvent> exams = const [],
  bool signedIn = true,
  bool stop = true,
  int? unread = 3,
  List<CampusAlert>? notices,
  String? error,
  bool loading = false,
  bool own = false,
  String person = 'Nompumelelo Example',
  StudentSession? session,
}) => (
  name: name,
  now: now,
  weather: weather,
  events: events ?? _tuesday,
  exams: exams,
  signedIn: signedIn,
  stop: stop,
  unread: unread,
  notices: notices ?? _notices,
  error: error,
  loading: loading,
  own: own,
  person: person,
  session: session ?? (signedIn ? StudentSession.active : .visitor),
);

final _live = _scene(
  'live',
  now: DateTime.utc(2026, 10, 20, 10, 18),
  own: true,
);

final _longName = _scene(
  'longname',
  now: DateTime.utc(2026, 10, 20, 15, 10),
  person: 'Anna-Christina-Nomvula Example',
  own: true,
);

final _vacation = _scene(
  'vacation',
  now: DateTime.utc(2026, 12, 22, 14, 5),
  weather: 0,
  events: const [],
  unread: 0,
);

final _scenes = [
  _live,
  _scene(
    'exam',
    now: DateTime.utc(2026, 10, 20, 9, 20),
    weather: 0,
    exams: [
      _exam('2026-10-23', 'CSC2002S', 'Parallel programming', 'Sports Centre'),
      _exam('2026-10-28', 'MAM2000W', 'Advanced calculus', 'Jameson Hall'),
      _exam('2026-11-02', 'STA2004F', 'Statistical theory', 'Sports Centre'),
    ],
  ),
  // Two hours to spend on campus.
  _scene('gap', now: DateTime.utc(2026, 10, 20, 11, 55), weather: 1),
  // Exam time, and the student's own exams are not published yet.
  _scene(
    'examtime',
    now: DateTime.utc(2026, 11, 4, 10, 30),
    events: const [],
    notices: const [],
    unread: 0,
  ),
  _scene(
    'holiday',
    now: DateTime.utc(2026, 12, 25, 10, 5),
    weather: 0,
    events: const [],
    notices: const [],
    unread: 0,
  ),
  // The very first time, before anything has answered.
  _scene(
    'first',
    now: DateTime.utc(2026, 10, 20, 12, 10),
    weather: -1,
    events: const [],
    notices: const [],
    stop: false,
    unread: null,
    loading: true,
  ),
  _scene('done', now: DateTime.utc(2026, 10, 20, 18, 40), weather: 1),
  _scene(
    'free',
    now: DateTime.utc(2026, 10, 24, 13, 5),
    weather: 63,
    events: [
      _class(
        '2026-10-26',
        '08:00',
        '08:45',
        'STA2004F/LEC',
        venue: 'PD Hahn 4',
      ),
    ],
    exams: [
      _exam('2026-11-09', 'CSC2002S', 'Parallel programming', 'Sports Centre'),
    ],
    stop: false,
    unread: 0,
    notices: const [],
  ),
  _vacation,
  _scene(
    'free-offline',
    now: DateTime.utc(2026, 12, 22, 14, 5),
    weather: 1,
    events: const [],
    unread: 0,
  ),
  _scene(
    'last',
    now: DateTime.utc(2026, 10, 20, 15, 58),
    weather: 3,
    events: [_tuesday[3], _class('2026-10-20', '15:30', '16:15', 'Dentist')],
  ),
  _scene(
    'loading',
    now: DateTime.utc(2026, 10, 20, 7, 10),
    events: const [],
    notices: const [],
    unread: null,
    loading: true,
  ),
  _scene(
    'offline',
    now: DateTime.utc(2026, 10, 20, 21, 30),
    weather: -1,
    events: const [],
    notices: const [],
    unread: null,
    error: 'UCT isn’t answering right now. Try again in a few minutes.',
  ),
  _scene(
    'nosignal',
    now: DateTime.utc(2026, 10, 20, 11, 50),
    signedIn: false,
    session: StudentSession.unconfirmed,
    unread: null,
    own: true,
    exams: [
      _exam('2026-11-02', 'CSC2002S', 'Parallel programming', 'Sports Centre'),
    ],
  ),
  _scene(
    'nosignal-overdue',
    now: DateTime.utc(2026, 10, 20, 11, 50),
    signedIn: false,
    session: StudentSession.unconfirmed,
    unread: null,
  ),
  _scene(
    'ended',
    now: DateTime.utc(2026, 10, 20, 11, 50),
    signedIn: false,
    session: StudentSession.ended,
    unread: null,
  ),
  _scene(
    'visitor',
    now: DateTime.utc(2026, 10, 20, 7, 5),
    weather: 0,
    signedIn: false,
    stop: false,
  ),
  _scene(
    'examday',
    now: DateTime.utc(2026, 10, 20, 7, 40),
    exams: [
      _exam('2026-10-20', 'CSC2002S', 'Parallel programming', 'Sports Centre'),
      _exam('2026-10-28', 'MAM2000W', 'Advanced calculus', 'Jameson Hall'),
    ],
    events: _tuesday.sublist(2),
  ),
  _scene(
    'own',
    now: DateTime.utc(2026, 10, 20, 11, 50),
    signedIn: false,
    stop: false,
    own: true,
  ),
];

/// The page with everything it listens to, set up for [scene].
Future<(Widget, ScrollController)> _page(
  WidgetTester tester,
  _Scene scene,
) async {
  SharedPreferences.setMockInitialValues({
    'ridgeWelcomed': true,
    if (scene.stop) 'jammieStops': ['UC SOUTH'],
  });
  FlutterSecureStorage.setMockInitialValues({});
  final portal = _Portal()
    ..state = scene.session
    ..person = scene.person
    ..inbox = scene.error == null && !scene.loading ? scene.notices : null;
  if (scene.session != StudentSession.visitor) {
    portal
      ..authenticated = scene.signedIn
      ..displayName = scene.person
      ..examEvents = scene.exams
      ..examsUpdated = scene.now.subtract(const Duration(hours: 2));
  }
  final saved = scene.session == StudentSession.unconfirmed;
  final live =
      const {'free-offline', 'offline', 'loading', 'first'}.contains(scene.name)
      ? silentLive()
      : todayLive(
          scene.now,
          // Without a signal there are the copies from yesterday.
          read: saved ? scene.now.subtract(const Duration(hours: 27)) : null,
        );
  // Large pages are read off the main thread.
  await tester.runAsync(() async {
    await readCampusInfo(live, libraryEvents: false);
    for (final event in live.events.value.valueOrNull?.events ?? const []) {
      await live.feed(eventSource(event)).open();
    }
  });
  final preferences = await SharedPreferences.getInstance();
  final store = CampusStore(
    preferences,
    client: MockClient((_) async => http.Response('', 503)),
    portal: portal,
    notices: const {'last', 'nosignal-overdue'}.contains(scene.name)
        ? _Notices(portal: portal, preferences: preferences)
        : null,
    live: live,
  )..routes = scene.name == 'first' ? const [] : _routes;
  if (scene.name == 'examtime') {
    final log = const FocusLog().add(
      startedAt: store.study.focus.now,
      course: 'CSC2002S',
      title: '',
      studied: const Duration(hours: 6, minutes: 20),
    );
    await preferences.setString(
      'study.focus.v1.sample',
      jsonEncode({'weeks': log.toJson()}),
    );
    store.study.focus.use('sample');
  }
  await store.notices.refresh();
  if (scene.own) {
    await store.personal.saveEntries(_own);
    for (final task in _tasks) {
      await store.personal.saveTask(task);
    }
  }
  if ((scene.signedIn || saved) && scene.error == null && !scene.loading) {
    CourseNames.instance.fromAmathuba(_courseNames);
    CourseworkFeed.instance.publish(
      _coursework,
      // Campus time, two hours ahead of the instant.
      scene.now.subtract(const Duration(hours: 2, minutes: 5)),
    );
  } else {
    CourseNames.instance.clear();
    CourseworkFeed.instance.clear();
  }
  if (scene.unread case final unread?) {
    MailGlance.writer(portal).inboxLoaded(
      generation: portal.generation,
      inbox: MailFolder(id: 'i', name: 'Inbox', unread: unread, total: 40),
      messages: const [],
    );
  }
  final monday = DateTime.utc(
    scene.now.year,
    scene.now.month,
    scene.now.day - scene.now.weekday + 1,
  );
  final briefing = _Briefing(
    portal,
    savedAt: saved ? scene.now.subtract(const Duration(hours: 17)) : null,
  );
  if (scene.signedIn || saved) {
    briefing
      ..events = scene.events
      ..eventsAt = scene.now.subtract(const Duration(hours: 2))
      ..eventsUntil = scene.error == null && !scene.loading
          ? monday.add(const Duration(days: 14, hours: -2))
          : null
      ..error = scene.error
      ..loading = scene.loading
      ..updatedAt = scene.loading ? null : DateTime.now();
  }
  final weather = CampusWeatherController(
    client: MockClient(
      (_) async => scene.weather < 0
          ? http.Response('', 503)
          : http.Response(
              jsonEncode(
                weatherReply(
                  scene.now,
                  code: scene.weather,
                  high: scene.now.month == 12 ? 31 : 24,
                  low: scene.now.month == 12 ? 17 : 13,
                  wind: scene.now.month == 12 ? 28 : 14,
                  gusts: scene.now.month == 12 ? 36 : 22,
                  sunset: scene.now.month == 12 ? '19:57' : '18:59',
                  rain: scene.weather == 63
                      ? {for (var hour = 9; hour < 18; hour++) hour: 80}
                      : scene.weather == 3
                      ? {17: 55, 18: 70, 19: 80, 20: 60}
                      : const {},
                ),
              ),
              200,
            ),
    ),
  );
  await weather.refresh();
  final clock = CampusClock()..value = scene.now;
  final scroll = ScrollController();
  addTearDown(() {
    clock.dispose();
    weather.dispose();
    briefing.dispose();
    scroll.dispose();
    store.dispose();
  });
  return (
    ClockScope(
      clock: clock,
      child: RidgeSkyScope(
        weather: weather.reading?.kind,
        campusLight: true,
        child: Scaffold(
          body: RidgeDockLayout(
            index: 0,
            onSelect: (_) {},
            onSearch: () {},
            child: TodayPage(
              store: store,
              briefing: briefing,
              weather: weather,
              scrollController: scroll,
              onNavigate: (_) {},
              onProfile: () {},
              onSafety: () {},
              onSignIn: () {},
              onShuttle: () {},
            ),
          ),
        ),
      ),
    ),
    scroll,
  );
}

Future<ScrollController> _pump(
  WidgetTester tester,
  _Scene scene,
  Brightness brightness, {
  Size size = phone,
  double textScale = 1,
}) async {
  final (page, scroll) = await _page(tester, scene);
  await pumpGallery(
    tester,
    page,
    brightness: brightness,
    size: size,
    textScale: textScale,
    settle: !scene.loading,
  );
  return scroll;
}

void main() {
  setUpAll(() async {
    await loadGalleryFonts();
  });

  for (final scene in _scenes) {
    galleryTest('Today ${scene.name}', (tester, brightness, look) async {
      await _pump(tester, scene, brightness, size: _all);
      await shoot(tester, 'today-${scene.name}-all-$look');
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, scene, brightness, size: _hand);
      await shoot(tester, 'today-${scene.name}-$look');
      // How much of it stands on the first screen of common phones.
      if (scene == _vacation || scene == _live) {
        for (final (name, size) in const [
          ('first', Size(360, 780)),
          ('first-large', Size(412, 915)),
        ]) {
          await tester.pumpWidget(const SizedBox());
          await _pump(tester, scene, brightness, size: size);
          await shoot(tester, 'today-${scene.name}-$name-$look');
        }
      }
      if (scene == _live) {
        await tester.pumpWidget(const SizedBox());
        final scroll = await _pump(tester, scene, brightness, size: _hand);
        for (final offset in [70.0, 150.0, 600.0]) {
          scroll.jumpTo(offset.clamp(0, scroll.position.maxScrollExtent));
          await tester.pump(const Duration(milliseconds: 400));
          await shoot(tester, 'today-live-${offset.round()}-$look');
        }
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  // Whole pages, on the narrowest phone and with the largest text.
  for (final scene in [
    _live,
    _vacation,
    _scenes.firstWhere((s) => s.name == 'gap'),
    _scenes.firstWhere((s) => s.name == 'visitor'),
  ]) {
    galleryTest('Today whole ${scene.name}', (tester, brightness, look) async {
      for (final (name, size, text) in [
        ('narrow', const Size(320, 3000), 1.0),
        ('usual', const Size(360, 2900), 1.0),
        ('large-text', const Size(360, 6200), 2.0),
      ]) {
        await _pump(tester, scene, brightness, size: size, textScale: text);
        await shoot(tester, 'today-whole-${scene.name}-$name-$look');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  // Two small tiles share a row where mail is not pinned.
  galleryTest('Today small tiles', (tester, brightness, look) async {
    for (final (name, width, text) in [
      ('phone', 384.0, 1.0),
      ('narrow', 320.0, 1.0),
      ('large-text', 360.0, 1.5),
    ]) {
      Widget mail({bool half = false}) =>
          MailTile(unread: 12, at: 'at 08:13', half: half, onTap: () {});
      Widget study({bool half = false}) =>
          StudyTile(minutes: 1360, half: half, onTap: () {});
      await pumpGallery(
        tester,
        Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(RidgeSpace.gutter),
              child: Column(
                spacing: TileFrame.between,
                children: [
                  if (text == 1)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: TileFrame.between,
                        children: [
                          Expanded(child: mail(half: true)),
                          Expanded(child: study(half: true)),
                        ],
                      ),
                    ),
                  mail(),
                  study(),
                ],
              ),
            ),
          ),
        ),
        brightness: brightness,
        size: Size(width, 640),
        textScale: text,
      );
      await shoot(tester, 'today-small-tiles-$name-$look');
    }
  });

  galleryTest('Today sheets', (tester, brightness, look) async {
    await _pump(tester, _live, brightness, size: _all);
    await Scrollable.ensureVisible(
      tester.element(find.textContaining('Dry, up to')),
      alignment: .3,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Dry, up to'));
    await tester.pumpAndSettle();
    await shoot(tester, 'today-sheet-weather-$look');
    await tester.pumpWidget(const SizedBox());
    final scroll = await _pump(tester, _vacation, brightness, size: _hand);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    await shoot(tester, 'today-end-$look');
    await tester.tap(find.text('Edit Home'));
    await tester.pumpAndSettle();
    await shoot(tester, 'today-sheet-edit-$look');
    await tester.pumpWidget(const SizedBox());

    const small = Size(360, 780);
    await _pump(tester, _live, brightness, size: small, textScale: 2);
    await tester.scrollUntilVisible(
      find.textContaining('Dry, up to'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(find.textContaining('Dry, up to')),
      alignment: .3,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Dry, up to'));
    await tester.pumpAndSettle();
    await shoot(tester, 'today-sheet-weather-large-$look');
    await tester.pumpWidget(const SizedBox());
    final page = await _pump(
      tester,
      _vacation,
      brightness,
      size: small,
      textScale: 2,
    );
    page.jumpTo(page.position.maxScrollExtent);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Home'));
    await tester.pumpAndSettle();
    await shoot(tester, 'today-sheet-edit-large-$look');
    await tester.pumpWidget(const SizedBox());
  });

  // The real page needs its data first, so the device list is walked here
  // rather than by galleryDeviceTest.
  for (final scene in [
    _live,
    _vacation,
    _longName,
    _scenes.firstWhere((s) => s.name == 'exam'),
    _scenes.firstWhere((s) => s.name == 'visitor'),
  ]) {
    for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
      final name = scene == _live ? device : '${scene.name}-$device';
      galleryTest('Today on $name', (tester, brightness, look) async {
        final (page, scroll) = await _page(tester, scene);
        await pumpGallery(
          tester,
          page,
          brightness: brightness,
          size: spec.size,
          insets: spec.insets,
          textScale: spec.text,
        );
        await shoot(tester, 'today-on-$name-$look');
        // Everything below the fold has to fit as well.
        for (var at = 300.0; at < scroll.position.maxScrollExtent; at += 300) {
          scroll.jumpTo(at);
          await tester.pump();
        }
        scroll.jumpTo(scroll.position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
