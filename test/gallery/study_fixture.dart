import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/amathuba/amathuba_learning.dart';
import 'package:ridge/data/personal/personal_models.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/study/focus_alerts.dart';
import 'package:ridge/data/study/mark_plan.dart';
import 'package:ridge/data/study/study_desk.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../academic_year_fixture.dart';

/// Synthetic study data. No student's marks or timetable are used here.
class QuietAlerts implements FocusAlerts {
  bool granted = true;

  @override
  bool get available => true;

  @override
  Future<bool> allow() async => granted;

  @override
  Future<bool> schedule(List<FocusAlert> alerts) async => true;

  @override
  Future<void> cancel() async {}
}

class StudyPortal extends StudentPortal {
  List<StudentEvent> classes = [];
  Exception? failure;

  /// Overrules what the portal would say by itself.
  StudentSession? state;
  int asked = 0;

  @override
  StudentSession get session => state ?? super.session;

  @override
  bool get offline => session == StudentSession.unconfirmed;

  @override
  Future<bool> restore() async {
    asked++;
    return false;
  }

  void confirm() {
    state = null;
    authenticated = true;
    personId = 'example-account';
    notifyListeners();
  }

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async {
    if (failure case final failure?) throw failure;
    return CalendarFeed(
      events: [
        for (final event in classes)
          if (!event.start!.isBefore(start) && event.start!.isBefore(end))
            event,
      ],
      errors: const [],
      calendars: const ['Lectures'],
    );
  }
}

StudentEvent studyEvent(String code, String from, String to, {String? exam}) =>
    StudentEvent.fromJson({
      'description1': exam == null ? '$code Lecture' : '$code Exam',
      if (exam != null) 'description2': '$code Paper 1',
      if (exam != null)
        'description3':
            '$exam\nReading time: 0hrs 15min\nWriting time: 2hrs\n'
            'Total duration: 2hrs 15min\nSports Centre Hall 2\nSeat#: 214',
      'courseCode': code,
      'start': '$from:00+02:00',
      'end': '$to:00+02:00',
    }, calendar: exam == null ? 'Lectures' : 'Examinations');

final studyExams = [
  studyEvent(
    'CSC2002S',
    '2026-11-13T09:00',
    '2026-11-13T11:15',
    exam: 'Computer Science 2002',
  ),
  studyEvent(
    'STA2020S',
    '2026-11-17T14:00',
    '2026-11-17T16:15',
    exam: 'Applied Statistics',
  ),
  studyEvent(
    'INF2011S',
    '2026-11-18T09:00',
    '2026-11-18T11:15',
    exam: 'Systems Analysis, Design and Development Project',
  ),
];

AmathubaGrade studyGrade(String id, String name, String value) =>
    AmathubaGrade.fromJson({'id': id, 'name': name, 'value': value});

final studyGrades = [
  studyGrade('g1', 'Class test 1 (20%)', '52 %'),
  studyGrade('g2', 'Assignment 1: Collections', '78 %'),
  studyGrade('g3', 'Assignment 2: Recursion', '18 / 20'),
  studyGrade('g4', 'Practical attendance', 'Complete'),
];

final studyCourse = AmathubaCourse.fromJson({
  'organization': {
    'id': 'course-csc',
    'name': 'CSC2002S 2026 | Computer Science 2002',
    'code': 'CSC2002S_2026',
    'hasGradesEnabled': true,
    'isActive': true,
  },
});

PlanMark _linked(String id) => PlanMark(id: 'm-$id', gradeId: id);

/// Two parts marked in Amathuba, one typed, and the exam to come.
final studyPlan = MarkPlan(
  id: 'plan-csc',
  amathubaId: 'course-csc',
  code: 'CSC2002S',
  title: 'Computer Science 2002',
  target: 70,
  parts: [
    CoursePart(
      id: 'test',
      name: 'Class test 1',
      weight: 20,
      marks: [_linked('g1')],
    ),
    CoursePart(
      id: 'work',
      name: 'Assignments',
      weight: 15,
      marks: [_linked('g2'), _linked('g3')],
    ),
    const CoursePart(
      id: 'essay',
      name: 'Design essay',
      weight: 5,
      marks: [PlanMark(id: 'm-essay', typed: 61)],
    ),
    const CoursePart(id: 'exam', name: 'Exam', weight: 60, minimum: 40),
  ],
  requirements: const [
    DpRequirement(id: 'dp', minimum: 40, partIds: ['test', 'work', 'essay']),
    DpRequirement(id: 'pracs', text: 'Hand in every practical'),
  ],
);

final statsPlan = MarkPlan(
  id: 'plan-sta',
  code: 'STA2020S',
  title: 'Applied Statistics',
  target: 60,
  parts: const [
    CoursePart(
      id: 'tests',
      name: 'Tests',
      weight: 40,
      marks: [
        PlanMark(id: 'a', typed: 41),
        PlanMark(id: 'b', typed: 47),
      ],
    ),
    CoursePart(id: 'exam', name: 'Exam', weight: 60),
  ],
);

/// Sunday 1 November 2026, 10:18 on campus.
final studyNow = DateTime.utc(2026, 11, 1, 10, 18);

typedef StudyFixture = ({
  CampusStore store,
  StudyPortal portal,
  TransitionBuilder builder,
});

Future<StudyFixture> studyFixture({
  List<MarkPlan> plans = const [],
  bool signedIn = true,
  List<StudentEvent>? exams,
  DateTime? now,
  bool dates = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final at = now ?? studyNow;
  final portal = StudyPortal();
  if (signedIn) {
    portal
      ..authenticated = true
      ..personId = 'example-account';
    portal.updateExams(exams ?? studyExams);
  }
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
    live: await academicYearLive(read: dates),
  );
  final clock = CampusClock()..value = at;
  await desk.marks.open();
  for (final plan in plans) {
    await desk.marks.save(plan);
  }
  addTearDown(() {
    clock.dispose();
    store.dispose();
  });
  return (
    store: store,
    portal: portal,
    builder: (BuildContext context, Widget? child) =>
        ClockScope(clock: clock, child: child!),
  );
}

/// Lectures for two weeks, the way a full timetable looks.
final studyClasses = [
  for (var day = 2; day <= 13; day++)
    if (day != 7 && day != 8) ...[
      studyEvent(
        'CSC2002S',
        '2026-11-${'$day'.padLeft(2, '0')}T09:00',
        '2026-11-${'$day'.padLeft(2, '0')}T09:45',
      ),
      if (day.isEven)
        studyEvent(
          'STA2020S',
          '2026-11-${'$day'.padLeft(2, '0')}T14:00',
          '2026-11-${'$day'.padLeft(2, '0')}T16:45',
        ),
    ],
];
