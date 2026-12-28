import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/amathuba/amathuba_learning.dart';
import 'package:ridge/data/personal/personal_models.dart' show campusInstant;
import 'package:ridge/data/study/mark_plan.dart';
import 'package:ridge/data/study/study_desk.dart';
import 'package:ridge/features/notices/notices_feed.dart';
import 'package:ridge/features/notices/ridge_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../academic_year_fixture.dart';
import '../gallery/study_fixture.dart' show QuietAlerts, StudyPortal;
import 'amathuba_fixtures.dart';

/// Invented marks of invented courses, in the shapes that Amathuba gives them.
typedef MadeUpMark = (String id, String name, String value, String feedback);

/// A course without a list of marks releases none on Amathuba.
typedef MadeUpCourse = (
  int id,
  String code,
  String name,
  List<MadeUpMark>? marks,
);

const letter =
    '<p>Hi Sam,</p><p>Your thread pool is clean, and the shutdown is handled '
    'well. I like that you wrote a test for the case where the queue is full.</p>'
    '<p>Two things for next time:</p><ul><li>You lock the whole list for each '
    'read. A <code>ReadWriteLock</code> would let readers in together.</li>'
    '<li>Say in the report <b>why</b> you chose eight workers.</li></ul>'
    '<p>Come to the tutorial on Thursday if you want to go through it.</p>';

const plainMarks = <MadeUpMark>[
  ('m1', 'Assignment 1: Collections', '78 %', ''),
  ('m2', 'Assignment 2: Recursion', '18 / 20', 'Clear and complete.'),
  ('m3', 'Assignment 3: Thread pools', '86 %', letter),
  ('m4', 'Practical attendance', 'Complete', ''),
  ('m5', 'Class test 1', '27 / 45', ''),
];

const oneMark = <MadeUpMark>[('m5', 'Class test 1', '31 / 40', '')];

const wordMarks = <MadeUpMark>[
  ('w1', 'Reflective journal', 'Complete', 'Thoughtful, and well referenced.'),
  ('w2', 'Group presentation', 'B+', ''),
  ('w3', 'Tutorial attendance', 'Satisfactory', ''),
  ('w4', 'Site visit', 'Exempt', ''),
];

const oddMarks = <MadeUpMark>[
  ('o1', 'Quiz 1', '11 / 10', ''),
  ('o2', 'Quiz 2 (dropped)', '3 / 10', ''),
  ('o3', 'Bonus question', '108.5 %', ''),
  ('o4', 'Essay outline', 'Not released', ''),
  (
    'o5',
    'Case study: a comparative reading of public procurement law in Botswana '
        'and South Africa since 2003',
    '61.33 %',
    '',
  ),
  ('o6', 'Practice test', '0 %', ''),
  ('o7', 'Class test', '23 / 60', 'Please come and see me about question 3.'),
];

final manyMarks = <MadeUpMark>[
  for (var i = 1; i <= 24; i++)
    ('q$i', 'Weekly quiz $i', '${4 + (i * 5) % 7} / 10', ''),
  for (var i = 1; i <= 10; i++)
    (
      't$i',
      'Tutorial $i',
      i % 4 == 0 ? 'Complete' : '${58 + (i * 13) % 38} %',
      '',
    ),
  for (var i = 1; i <= 4; i++)
    ('a$i', 'Assignment $i', '${61 + i * 5}.5 %', i.isEven ? 'Good work.' : ''),
  ('ct1', 'Class test 1', '34 / 50', ''),
  ('ct2', 'Class test 2', '29 / 50', ''),
];

/// Named the way lecturers name them.
final longMarks = <MadeUpMark>[
  ('l1', ' LAB 2026 class quiz #9', '10 / 10', ''),
  ('l2', 'LAB1 Assignment: Threads [due 24 August 23:55 SAST]', '92 %', ''),
  ('l3', 'CSC2002S 2026 Kernel Assignment submission', '37 / 50', letter),
  ('l4', '1st test 2026 - Requires LockDown Browser', '71.5 %', ''),
  ('l5', 'Closed Practical: Thursday 3rd September', '100 %', ''),
  ('l6', 'Closed Practical: Tuesday 15th September', '64 %', ''),
  ('l7', 'Lab 2 Closed Practical: Thursday 3rd September', '88 %', ''),
  (
    'l8',
    'Operating Systems Closed Practical C: Tuesday 15th September',
    '76.5 %',
    '',
  ),
  ('l9', '2nd test 2026 - Requires LockDown Browser', '34 / 40', ''),
];

PlanMark _of(String id) => PlanMark(id: 'plan-$id', gradeId: id);

MarkPlan coursePlan(List<CoursePart> parts, {int target = 70}) => MarkPlan(
  id: 'plan',
  amathubaId: graphId(1),
  code: 'CSC2002S',
  title: 'Computer Science 2002',
  target: target,
  parts: parts,
);

/// Tests, assignments and an essay behind, and the exam ahead.
final weighed = coursePlan([
  CoursePart(id: 'test', name: 'Class test 1', weight: 15, marks: [_of('m5')]),
  CoursePart(
    id: 'work',
    name: 'Assignments',
    weight: 20,
    marks: [_of('m1'), _of('m2'), _of('m3')],
  ),
  const CoursePart(
    id: 'essay',
    name: 'Design essay',
    weight: 5,
    marks: [PlanMark(id: 'typed', typed: 61)],
  ),
  const CoursePart(id: 'exam', name: 'Exam', weight: 60),
]);

/// Everything is marked.
final finished = coursePlan([
  ...weighed.parts.take(3),
  const CoursePart(
    id: 'exam',
    name: 'Exam',
    weight: 60,
    marks: [PlanMark(id: 'typed-exam', typed: 68)],
  ),
]);

/// Low marks, and a target that can't be reached any more.
final steep = coursePlan(const [
  CoursePart(
    id: 'a',
    name: 'Test 1',
    weight: 25,
    marks: [PlanMark(id: 'ta', typed: 31)],
  ),
  CoursePart(
    id: 'b',
    name: 'Test 2',
    weight: 25,
    marks: [PlanMark(id: 'tb', typed: 42)],
  ),
  CoursePart(id: 'exam', name: 'Exam', weight: 50),
], target: 75);

/// Nothing marked yet.
final ahead = coursePlan(const [
  CoursePart(id: 'a', name: 'Class tests', weight: 25),
  CoursePart(id: 'b', name: 'Assignments', weight: 25),
  CoursePart(id: 'exam', name: 'Exam', weight: 50),
]);

/// Many small parts.
final fine = coursePlan([
  for (var i = 1; i <= 8; i++)
    CoursePart(
      id: 'q$i',
      name: 'Weekly quiz $i',
      weight: 2.5,
      marks: [_of('q$i')],
    ),
  for (var i = 1; i <= 4; i++)
    CoursePart(
      id: 'a$i',
      name: 'Assignment $i',
      weight: 5,
      marks: [_of('a$i')],
    ),
  CoursePart(
    id: 'ct',
    name: 'Class tests',
    weight: 20,
    marks: [_of('ct1'), _of('ct2')],
  ),
  const CoursePart(id: 'exam', name: 'Exam', weight: 40),
]);

final marksCourse = AmathubaCourse.fromJson({
  'organization': {
    'id': graphId(1),
    'name': 'CSC2002S 2026 | Computer Science 2002',
    'code': 'CSC2002S_2026',
    'homeUrl': 'https://amathuba.uct.ac.za/d2l/home/1',
    'hasGradesEnabled': true,
    'isActive': true,
    'semester': {'name': 'Second semester'},
  },
});

AmathubaGrade madeUpGrade(MadeUpMark mark) => AmathubaGrade.fromJson({
  'id': mark.$1,
  'name': mark.$2,
  'value': mark.$3,
  if (mark.$4.isNotEmpty) 'feedback': {'text': mark.$4},
});

/// Tuesday 20 October 2026, 11:18 on campus.
final marksNow = DateTime.utc(2026, 10, 20, 11, 18);

/// A mark that Amathuba announced [days] days before [marksNow].
AmathubaUpdate announced(String gradeId, String name, int days) =>
    AmathubaUpdate.fromJson({
      'id': 'alert-$gradeId',
      'message': name,
      'date': campusInstant(marksNow)
          .subtract(Duration(days: days, minutes: 47))
          .toIso8601String(),
      'organization': {
        'id': graphId(1),
        'name': 'CSC2002S 2026 | Computer Science 2002',
      },
      'gradeId': gradeId,
    });

/// What the bell already knows. It asks nobody.
class HeldNotices extends NoticesFeed {
  HeldNotices({
    required super.portal,
    required super.preferences,
    this.updates = const [],
    this.fresh = const {},
  });

  final List<AmathubaUpdate> updates;

  /// The marks that nobody has looked at.
  final Set<String> fresh;

  @override
  List<RidgeNotice> get all =>
      amathubaNotices(updates, isNew: (u) => fresh.contains(u.gradeId));

  @override
  Future<void> refresh({bool force = false}) async {}
}

typedef MarksFixture = ({CampusStore store, TransitionBuilder builder});

Future<MarksFixture> marksFixture({
  MarkPlan? plan,
  List<AmathubaUpdate> updates = const [],
  Set<String> fresh = const {},
  DateTime? now,
}) async {
  final preferences = await SharedPreferences.getInstance();
  final at = now ?? marksNow;
  final portal = StudyPortal();
  final desk = StudyDesk(
    preferences,
    portal,
    alerts: QuietAlerts(),
    clock: () => campusInstant(at),
  );
  final store = CampusStore(
    preferences,
    portal: portal,
    study: desk,
    notices: HeldNotices(
      portal: portal,
      preferences: preferences,
      updates: updates,
      fresh: fresh,
    ),
    live: await academicYearLive(),
  );
  final clock = CampusClock()..value = at;
  await desk.marks.open();
  if (plan != null) await desk.marks.save(plan);
  addTearDown(() {
    clock.dispose();
    store.dispose();
  });
  return (
    store: store,
    builder: (BuildContext context, Widget? child) =>
        ClockScope(clock: clock, child: child!),
  );
}

/// Invented courses with their marks. The last one releases none.
const fiveCourses = <MadeUpCourse>[
  (1, 'CSC2002S', 'Computer Science 2002', plainMarks),
  (
    2,
    'MAM2010F',
    'Advanced Calculus',
    [
      ('c1', 'Test 1', '41 / 60', ''),
      ('c2', 'Tutorial marks', '88 %', ''),
      ('c3', 'Test 2', '52.5 %', ''),
    ],
  ),
  (3, 'ECO2004S', 'Macroeconomics II', []),
  (4, 'PHI2043S', 'Business Ethics', wordMarks),
  (5, 'STA2005S', 'Linear Models', null),
];

/// A client for the page with the marks of all [courses]. Those in [failing]
/// don't answer, and those in [waiting] only when that is done.
Future<AmathubaClient> allMarksClient({
  List<MadeUpCourse> courses = fiveCourses,
  Set<int> failing = const {},
  Map<int, Future<void>> waiting = const {},
  bool newest = true,
}) => learningClient((request) async {
  if (request.url.path != '/graphql') return learningResponse([]);
  final asked = jsonDecode(request.body) as Map;
  final variables = asked['variables'] as Map? ?? const {};
  Map<String, dynamic> grade(MadeUpMark mark) => {
    'id': mark.$1,
    'name': mark.$2,
    'value': mark.$3,
    if (mark.$4.isNotEmpty) 'feedback': {'text': mark.$4},
  };
  Map<String, dynamic> alert(String id, String name, int days, int course) => {
    '__typename': 'GradeReleasedAlert',
    'id': 'alert-$id',
    'gradeId': id,
    'message': name,
    'date': campusInstant(marksNow)
        .subtract(Duration(days: days, minutes: 47))
        .toIso8601String(),
    'organization': {
      'id': graphId(course),
      'name': '${courses[course - 1].$2} 2026 | ${courses[course - 1].$3}',
    },
  };
  final text = asked['query'].toString();
  final asks = jsonEncode(variables);
  final course = asked['operationName'] == 'UserGrades'
      ? courses.firstWhere((course) => asks.contains(graphId(course.$1)))
      : null;
  if (waiting[course?.$1] case final wait?) await wait;
  final data = switch (asked['operationName']) {
    'EnrollmentPage' => {
      'enrollmentPage': {
        'enrollments': [
          for (final (id, code, name, marks) in courses)
            {
              'pinned': false,
              'organization': {
                'id': graphId(id),
                'name': '$code 2026 | $name',
                'code': '${code}_2026',
                'homeUrl': 'https://amathuba.uct.ac.za/d2l/home/$id',
                'hasGradesEnabled': marks != null,
                'isActive': true,
                'startDate': '2026-02-01T00:00:00Z',
                'semester': {'name': 'Second semester'},
              },
            },
        ],
        'next': null,
      },
    },
    'UpdateAlertsPage' => {
      'updateAlertsPage': {
        'alerts': [
          if (newest) alert('m5', 'Class test 1', 1, 1),
          if (newest) alert('c3', 'Test 2', 4, 2),
          if (newest) alert('w1', 'Reflective journal', 9, 4),
        ],
        'next': null,
      },
    },
    'UserGrades' =>
      failing.contains(course!.$1)
          ? null
          : {
              'userGrades': [...course.$4!.map(grade)],
            },
    _ when text.contains('query UserGrade') => {
      'userGrade': grade(
        courses
            .expand((course) => course.$4 ?? const <MadeUpMark>[])
            .firstWhere((mark) => mark.$1 == variables['gradeId']),
      ),
    },
    'ActivitiesSnapshot' => {'previous': [], 'recent': [], 'upcoming': []},
    _ => <String, dynamic>{},
  };
  return data == null
      ? http.Response('', 503)
      : learningResponse({'data': data});
});

List<MadeUpMark> _some(String id, List<num> marks) => [
  for (final (i, mark) in marks.indexed)
    ('$id$i', 'Mark ${i + 1}', '$mark %', ''),
];

/// A full year, with the long names that courses have.
final eightCourses = <MadeUpCourse>[
  (
    1,
    'CSC2002S',
    'Computer Science 2002',
    [
      ..._some('a', [84, 91, 78, 88.5, 80, 72, 95, 85]),
      ...plainMarks,
    ],
  ),
  (2, 'INF2009F', 'Systems Design & Development', _some('b', [71, 64, 68.5])),
  (3, 'INF2010S', 'Information Economics Theory', _some('c', [58, 49, 62])),
  (4, 'STA2005S', 'Linear Models', _some('d', [100, 96])),
  (5, 'ECO2004S', 'Macroeconomics II', const []),
  (6, 'MAM2010F', 'Advanced Calculus', _some('e', [44])),
  (7, 'PHI2043S', 'Business Ethics', wordMarks),
  (8, 'ACC1006F', 'Financial Accounting', null),
];

/// Nine, from nothing to more than everything.
final nineCourses = <MadeUpCourse>[
  (1, 'CSC2002S', 'Computer Science 2002', plainMarks),
  (2, 'INF2009F', 'Systems Design & Development', _some('b', [100, 100])),
  (3, 'INF2010S', 'Information Economics Theory', _some('c', [0])),
  (4, 'STA2005S', 'Linear Models', _some('d', [112, 104])),
  (5, 'ECO2004S', 'Macroeconomics II', const []),
  (6, 'MAM2010F', 'Advanced Calculus', _some('e', [88.8, 88.8])),
  (7, 'PHI2043S', 'Business Ethics', wordMarks),
  (8, 'ACC1006F', 'Financial Accounting', null),
  (9, 'GEO2001F', 'Geology', _some('f', [52])),
];
