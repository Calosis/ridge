import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../app/campus_store.dart';
import '../../api/amathuba/learning_api.dart';
import '../../data/amathuba/amathuba_overview.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import 'courses/amathuba_course_page.dart';
import 'courses/amathuba_courses_page.dart';

import 'learning_content.dart';
import 'course_labels.dart';
import 'learning_course_components.dart' show fitsTwoColumns;
import 'marks/course_standing.dart';
import 'marks/course_standings.dart';
import 'marks/latest_mark.dart';
import 'marks/mark_page.dart';
import 'marks/mark_scene.dart' show EvenText;
import 'update_row.dart';

/// "How am I doing?" The newest mark first, then every course of this year.
class AmathubaMarksPage extends StatefulWidget {
  const AmathubaMarksPage({super.key, required this.overview, this.store});

  final AmathubaOverviewController overview;
  final CampusStore? store;

  @override
  State<AmathubaMarksPage> createState() => _AmathubaMarksPageState();
}

/// The marks of one course as far as they are known.
typedef _CourseGrades = ({List<AmathubaGrade>? grades, Object? trouble});

class _AmathubaMarksPageState extends State<AmathubaMarksPage> {
  final results = <String, _CourseGrades>{};
  bool refreshing = false;
  int run = 0;

  AmathubaOverviewController get overview => widget.overview;
  AmathubaClient get client => overview.client;

  @override
  void initState() {
    super.initState();
    _listed = overview.courses.value;
    overview.addListener(_coursesChanged);
    widget.store?.study.marks.open();
    _loadCourses(preferCached: true);
  }

  @override
  void dispose() {
    overview.removeListener(_coursesChanged);
    super.dispose();
  }

  List<AmathubaCourse>? _listed;

  /// The list can be the one from the last time, and grow while this is open.
  void _coursesChanged() {
    final courses = overview.courses.value;
    if (identical(courses, _listed)) return;
    _listed = courses;
    if (overview.currentCourses.any(
      (c) => c.gradesEnabled && !results.containsKey(c.id),
    )) {
      _loadCourses(preferCached: true);
    }
  }

  Future<void> refresh() async {
    setState(() => refreshing = true);
    try {
      await Future.wait([overview.refresh(), _loadCourses()]);
      final failed = results.values.where((r) => r.trouble != null).firstOrNull;
      // A course without any marks from before has a note of its own.
      if (mounted && failed != null && failed.grades != null) {
        showLearningTrouble(
          context,
          failed.trouble!,
          onRetry: () {
            if (mounted) refresh();
          },
        );
      }
    } finally {
      if (mounted) setState(() => refreshing = false);
    }
  }

  /// Three courses at a time, so opening the page is not a burst of requests.
  Future<void> _loadCourses({bool preferCached = false}) async {
    final current = ++run, session = client.sessionRevision;
    bool valid() =>
        mounted && current == run && session == client.sessionRevision;
    final queue = overview.currentCourses
        .where((c) => c.gradesEnabled)
        .toList();
    Future<void> worker() async {
      while (valid() && queue.isNotEmpty) {
        final course = queue.removeAt(0);
        _CourseGrades result;
        try {
          result = (
            grades: await overview.room.later(
              () => client.grades(course.id, preferCached: preferCached),
            ),
            trouble: null,
          );
        } catch (e) {
          // Marks that loaded before stay.
          result = (grades: results[course.id]?.grades, trouble: e);
        }
        if (valid()) setState(() => results[course.id] = result);
      }
    }

    await Future.wait([worker(), worker(), worker()]);
  }

  void _openRelease(AmathubaUpdate update) => ridgePush(
    context,
    AmathubaGradeLoadPage(id: update.gradeId!, update: update, client: client),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([overview, widget.store?.study.marks]),
    builder: (context, _) {
      final released = overview.releasedMarks;
      final courses = overview.currentCourses;
      final now = uctTime(overview.now());
      return RidgePage(
        title: 'Marks',
        subtitle: 'From Amathuba. Your final course marks are under Course\u00A0results.',
        onRefresh: refresh,
        refreshing: refreshing,
        refreshLabel: 'Refreshing marks',
        maxWidth: RidgeSpace.maxWide,
        children: [
          RidgeColumns(
            flow: true,
            // Nothing stands in the other one without a new mark.
            maxColumns: released.isEmpty && !overview.releasedMarksLoading
                ? 1
                : 2,
            gap: RidgeSpace.xl,
            runGap: 0,
            children: [
              RidgeArrival(
                stamp: released.isEmpty && overview.releasedMarksLoading
                    ? null
                    : [
                        for (final mark in released)
                          (mark.update.id, mark.grade.value?.value),
                      ].join(' '),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _releases(released, now),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _byCourse(
                  courses,
                  first: released.isEmpty || fitsTwoColumns(context),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );

  List<Widget> _releases(List<AmathubaReleasedMark> released, DateTime now) => [
    if (released.isNotEmpty)
      LatestMark(
        mark: released.first,
        now: now,
        onOpen: () => _openRelease(released.first.update),
      )
    else if (overview.releasedMarksLoading)
      const RidgeSkeleton(
        child: SkeletonBlock(height: 268, radius: RidgeRadius.card),
      )
    else
      const SizedBox.shrink(),
    if (released.length > 1)
      Padding(
        padding: const EdgeInsets.only(top: RidgeSpace.m),
        child: RidgeGroup(
          inset: updateRowInset,
          children: [
            for (final mark in released.skip(1))
              UpdateRow(
                key: ValueKey(mark.update.id),
                update: mark.update,
                now: now,
                grade: mark.grade.value,
                onTap: () => _openRelease(mark.update),
              ),
          ],
        ),
      )
    else
      const SizedBox.shrink(),
  ];

  void _openCourse(AmathubaCourse course) => ridgePush(
    context,
    AmathubaCoursePage(
      course: course,
      initialTab: 3,
      client: client,
      store: widget.store,
    ),
  );

  /// Every course with what its marks say, those with a mark first. That waits
  /// until all have answered, so that no card moves while others load.
  List<CourseStanding> _standings(List<AmathubaCourse> courses) {
    final all = [
      for (final course in courses)
        CourseStanding.of(
          course,
          grades: results[course.id]?.grades,
          failed: results[course.id]?.trouble != null,
          plan: widget.store?.study.marks.forCourse(
            course.id,
            learningCourseCode(course),
          ),
        ),
    ];
    final loading = all.any((standing) => standing.loading);
    bool ahead(CourseStanding standing) =>
        loading ? standing.course.gradesEnabled : standing.figure != null;
    return [...all.where(ahead), ...all.where((standing) => !ahead(standing))];
  }

  List<Widget> _byCourse(List<AmathubaCourse> courses, {required bool first}) {
    final failed = results.values.where(
      (r) => r.grades == null && r.trouble != null,
    );
    final shown = _standings(courses);
    final newest = shown
        .map((standing) => standing.course.year)
        .nonNulls
        .fold<int?>(null, (a, b) => a == null || b > a ? b : a);
    final earlier = [
      for (final standing in shown)
        if (standing.course.year != newest) standing,
    ];
    return [
      if (courses.isNotEmpty) RidgeSection('By course', first: first),
      RidgeArrival(
        stamp: failed.length,
        child: failed.isEmpty
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(bottom: RidgeSpace.m),
                child: RidgeNote(
                  learningError(failed.first.trouble!),
                  title: failed.length == 1
                      ? 'Couldn’t load one course'
                      : 'Couldn’t load ${failed.length} courses',
                  action: 'Try again',
                  onAction: refreshing ? null : refresh,
                ),
              ),
      ),
      if (courses.isEmpty)
        const RidgeEmpty(
          title: 'No courses to show',
          message: 'Your marks show up here when your courses have loaded.',
          icon: PhosphorIconsDuotone.chartBar,
        )
      else
        RidgeArrival(
          stamp: [for (final standing in shown) standing.course.id].join(' '),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (shown.any((standing) => standing.loading || standing.plain))
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: EvenText(
                    'Marks with a number count equally here. '
                    'These averages aren’t your course marks.',
                    style: context.type.meta,
                  ),
                ),
              CourseStandings(
                standings: [
                  for (final standing in shown)
                    if (standing.course.year == newest) standing,
                ],
                onOpen: _openCourse,
              ),
              if (earlier.isNotEmpty) ...[
                const RidgeSection('Earlier years'),
                RidgeGroup(
                  children: [
                    for (final standing in earlier)
                      EarlierStanding(
                        standing,
                        key: ValueKey(standing.course.id),
                        onTap: () => _openCourse(standing.course),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      if (courses.length < overview.orderedCourses.length)
        Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.s),
          child: Align(
            alignment: Alignment.centerLeft,
            child: RidgeButton(
              label: 'Marks from earlier courses',
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: () => ridgePush(
                context,
                AmathubaCoursesPage(
                  initialTab: 3,
                  client: client,
                  store: widget.store,
                  initialCourses: overview.courses.value,
                ),
              ),
            ),
          ),
        ),
    ];
  }
}
