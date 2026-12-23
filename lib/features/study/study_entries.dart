import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/amathuba/amathuba_learning.dart';
import '../../data/personal/personal_models.dart';
import '../../data/portal/student_models.dart';
import '../../data/study/mark_outlook.dart';
import '../../data/study/mark_plan.dart';
import '../../data/study/study_planner.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../amathuba/course_labels.dart';
import '../personal/personal_words.dart';
import 'focus/focus_page.dart';
import 'marks/need_answer.dart';
import 'marks/need_page.dart';
import 'plan/study_plan_page.dart';
import 'study_planner_page.dart';

/// The ways into the study tools from the rest of Ridge.

/// Exams ahead, marks needed and the focus timer on one page.
Future<void> openStudyPlanner(BuildContext context, CampusStore store) =>
    ridgePush<void>(context, StudyPlannerPage(store: store));

/// The focus timer: the session that is running, or a new one that starts out
/// with [courseCode] and [minutes].
Future<void> openFocusTimer(
  BuildContext context,
  CampusStore store, {
  String? courseCode,
  int? minutes,
}) => ridgePush<void>(
  context,
  FocusPage(store: store, courseCode: courseCode, minutes: minutes),
);

/// Study sessions before [exam]. Make one from a timetable event with
/// `StudyExam.of(event)`.
Future<void> openStudyPlan(
  BuildContext context,
  CampusStore store,
  StudyExam exam,
) => ridgePush<void>(context, StudyPlanPage(store: store, exam: exam));

/// "What do I need?" for an Amathuba course. Pass the [grades] that are on the
/// screen, or leave them out to have them read.
Future<void> openWhatDoINeed(
  BuildContext context,
  CampusStore store,
  AmathubaCourse course, {
  List<AmathubaGrade>? grades,
}) => ridgePush<void>(
  context,
  NeedPage.course(course, store: store, grades: grades),
);

/// The same for a course the student has set up.
Future<void> openMarkPlan(
  BuildContext context,
  CampusStore store,
  MarkPlan plan,
) => ridgePush<void>(context, NeedPage.plan(plan.id, store: store));

/// "What do I need?" as a card for a course's marks. Once the student has
/// entered the weights it gives the answer right there.
class WhatDoINeedCard extends StatefulWidget {
  const WhatDoINeedCard({
    super.key,
    required this.store,
    required this.course,
    required this.grades,
  });

  final CampusStore store;
  final AmathubaCourse course;
  final List<AmathubaGrade> grades;

  @override
  State<WhatDoINeedCard> createState() => _WhatDoINeedCardState();
}

class _WhatDoINeedCardState extends State<WhatDoINeedCard> {
  @override
  void initState() {
    super.initState();
    widget.store.study.marks.open();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store.study.marks,
    builder: (context, _) {
      final plan = widget.store.study.marks.forCourse(
        widget.course.id,
        learningCourseCode(widget.course),
      );
      final outlook = plan == null
          ? null
          : MarkOutlook(plan, released: releasedMarks(widget.grades));
      return RidgeGroup(
        children: [
          RidgeRow(
            icon: PhosphorIconsRegular.mountains,
            color: coursePaintOf(context, widget.course).tone,
            title: 'What do I need?',
            subtitle: outlook != null && outlook.ready
                ? needLine(outlook, plan!.target)
                : 'See what mark you need in the rest of the course',
            subtitleLines: 3,
            onTap: () => openWhatDoINeed(
              context,
              widget.store,
              widget.course,
              grades: widget.grades,
            ),
          ),
        ],
      );
    },
  );
}

/// How far the plan for [exam] is, in a few words. [now] is campus time.
String studyPlanLine(CampusStore store, StudyExam exam, DateTime now) {
  final planned = plannedFor(exam, store.personal.entries);
  final ahead = [
    for (final session in planned)
      if (session.campusEnd.isAfter(now)) session,
  ];
  if (planned.isEmpty) return 'No study time planned yet';
  if (ahead.isEmpty) return 'All ${planned.length} study sessions are over';
  final next = ahead.first, start = clockOf(next.entry.from!);
  return '${ahead.length == 1 ? '1 study session' : '${ahead.length} study sessions'}, '
      'next ${dayInSentence(next.day, now)} at $start';
}

/// "Plan study time" for an exam's details. Nothing once the exam has begun or
/// is today, because there is no day left to plan.
class StudyPlanRow extends StatelessWidget {
  const StudyPlanRow({super.key, required this.store, required this.exam});

  final CampusStore store;

  /// The exam as UCT published it.
  final StudentEvent exam;

  /// Whether there is anything to plan, for a caller that adds spacing.
  static bool offers(StudentEvent exam, DateTime now) =>
      exam.start != null && StudyExam.of(exam).day.isAfter(campusDay(now));

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    if (!offers(exam, now)) return const SizedBox.shrink();

    final target = StudyExam.of(exam);
    return ListenableBuilder(
      listenable: store.personal,
      builder: (context, _) => RidgeRow(
        icon: PhosphorIconsRegular.bookOpen,
        title: 'Plan study time',
        subtitle: plannedFor(target, store.personal.entries).isEmpty
            ? 'Ridge finds free time before the exam'
            : studyPlanLine(store, target, now),
        onTap: () => openStudyPlan(context, store, target),
      ),
    );
  }
}
