import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/data/amathuba/amathuba_overview.dart';
import 'package:ridge/data/study/mark_plan.dart';
import 'package:ridge/features/amathuba/amathuba_marks_page.dart';
import 'package:ridge/features/amathuba/amathuba_work_page.dart';
import 'package:ridge/features/amathuba/amathuba_updates_page.dart';
import 'package:ridge/features/amathuba/course_labels.dart';
import 'package:ridge/features/amathuba/courses/amathuba_course_page.dart';
import 'package:ridge/features/amathuba/courses/amathuba_courses_page.dart';
import 'package:ridge/features/amathuba/courses/course_cover.dart';
import 'package:ridge/features/amathuba/courses/course_marks.dart';
import 'package:ridge/features/amathuba/amathuba_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/amathuba_fixtures.dart';
import '../support/lecturer_texts.dart';
import 'gallery.dart';
import 'study_fixture.dart';

final _now = DateTime.now().toUtc();
final _year = _now.add(const Duration(hours: 2)).year;

String _at(Duration offset) => _now.add(offset).toIso8601String();

/// Invented courses in the shapes Amathuba uses, including a site whose code
/// is a generated one that must never reach the screen.
final _courses = [
  _course('1', 'CSC2002S', _year, 'Computer Science 2002', news: (2, 5)),
  _course('2', 'STA2004F', _year, 'Statistical Theory and Inference'),
  _course('3', 'MAM2010F', _year, 'Advanced Calculus', news: (1, 0)),
  _course('4', 'PHI2043S', _year, 'Business Ethics', pinned: true),
  _course('5', 'EGS2015S', _year, 'Society and Space', grades: false),
  {
    'pinned': false,
    'organization': {
      'id': graphId(6),
      'name': 'Science Orientation',
      'code': 'SCI_a173cce5-02a9-4b8e-9f11-0c5d2e7a6b10',
      'isActive': true,
      'homeUrl': 'https://amathuba.uct.ac.za/d2l/home/6',
      'hasGradesEnabled': false,
    },
  },
  for (final (id, code, title) in [
    ('11', 'CSC1015F', 'Computer Science 1015'),
    ('12', 'CSC1016S', 'Computer Science 1016'),
    ('13', 'MAM1000W', 'Mathematics 1000'),
    ('14', 'PHY1031F', 'General Physics A'),
  ])
    _course(id, code, _year - 1, title, active: false),
];

Map<String, dynamic> _course(
  String id,
  String code,
  int year,
  String title, {
  (int, int)? news,
  bool pinned = false,
  bool active = true,
  bool grades = true,
}) => {
  'pinned': pinned,
  if (news != null)
    'notifications': {'assignmentsCount': news.$1, 'discussionsCount': news.$2},
  'organization': {
    'id': graphId(id),
    'name': '$code $year | $title',
    'code': '${code}_$year',
    'isActive': active,
    'homeUrl': 'https://amathuba.uct.ac.za/d2l/home/$id',
    'hasGradesEnabled': grades,
    'semester': {
      'name': code.endsWith('F') ? 'First semester' : 'Second semester',
    },
  },
};

Map<String, dynamic> _organization(int index) {
  final course = _courses[index]['organization'] as Map;
  return {'id': course['id'], 'name': course['name']};
}

Map<String, dynamic> _activity(
  String id,
  int course,
  String title,
  Duration? due, {
  bool done = false,
}) => {
  'id': id,
  'completed': done,
  'dueDate': due == null ? null : _at(due),
  'source': {
    'name': title,
    'url': 'https://amathuba.uct.ac.za/d2l/activity/$id',
    'organization': _organization(course),
  },
};

final _work = [
  _activity('late', 1, 'Tutorial 6 write-up', const Duration(hours: -50)),
  _activity('soon', 0, 'Assignment 4: Concurrency', const Duration(hours: 7)),
  _activity('quiz', 2, 'Weekly quiz 9', const Duration(hours: 31)),
  _activity(
    'essay',
    3,
    'Essay: Is corporate responsibility a moral duty or good marketing?',
    const Duration(days: 4, hours: 3),
  ),
  _activity('later', 1, 'Practical 5', const Duration(days: 11)),
  _activity('reading', 4, 'Reading reflection', null),
  _activity(
    'done',
    0,
    'Assignment 3: Generics',
    const Duration(days: -5),
    done: true,
  ),
];

final _alerts = [
  _alert(
    'a1',
    0,
    'Practical test moves to the Scilab on Friday at 14:00',
    const Duration(hours: -2),
    announcement: true,
  ),
  _alert('g1', 1, 'Class test 2', const Duration(hours: -20), grade: true),
  _alert(
    'c1',
    2,
    'New content: Lagrange multipliers',
    const Duration(hours: -27),
  ),
  _alert('g2', 0, 'Assignment 3', const Duration(days: -3), grade: true),
  _alert(
    'a2',
    3,
    'Essay consultations this week',
    const Duration(days: -3, hours: -4),
    announcement: true,
  ),
  _alert('g3', 3, 'Essay 1', const Duration(days: -9), grade: true),
];

Map<String, dynamic> _alert(
  String id,
  int course,
  String message,
  Duration age, {
  bool announcement = false,
  bool grade = false,
}) => {
  'id': id,
  'message': message,
  'date': _at(age),
  'organization': _organization(course),
  if (announcement) 'announcementId': id,
  if (grade) 'gradeId': id,
};

const _marks = {
  'g1': ('Class test 2', '31 / 40', ''),
  'g2': ('Assignment 3: Generics', '86%', longFeedback),
  'g3': ('Essay 1', '64%', ''),
};

const _courseGrades = {
  '1': [
    ('m1', 'Assignment 1: Collections', '78%', ''),
    ('m2', 'Assignment 2: Recursion', '18 / 20', 'Clear and complete.'),
    ('m3', 'Assignment 3: Generics', '86%', 'Well structured.'),
    ('m4', 'Practical attendance', 'Complete', ''),
    ('m5', 'Class test 1', '27 / 45', ''),
  ],
  '2': [
    ('n1', 'Class test 1', '72%', ''),
    ('n2', 'Class test 2', '31 / 40', ''),
  ],
  '4': [('p1', 'Essay 1', '64%', '')],
};

enum _Case { rich, quiet, failing, slow }

/// Holds back the deadlines of [_Case.slow].
var _slow = Completer<void>();

Future<AmathubaClient> _client(_Case Function() state) => learningClient((
  request,
) async {
  final quiet = state() == _Case.quiet;
  if (state() == _Case.failing) return http.Response('', 503);
  final path = request.url.path;
  if (path == '/graphql') {
    final body = jsonDecode(request.body) as Map;
    final variables = body['variables'] as Map? ?? const {};
    if (state() == _Case.slow &&
        body['operationName'] == 'ActivitiesSnapshot') {
      await _slow.future;
    }
    return learningResponse({
      'data': switch (body['operationName']) {
        'EnrollmentPage' => {
          'enrollmentPage': {'enrollments': _courses, 'next': null},
        },
        'ActivitiesSnapshot' => {
          'previous': [],
          'recent': [],
          'upcoming': quiet ? [] : _work,
        },
        'Activities' => {'activities': quiet ? [] : _work},
        'UpdateAlertsPage' => {
          'updateAlertsPage': {
            'alerts': quiet ? [] : _alerts,
            'next': quiet ? null : 'older',
          },
        },
        'Announcement' => {
          'announcement': {
            'title': 'Practical test moves to the Scilab on Friday at 14:00',
            'bodyHtml': wordAnnouncement.replaceFirst(
              '/content/enforced/12345-CSC2002S_2026/map.png',
              labMap,
            ),
          },
        },
        'UserGrade' => {'userGrade': _mark(variables['gradeId'] as String)},
        'UserGrades' => {
          'userGrades': [
            for (final (id, name, value, feedback)
                in _courseGrades['${variables['orgId']}'.split('-')[1]] ??
                    const <(String, String, String, String)>[])
              {
                'id': id,
                'name': name,
                'value': value,
                if (feedback.isNotEmpty) 'feedback': {'text': feedback},
              },
          ],
        },
        _ => <String, dynamic>{},
      },
    });
  }
  if (path.contains('/news/')) {
    return learningResponse({
      'Id': 1,
      'Title': 'Practical test moves to the Scilab on Friday at 14:00',
      'Attachments': [
        {'FileId': 1, 'FileName': 'Seating plan.pdf', 'Size': 182400},
        {'FileId': 2, 'FileName': 'Extra time form.docx', 'Size': 48100},
      ],
    });
  }
  if (path.endsWith('/dropbox/folders/')) {
    return learningResponse([
      {
        'Id': 1,
        'Name': 'Assignment 4: Concurrency',
        'DueDate': _at(const Duration(hours: 7)),
      },
      {
        'Id': 2,
        'Name': 'Assignment 5: Networking',
        'DueDate': _at(const Duration(days: 12)),
      },
      for (var i = 3; i < 9; i++)
        {
          'Id': i,
          'Name': 'Practical ${i - 2}',
          'DueDate': _at(Duration(days: -3 * i)),
        },
    ]);
  }
  if (path.endsWith('/discussions/forums/')) {
    return learningResponse([
      {'ForumId': 2, 'Name': 'Practical questions'},
      {'ForumId': 3, 'Name': 'Test preparation'},
    ]);
  }
  if (path.endsWith('/groups/')) {
    return learningResponse({
      'Objects': [groupFixture(8)],
      'Next': null,
    });
  }
  if (path.endsWith('selfEnrollmentAvailable')) {
    return learningResponse({
      'Objects': [groupFixture(9)],
      'Next': null,
    });
  }
  if (path.endsWith('/groupcategories/')) {
    return learningResponse([categoryFixture()]);
  }
  return learningResponse([]);
});

Map<String, dynamic> _mark(String id) {
  final (name, value, feedback) = _marks[id]!;
  return {
    'id': id,
    'name': name,
    'value': value,
    if (feedback.isNotEmpty) 'feedback': {'text': feedback},
  };
}

/// Requests finish outside the test's own clock.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 60));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 4)),
    );
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadGalleryFonts);
  setUp(
    () => SharedPreferences.setMockInitialValues({
      // A visit yesterday, so the feed has something new.
      'amathuba.account.v1': '42',
      'amathuba.updatesSeen.v2.42': jsonEncode({
        'since': _at(const Duration(hours: -24)),
        'opened': <String>[],
      }),
    }),
  );

  Future<AmathubaClient> client(
    WidgetTester tester, [
    _Case Function()? state,
  ]) async =>
      (await tester.runAsync(() => _client(state ?? () => _Case.rich)))!;

  Widget tab(AmathubaClient api) =>
      Scaffold(body: AmathubaPage(embedded: true, client: api));

  Future<void> scroll(WidgetTester tester, double by) async {
    await tester.dragFrom(
      tester.getCenter(find.byType(MaterialApp)) + const Offset(0, 160),
      Offset(0, -by),
      kind: PointerDeviceKind.touch,
    );
    await tester.pumpAndSettle();
  }

  galleryTest('amathuba tab', (tester, brightness, look) async {
    final api = await client(tester);
    await pumpGallery(tester, tab(api), brightness: brightness, settle: false);
    await _settle(tester);
    await shoot(tester, 'amathuba-tab-top-$look');
    await scroll(tester, 420);
    await shoot(tester, 'amathuba-tab-middle-$look');
    await scroll(tester, 700);
    await shoot(tester, 'amathuba-tab-end-$look');
  });

  galleryTest('amathuba tab states', (tester, brightness, look) async {
    var state = _Case.quiet;
    final api = await client(tester, () => state);
    await pumpGallery(tester, tab(api), brightness: brightness, settle: false);
    await _settle(tester);
    await shoot(tester, 'amathuba-tab-quiet-$look');
    state = _Case.failing;
    await tester.tap(find.byTooltip('Amathuba options'));
    await tester.pumpAndSettle();
    await shoot(tester, 'amathuba-tab-options-$look');
    await tester.tap(find.text('Refresh now'));
    await _settle(tester);
    await shoot(tester, 'amathuba-tab-stale-$look');
    await tester.pumpWidget(const SizedBox());

    final offline = await client(tester, () => _Case.failing);
    await pumpGallery(
      tester,
      tab(offline),
      brightness: brightness,
      settle: false,
    );
    await _settle(tester);
    await shoot(tester, 'amathuba-tab-offline-$look');
    await tester.pumpWidget(const SizedBox());

    await tester.runAsync(offline.disconnect);
    await pumpGallery(tester, tab(offline), brightness: brightness);
    await shoot(tester, 'amathuba-tab-connect-$look');
  });

  galleryTest('amathuba tab waiting for the deadlines', (
    tester,
    brightness,
    look,
  ) async {
    final feed = CourseworkFeed.instance;
    addTearDown(feed.clear);
    _slow = Completer();
    final api = await client(tester, () => _Case.slow);
    await pumpGallery(tester, tab(api), brightness: brightness, settle: false);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
    }
    await shoot(tester, 'amathuba-tab-waiting-first-$look');
    feed.remembered.value = RememberedWork([
      for (final item in _work.take(5))
        AmathubaActivity.fromJson({
          ...item,
          'source': {
            'name': (item['source'] as Map)['name'],
            'organization': {
              'name': courseLabel(
                ((item['source'] as Map)['organization'] as Map)['name']
                    as String,
              ).code,
            },
          },
        }),
    ], _now.subtract(const Duration(days: 1)));
    await _settle(tester);
    await shoot(tester, 'amathuba-tab-waiting-$look');
    _slow.complete();
    await _settle(tester);
  });

  galleryTest('amathuba tab small', (tester, brightness, look) async {
    final api = await client(tester);
    await pumpGallery(
      tester,
      tab(api),
      brightness: brightness,
      size: smallPhone,
      textScale: 1.5,
      settle: false,
    );
    await _settle(tester);
    await shoot(tester, 'amathuba-tab-small-1-$look');
    await scroll(tester, 380);
    await shoot(tester, 'amathuba-tab-small-2-$look');
    await scroll(tester, 480);
    await shoot(tester, 'amathuba-tab-small-3-$look');
  });

  galleryTest('courses', (tester, brightness, look) async {
    final api = await client(tester);
    await pumpGallery(
      tester,
      AmathubaCoursesPage(client: api),
      brightness: brightness,
      settle: false,
    );
    await _settle(tester);
    expect(find.textContaining('a173cce5'), findsNothing);
    await shoot(tester, 'amathuba-courses-top-$look');
    await scroll(tester, 700);
    await shoot(tester, 'amathuba-courses-years-$look');
    await tester.enterText(find.byType(EditableText), 'zoology');
    await tester.pumpAndSettle();
    await shoot(tester, 'amathuba-courses-none-$look');
    await tester.pumpWidget(const SizedBox());

    await pumpGallery(
      tester,
      AmathubaCoursesPage(client: api, initialTab: 1),
      brightness: brightness,
      size: smallPhone,
      textScale: 1.5,
      settle: false,
    );
    await _settle(tester);
    await shoot(tester, 'amathuba-courses-small-$look');
  });

  galleryTest('course', (tester, brightness, look) async {
    final api = await client(tester);
    final courses = (await tester.runAsync(api.courses))!;
    await pumpGallery(
      tester,
      AmathubaCoursePage(course: courses.first, client: api),
      brightness: brightness,
      settle: false,
    );
    await _settle(tester);
    await shoot(tester, 'amathuba-course-work-$look');
    await scroll(tester, 60);
    await shoot(tester, 'amathuba-course-folding-$look');
    await scroll(tester, 400);
    await shoot(tester, 'amathuba-course-folded-$look');
    await scroll(tester, -200);
    await tester.tap(
      find.descendant(of: find.byType(RidgeDock), matching: find.text('Marks')),
    );
    await _settle(tester);
    await shoot(tester, 'amathuba-course-marks-$look');
    await tester.pumpWidget(const SizedBox());

    await pumpGallery(
      tester,
      AmathubaCoursePage(course: courses.first, client: api, initialTab: 3),
      brightness: brightness,
      size: smallPhone,
      textScale: 1.5,
      settle: false,
    );
    await _settle(tester);
    await shoot(tester, 'amathuba-course-small-$look');
  });

  galleryTest('course needs', (tester, brightness, look) async {
    final api = await client(tester);
    final courses = (await tester.runAsync(api.courses))!;
    final study = (await tester.runAsync(
      () => studyFixture(
        plans: const [
          MarkPlan(
            id: 'plan',
            amathubaId: '1',
            code: 'CSC2002S',
            title: 'Computer Science 2002',
            target: 70,
            parts: [
              CoursePart(
                id: 'test',
                name: 'Class test 1',
                weight: 40,
                marks: [PlanMark(id: 'mark', typed: 64)],
              ),
              CoursePart(id: 'exam', name: 'Exam', weight: 60),
            ],
          ),
        ],
      ),
    ))!;
    for (final (name, course, size, scale) in [
      ('answer', 0, phone, 1.0),
      ('ask', 1, phone, 1.0),
      ('small', 0, smallPhone, 1.5),
    ]) {
      await pumpGallery(
        tester,
        AmathubaCoursePage(
          course: courses.firstWhere((item) => item.id == graphId(course + 1)),
          client: api,
          store: study.store,
          initialTab: 3,
        ),
        brightness: brightness,
        size: size,
        textScale: scale,
        settle: false,
      );
      await _settle(tester);
      await shoot(tester, 'amathuba-course-needs-$name-$look');
      await tester.pumpWidget(const SizedBox());
    }
  });

  galleryTest('cover opens', (tester, brightness, look) async {
    final api = await client(tester);
    await pumpGallery(tester, tab(api), brightness: brightness, settle: false);
    await _settle(tester);
    await scroll(tester, 300);
    await tester.tap(find.byType(CourseCover).first);
    await tester.pump();
    for (final frame in [60, 90, 120]) {
      await tester.pump(Duration(milliseconds: frame));
      await shoot(tester, 'amathuba-open-$frame-$look');
    }
    await _settle(tester);
    expect(find.byType(AmathubaCoursePage), findsOneWidget);
  });

  galleryTest('marks', (tester, brightness, look) async {
    final api = await client(tester);
    await pumpGallery(tester, tab(api), brightness: brightness, settle: false);
    await _settle(tester);
    await scroll(tester, 1400);
    await tester.tap(find.text('Marks'));
    await _settle(tester);
    await shoot(tester, 'amathuba-marks-$look');
    await tester.tap(find.text('Assignment 3: Generics').first);
    await _settle(tester);
    await shoot(tester, 'amathuba-mark-$look');
  });

  galleryTest('updates', (tester, brightness, look) async {
    final api = await client(tester);
    await pumpGallery(
      tester,
      AmathubaUpdatesPage(client: api),
      brightness: brightness,
      settle: false,
    );
    await _settle(tester);
    await shoot(tester, 'amathuba-updates-$look');
    await tester.tap(find.textContaining('Practical test moves'));
    await _settle(tester);
    await shoot(tester, 'amathuba-announcement-$look');
    for (final part in const ['middle', 'end', 'files']) {
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -620));
      await _settle(tester);
      await shoot(tester, 'amathuba-announcement-$part-$look');
    }
    await tester.pumpWidget(const SizedBox());

    await pumpGallery(
      tester,
      AmathubaUpdatesPage(client: api),
      brightness: brightness,
      size: smallPhone,
      textScale: 1.5,
      settle: false,
    );
    await _settle(tester);
    await shoot(tester, 'amathuba-updates-small-$look');
  });

  galleryTest('work', (tester, brightness, look) async {
    final api = await client(tester);
    await pumpGallery(tester, tab(api), brightness: brightness, settle: false);
    await _settle(tester);
    await tester.tap(find.text('All work'));
    await _settle(tester);
    await shoot(tester, 'amathuba-work-$look');
    await tester.tap(find.text('Overdue').first);
    await tester.pumpAndSettle();
    await shoot(tester, 'amathuba-work-overdue-$look');
  });

  /// The pages start loading here, where requests can finish.
  Future<void> loaded(WidgetTester tester, String device) async {
    final page = tester.state<_ConnectedState>(find.byType(_Connected));
    await tester.runAsync(page.connect);
    await _settle(tester);
  }

  galleryDeviceTest(
    'amathuba-device-tab',
    () => _Connected(
      (context, overview) =>
          AmathubaPage(embedded: true, client: overview.client),
    ),
    visit: loaded,
  );
  galleryDeviceTest(
    'amathuba-device-courses',
    () => _Connected(
      (context, overview) => AmathubaCoursesPage(client: overview.client),
    ),
    visit: loaded,
  );
  galleryDeviceTest(
    'amathuba-device-course',
    () => _Connected(
      (context, overview) => AmathubaCoursePage(
        course: AmathubaCourse.fromJson(_courses[1]),
        client: overview.client,
      ),
    ),
    visit: loaded,
  );
  galleryDeviceTest(
    'amathuba-device-course-marks',
    () => _Connected(
      (context, overview) => AmathubaCoursePage(
        course: AmathubaCourse.fromJson(_courses[0]),
        client: overview.client,
        initialTab: 3,
      ),
    ),
    visit: loaded,
  );
  galleryDeviceTest(
    'amathuba-device-updates',
    () => _Connected(
      (context, overview) => AmathubaUpdatesPage(client: overview.client),
    ),
    visit: (tester, device) async {
      await loaded(tester, device);
      // Opens beside the list on a tablet and over it on a phone.
      if (device.startsWith('tablet')) {
        await tester.tap(find.textContaining('Practical test moves'));
        await _settle(tester);
      }
    },
  );
  galleryDeviceTest(
    'amathuba-device-announcement',
    () => _Connected(
      (context, overview) => AmathubaAnnouncementPage(
        id: 'a1',
        update: AmathubaUpdate.fromJson(_alerts.first),
        client: overview.client,
      ),
    ),
    visit: loaded,
  );
  galleryDeviceTest(
    'amathuba-device-mark',
    () => _Connected(
      (context, overview) => AmathubaGradeLoadPage(
        id: 'g2',
        update: AmathubaUpdate.fromJson(_alerts[3]),
        client: overview.client,
      ),
    ),
    visit: loaded,
  );
  galleryDeviceTest(
    'amathuba-device-marks',
    () => _Connected(
      (context, overview) => AmathubaMarksPage(overview: overview),
    ),
    visit: loaded,
  );
  galleryDeviceTest(
    'amathuba-device-work',
    () => _Connected(
      (context, overview) => AmathubaWorkPage(client: overview.client),
    ),
    visit: loaded,
  );
  galleryDeviceTest(
    'amathuba-device-connect',
    () => _Connected(
      (context, overview) =>
          AmathubaPage(embedded: true, client: overview.client),
      signedIn: false,
    ),
    visit: loaded,
  );

  _turnTest('a turned tablet keeps the open item, the filter and the scroll', (
    tester,
  ) async {
    final api = await client(tester);
    Future<void> turn(Size size) async {
      tester.view.physicalSize = size * 2;
      await tester.pumpAndSettle();
    }

    await pumpGallery(
      tester,
      AmathubaUpdatesPage(client: api),
      size: const Size(1280, 800),
      settle: false,
    );
    await _settle(tester);
    await tester.tap(find.text('Announcements'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Essay consultations this week'));
    await _settle(tester);
    expect(find.byType(AmathubaAnnouncementPage), findsOneWidget);
    expect(find.text('Class test 2'), findsNothing);

    await turn(const Size(412, 892));
    expect(find.byType(AmathubaAnnouncementPage), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(AmathubaAnnouncementPage), findsNothing);
    // Still only announcements.
    expect(find.text('Essay consultations this week'), findsOneWidget);
    expect(find.text('Class test 2'), findsNothing);

    await turn(const Size(1280, 800));
    expect(find.text('Class test 2'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  _turnTest(
    'an update opened beside a course can still be read and closed on a phone',
    (tester) async {
      final api = await client(tester);
      Future<void> turn(Size size) async {
        tester.view.physicalSize = size * 2;
        await tester.pumpAndSettle();
      }

      final course = AmathubaCourse.fromJson(_courses[0]);
      await pumpGallery(
        tester,
        AmathubaCoursePage(course: course, client: api),
        size: const Size(1280, 800),
        settle: false,
      );
      await _settle(tester);
      await tester.tap(
        find.text('Practical test moves to the Scilab on Friday at 14:00'),
      );
      await _settle(tester);
      expect(find.byType(AmathubaAnnouncementPage), findsOneWidget);

      await turn(const Size(412, 892));
      expect(find.byType(AmathubaAnnouncementPage), findsOneWidget);
      await tester.tap(
        // Not the one of the course underneath.
        find
            .descendant(
              of: find.byType(AmathubaAnnouncementPage),
              matching: find.byTooltip('Back'),
            )
            .hitTestable(),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AmathubaAnnouncementPage), findsNothing);
      // The course is there and answers.
      await tester.tap(find.text('Marks').hitTestable());
      await _settle(tester);
      expect(find.textContaining('verage of'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  _turnTest('a search for a course survives turning with large text', (
    tester,
  ) async {
    final api = await client(tester);
    await pumpGallery(
      tester,
      AmathubaCoursesPage(client: api),
      size: const Size(412, 892),
      textScale: 1.6,
      settle: false,
    );
    await _settle(tester);
    await tester.enterText(find.byType(EditableText), 'space');
    await tester.pumpAndSettle();
    expect(find.text('Society and Space'), findsOneWidget);
    expect(find.text('Business Ethics'), findsNothing);
    // Under each other upright, beside each other when turned.
    for (final size in const [Size(892, 412), Size(412, 892)]) {
      tester.view.physicalSize = size * 2;
      await tester.pumpAndSettle();
      expect(find.text('space'), findsOneWidget);
      expect(find.text('Society and Space'), findsOneWidget);
      expect(find.text('Business Ethics'), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });
}

/// Like [galleryTest], for a test that changes the size of the screen itself.
void _turnTest(String name, WidgetTesterCallback body) =>
    testWidgets(name, (tester) async {
      try {
        await body(tester);
      } finally {
        // Screenshots turn these on.
        debugDisableShadows = true;
      }
    });

/// Signs in to the invented Amathuba, then shows [page].
class _Connected extends StatefulWidget {
  const _Connected(this.page, {this.signedIn = true});

  final Widget Function(BuildContext, AmathubaOverviewController) page;
  final bool signedIn;

  @override
  State<_Connected> createState() => _ConnectedState();
}

class _ConnectedState extends State<_Connected> {
  AmathubaOverviewController? overview;

  Future<void> connect() async {
    final client = await _client(() => _Case.rich);
    if (!widget.signedIn) await client.disconnect();
    if (!mounted) return;
    setState(() => overview = AmathubaOverviewController(client));
    if (widget.signedIn) await overview!.refresh();
  }

  @override
  void dispose() {
    overview?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => switch (overview) {
    // Tabs sit in the shell's Scaffold; pages bring their own.
    final overview? => Material(
      color: context.rc.canvas,
      child: widget.page(context, overview),
    ),
    null => const SizedBox.shrink(),
  };
}
