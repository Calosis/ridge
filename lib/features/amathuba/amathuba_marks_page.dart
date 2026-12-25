import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../app/campus_store.dart';
import '../../api/amathuba/learning_api.dart';
import '../../data/amathuba/amathuba_overview.dart';
import '../../data/amathuba/assignment_deadline.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import 'courses/amathuba_course_page.dart';
import 'courses/amathuba_courses_page.dart';
import 'courses/course_marks.dart';
import 'learning_content.dart';
import 'course_labels.dart';
import 'learning_course_components.dart';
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
    animation: overview,
    builder: (context, _) {
      final released = overview.releasedMarks;
      final courses = overview.currentCourses;
      final now = uctTime(overview.now());
      return RidgePage(
        title: 'Marks',
        subtitle:
            'From Amathuba. Your official marks are under Course results.',
        onRefresh: refresh,
        refreshing: refreshing,
        refreshLabel: 'Refreshing marks',
        maxWidth: RidgeSpace.maxWide,
        children: [
          RidgeColumns(
            flow: true,
            maxColumns: 2,
            gap: RidgeSpace.xl,
            runGap: 0,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _releases(released, now),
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
      _LatestMark(
        mark: released.first,
        now: now,
        onOpen: () => _openRelease(released.first.update),
      )
    else if (overview.releasedMarksLoading)
      const RidgeSkeleton(
        child: SkeletonBlock(height: 172, radius: RidgeRadius.card),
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

  List<Widget> _byCourse(List<AmathubaCourse> courses, {required bool first}) {
    final failed = results.values.where(
      (r) => r.grades == null && r.trouble != null,
    );
    return [
      if (courses.isNotEmpty) RidgeSection('By course', first: first),
      if (failed.isNotEmpty)
        Padding(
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
      if (courses.isEmpty)
        const RidgeEmpty(
          title: 'No courses to show',
          message: 'Your marks show up here when your courses have loaded.',
          icon: PhosphorIconsDuotone.chartBar,
        )
      else
        RidgeGroup(
          inset: updateRowInset,
          children: [
            for (final course in courses)
              _CourseMarksRow(
                key: ValueKey(course.id),
                course: course,
                result: results[course.id],
                onTap: () => ridgePush(
                  context,
                  AmathubaCoursePage(
                    course: course,
                    initialTab: 3,
                    client: client,
                    store: widget.store,
                  ),
                ),
              ),
          ],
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

/// The newest mark, revealed large in its course's pigment.
class _LatestMark extends StatelessWidget {
  const _LatestMark({
    required this.mark,
    required this.now,
    required this.onOpen,
  });

  final AmathubaReleasedMark mark;
  final DateTime now;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final label = courseLabel(mark.update.course);
    final seed = label.code.isEmpty ? label.title : label.code;
    final paint = context.rc.coursePaint(seed);
    final grade = mark.grade.value;
    final percentage = grade?.percentage;
    final date = mark.update.date;
    final whole =
        percentage != null && percentage == percentage.roundToDouble();
    final large = largeText(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Latest mark',
          style: context.type.micro.copyWith(color: paint.onSolid2),
        ),
        const SizedBox(height: RidgeSpace.xs),
        Text(
          grade?.name ?? mark.update.message,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: context.type.heading.copyWith(color: paint.onSolid),
        ),
        const SizedBox(height: RidgeSpace.s),
        Text(
          [
            [if (grade != null) ?markDetail(grade), seed].join(' · '),
            if (date != null) plainDeadline(date, now),
          ].join('\n'),
          style: context.type.meta.copyWith(color: paint.onSolid2),
        ),
        if (grade == null && mark.grade.trouble != null) ...[
          const SizedBox(height: RidgeSpace.s),
          Text(
            'This mark didn’t load. Open it to try again.',
            style: context.type.meta.copyWith(color: paint.onSolid),
          ),
        ],
      ],
    );
    final small = MediaQuery.sizeOf(context).width < 400 && !large;
    final ring = percentage == null
        ? null
        : RidgeRing(
            progress: percentage / 100,
            size: small ? 100 : 124,
            stroke: small ? 9 : 11,
            color: paint.onSolid,
            track: paint.onSolid.withValues(alpha: .22),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.2,
              child: RidgeCount(
                percentage,
                size: (whole ? 34 : 27) * (small ? .82 : 1),
                decimals: whole ? 0 : 1,
                suffix: '%',
                color: paint.onSolid,
              ),
            ),
          );
    return RidgeCover(
      paint: paint,
      seed: seed,
      onTap: onOpen,
      padding: EdgeInsets.all(small ? RidgeSpace.l : 20),
      semanticLabel: [
        'Latest mark',
        grade?.name ?? mark.update.message,
        if (grade != null) grade.value,
        label.title,
      ].join(', '),
      child: ring == null
          ? SizedBox(width: double.infinity, child: words)
          : large
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: RidgeSpace.l,
              children: [ring, words],
            )
          : Row(
              spacing: small ? RidgeSpace.l : 20,
              children: [
                ring,
                Expanded(child: words),
              ],
            ),
    );
  }
}

class _CourseMarksRow extends StatelessWidget {
  const _CourseMarksRow({
    super.key,
    required this.course,
    required this.result,
    required this.onTap,
  });

  final AmathubaCourse course;
  final _CourseGrades? result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final paint = coursePaintOf(context, course);
    final grades = result?.grades;
    final average = grades == null ? null : unweightedAverage(grades);
    final count = grades?.length ?? 0;
    return RidgeRow(
      leading: _Skyline(
        marks: [
          for (final grade in grades ?? const <AmathubaGrade>[])
            ?grade.percentage,
        ],
        paint: paint,
      ),
      title: learningCourseTitle(course),
      subtitle: !course.gradesEnabled
          ? 'No marks on Amathuba'
          : grades == null
          ? result == null
                ? 'Checking for marks'
                : 'Didn’t load'
          : grades.isEmpty
          ? 'No marks released yet'
          : [
              '$count ${count == 1 ? 'mark' : 'marks'}',
              if (average != null)
                '${percentText(average.value)} average, not weighted',
            ].join(' · '),
      onTap: onTap,
    );
  }
}

/// A course's marks as bars on its own leaf, in the order Amathuba lists them.
class _Skyline extends StatelessWidget {
  const _Skyline({required this.marks, required this.paint});

  final List<double> marks;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 44,
      height: 44,
      padding: const EdgeInsets.fromLTRB(8, 9, 8, 9),
      decoration: ShapeDecoration(
        color: paint.wash,
        shape: ridgeShape(RidgeRadius.tile),
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: marks.isEmpty ? 0 : 1),
        duration: context.reduceMotion ? Duration.zero : RidgeMotion.emphasized,
        curve: RidgeMotion.enter,
        builder: (context, t, _) => CustomPaint(
          size: Size.infinite,
          painter: _SkylinePainter(marks, t, paint.tone),
        ),
      ),
    ),
  );
}

class _SkylinePainter extends CustomPainter {
  const _SkylinePainter(this.marks, this.t, this.color);

  static const _most = 6;

  final List<double> marks;
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = marks.length > _most
        ? marks.sublist(marks.length - _most)
        : marks;
    // A course without marks keeps an empty base line.
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - 2, size.width, 2),
      Paint()..color = color.withValues(alpha: .35),
    );
    const gap = 2.0;
    final slots = shown.length < 4 ? 4 : shown.length;
    final width = (size.width - gap * (slots - 1)) / slots;
    final paint = Paint()..color = color;
    for (final (i, mark) in shown.indexed) {
      final height = size.height * (mark / 100).clamp(.08, 1) * t;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(i * (width + gap), size.height - height, width, height),
          topLeft: Radius.circular(width / 3),
          topRight: Radius.circular(width / 3),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SkylinePainter old) =>
      old.t != t || old.marks != marks || old.color != color;
}
