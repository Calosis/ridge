import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../app/campus_store.dart';
import '../../api/amathuba/learning_api.dart';
import '../../core/campus_clock.dart';
import '../../data/amathuba/amathuba_overview.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import '../services/uct_web_page.dart';
import 'amathuba_updates_page.dart';
import 'courses/amathuba_course_page.dart';
import 'courses/amathuba_courses_page.dart';
import 'learning_content.dart';
import 'amathuba_marks_page.dart';
import 'course_labels.dart';
import 'course_pins.dart';
import 'courses/course_cover.dart';
import 'learning_blank.dart';
import 'learning_course_components.dart';
import 'learning_snapshot.dart';
import 'open_activity.dart';
import 'update_row.dart';
import 'updates_seen.dart';

/// Opens [page]. With [from], it grows out of the cover with that tag.
typedef OpenLearning = void Function(Widget page, {Object? from});

/// The Amathuba tab: what is due, the courses, what is new, and one row each
/// for marks, discussions and groups.
class AmathubaOverview extends StatelessWidget {
  const AmathubaOverview({
    super.key,
    required this.controller,
    required this.open,
    required this.openWork,
    this.store,
  });

  final AmathubaOverviewController controller;
  final CampusStore? store;
  final OpenLearning open;
  final ValueChanged<AmathubaWorkFilter> openWork;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: sections(context),
  );

  /// Always the same number of sections, so none replays its entrance when
  /// another one loads.
  List<Widget> sections(BuildContext context) {
    // Counts down with the campus clock while the tab is open.
    ClockScope.now(context);
    if (!fitsTwoColumns(context)) {
      return [
        _troubles(),
        _due(),
        _Shelf(overview: this),
        _News(overview: this),
        _Elsewhere(overview: this),
      ];
    }
    return [
      _troubles(),
      RidgeColumns(
        flow: true,
        maxColumns: 2,
        gap: RidgeSpace.xl,
        children: [
          _due(),
          _News(overview: this, first: true),
        ],
      ),
      _Shelf(overview: this, grid: true),
      _Elsewhere(overview: this, columns: true),
      const SizedBox.shrink(),
    ];
  }

  /// When nothing can be reached there is one message, not one per section.
  bool get _offline =>
      controller.lastSynced == null &&
      controller.courses.trouble != null &&
      controller.work.trouble != null &&
      controller.updates.trouble != null;

  Widget _troubles() {
    if (!_offline) return const SizedBox.shrink();
    final retry = controller.refreshing ? null : controller.refresh;
    return ReadableWidth(
      child: LearningBlank.failed(
        learningError(controller.courses.trouble!),
        title: 'Couldn’t load Amathuba',
        onRetry: retry,
      ),
    );
  }

  Widget _due() {
    final work = controller.work;
    if (_offline && work.value == null) return const SizedBox.shrink();
    final remembered = controller.workIsRemembered;
    final checking = work.loading && (remembered || controller.workIsLate);
    return LearningSnapshot(
      work: work.value,
      now: controller.now(),
      loading: work.loading,
      checking: checking,
      remembered: remembered,
      error: work.value == null ? work.error : null,
      oldSince: work.error != null || remembered || checking
          ? work.synced
          : null,
      onRetry: controller.refreshing ? null : controller.refresh,
      courseOf: _courseOf,
      onOpen: _openActivity,
      onWork: openWork,
    );
  }

  /// Work that is only remembered knows the code of its course, and no more.
  AmathubaCourse? _courseOf(AmathubaActivity item) => item.courseId.isEmpty
      ? controller.currentCourses
            .where((course) => learningCourseCode(course) == item.course)
            .firstOrNull
      : controller.courses.value
            ?.where((course) => course.id == item.courseId)
            .firstOrNull;

  /// The activity itself when Amathuba gives a page for it, otherwise the
  /// course it belongs to.
  void _openActivity(AmathubaActivity item) {
    if (activityPage(item) case final url?) {
      open(UctWebPage(title: item.title, url: url));
    } else if (_courseOf(item) case final course?) {
      openCourse(course);
    } else {
      openWork(AmathubaWorkFilter.toDo);
    }
  }

  void openCourse(AmathubaCourse course, {Object? from}) => open(
    AmathubaCoursePage(course: course, client: controller.client, store: store),
    from: from,
  );

  void openCourses([int tab = 0]) {
    final courses = controller.courses;
    final synced = courses.synced;
    open(
      AmathubaCoursesPage(
        initialTab: tab,
        client: controller.client,
        store: store,
        initialCourses:
            synced != null &&
                controller.now().difference(synced) < const Duration(minutes: 1)
            ? courses.value
            : null,
        pendingCourses: courses.pending,
      ),
    );
  }

  void openUpdate(AmathubaUpdate update) {
    UpdatesSeen.instance.open(update);
    if (updatePage(update, controller.client) case final page?) {
      open(page);
    } else {
      openUpdates(update.courseId.isEmpty ? null : update.courseId);
    }
  }

  void openUpdates([String? courseId]) =>
      open(AmathubaUpdatesPage(courseId: courseId, client: controller.client));

  AmathubaGrade? gradeOf(AmathubaUpdate update) => update.gradeId == null
      ? null
      : controller.releasedMarks
            .where((mark) => mark.update.gradeId == update.gradeId)
            .firstOrNull
            ?.grade
            .value;
}

/// The student's courses as a shelf of covers, this year's first.
class _Shelf extends StatelessWidget {
  const _Shelf({required this.overview, this.grid = false});

  final AmathubaOverview overview;

  /// With room to spare every cover shows, instead of a shelf that runs on.
  final bool grid;

  Widget _cover(AmathubaCourse course) {
    final tag = ('shelf', course.id);
    return CourseCover(
      key: ValueKey(course.id),
      course: course,
      tag: tag,
      news: courseNews(course),
      onOpen: () => overview.openCourse(course, from: tag),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = overview.controller;
    final section = controller.courses;
    if (overview._offline && section.value == null) {
      return const SizedBox.shrink();
    }

    final width =
        96 +
        MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6).scale(64);
    final height = courseCoverHeight(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeSection(
          'Your courses',
          action: 'All courses',
          onAction: overview.openCourses,
        ),
        if (section.missing && !overview._offline)
          _SectionNote(
            section: section,
            retry: controller.refreshing ? null : controller.refresh,
          ),
        if (section.value?.isEmpty ?? false)
          const LearningBlank(
            title: 'No courses yet',
            message: 'Your courses show up here when they open on Amathuba.',
            icon: PhosphorIconsDuotone.books,
          )
        else if (section.value case final all? when grid)
          ListenableBuilder(
            listenable: CoursePins.instance,
            builder: (context, _) => CourseGrid(
              children: [
                for (final course in CoursePins.instance.shelf(
                  controller.currentCourses,
                  all,
                ))
                  _cover(course),
              ],
            ),
          )
        else if (section.value case final all?)
          RidgeBleed(
            child: SizedBox(
              height: height,
              child: ListenableBuilder(
                listenable: CoursePins.instance,
                builder: (context, _) {
                  final courses = CoursePins.instance.shelf(
                    controller.currentCourses,
                    all,
                  );
                  return ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: RidgeSpace.gutter,
                    ),
                    itemCount: courses.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: RidgeSpace.m),
                    itemBuilder: (context, index) => SizedBox(
                      key: ValueKey(courses[index].id),
                      width: width,
                      child: _cover(courses[index]),
                    ),
                  );
                },
              ),
            ),
          )
        else if (section.loading)
          RidgeBleed(
            child: RidgeSkeleton(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: RidgeSpace.gutter,
                ),
                child: Row(
                  spacing: RidgeSpace.m,
                  children: [
                    for (var i = 0; i < 4; i++)
                      SkeletonBlock(
                        width: width,
                        height: height,
                        radius: RidgeRadius.card,
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Announcements, course activity and released marks in one feed.
class _News extends StatelessWidget {
  const _News({required this.overview, this.first = false});

  static const _shown = 4;

  final AmathubaOverview overview;

  /// At the top of its column.
  final bool first;

  @override
  Widget build(BuildContext context) {
    final controller = overview.controller;
    final section = controller.updates;
    if (overview._offline && section.value == null) {
      return const SizedBox.shrink();
    }

    return ListenableBuilder(
      listenable: UpdatesSeen.instance,
      builder: (context, _) {
        final seen = UpdatesSeen.instance;
        final items = distinctUpdates(section.value ?? const []);
        final fresh = items.where(seen.isNew).length;
        final now = uctTime(controller.now());
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RidgeSection(
              fresh == 0 ? 'What’s new' : '$fresh new',
              first: first,
              action: items.isEmpty ? null : 'All updates',
              onAction: overview.openUpdates,
            ),
            if (section.missing && !overview._offline)
              _SectionNote(
                section: section,
                retry: controller.refreshing ? null : controller.refresh,
              ),
            if (section.value != null && items.isEmpty)
              const RidgeGroup(
                children: [
                  RidgeRow(
                    icon: PhosphorIconsDuotone.megaphoneSimple,
                    title: 'No news yet',
                    subtitle: 'Announcements and new marks show up here.',
                    subtitleLines: 4,
                  ),
                ],
              )
            else if (items.isNotEmpty)
              RidgeGroup(
                inset: updateRowInset,
                children: [
                  for (final update in items.take(_shown))
                    UpdateRow(
                      key: ValueKey(update.id),
                      update: update,
                      now: now,
                      grade: overview.gradeOf(update),
                      isNew: seen.isNew(update),
                      onTap: () => overview.openUpdate(update),
                    ),
                ],
              )
            else if (section.loading)
              const RowsSkeleton(),
          ],
        );
      },
    );
  }
}

/// One row for everything that lives inside a course, with what is known.
class _Elsewhere extends StatelessWidget {
  const _Elsewhere({required this.overview, this.columns = false});

  final AmathubaOverview overview;
  final bool columns;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final controller = overview.controller;
    if (controller.courses.value?.isEmpty ?? true) {
      return const SizedBox.shrink();
    }

    // Side by side, the three cards stay the same height.
    final lines = columns ? 1 : 2;
    final rows = [
      RidgeRow(
        icon: PhosphorIconsDuotone.chartBar,
        color: c.erica,
        title: 'Marks',
        subtitle: _marks(controller),
        subtitleLines: lines,
        onTap: () => overview.open(
          AmathubaMarksPage(overview: controller, store: overview.store),
        ),
      ),
      RidgeRow(
        icon: PhosphorIconsDuotone.chatsCircle,
        color: c.atlantic,
        title: 'Discussions',
        subtitle: _discussions(controller),
        subtitleLines: lines,
        onTap: () => overview.openCourses(1),
      ),
      RidgeRow(
        icon: PhosphorIconsDuotone.usersThree,
        color: c.fynbos,
        title: 'Groups',
        subtitle: _groups(controller),
        subtitleLines: lines,
        onTap: () => overview.openCourses(2),
      ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: RidgeSpace.xxl),
      child: columns
          ? RidgeColumns(
              minWidth: 240,
              children: [
                for (final row in rows) RidgeGroup(children: [row]),
              ],
            )
          : RidgeGroup(children: rows),
    );
  }

  String _marks(AmathubaOverviewController controller) {
    final latest = controller.releasedMarks.firstOrNull?.grade.value;
    return latest == null
        ? 'Released marks and lecturer feedback'
        : 'Latest: ${latest.value} for ${latest.name}';
  }

  String _discussions(AmathubaOverviewController controller) {
    final busy = controller.currentCourses
        .where((course) => (course.discussionUpdates ?? 0) > 0)
        .toList();
    if (busy.isNotEmpty) {
      final count = busy.fold(0, (sum, c) => sum + c.discussionUpdates!);
      final names = busy.take(3).map(_short).join(', ');
      return '$count new in $names${busy.length > 3 ? ' and more' : ''}';
    }
    final course = controller.focusedCourse;
    final forums = controller.forums.value;
    if (course == null || forums == null || forums.isEmpty) {
      return 'Forums in your courses';
    }
    final others = forums.length - 1;
    return '${forums.first.name}'
        '${others == 0 ? '' : ' and $others more'} in ${_short(course)}';
  }

  String _groups(AmathubaOverviewController controller) {
    final course = controller.focusedCourse;
    final groups = controller.groups.value;
    if (course == null || groups == null) return 'Your groups in each course';
    if (groups.mine.isNotEmpty) {
      return '${groups.mine.take(2).map((g) => g.name).join(', ')} in ${_short(course)}';
    }
    return groups.available.isEmpty
        ? 'Your groups in each course'
        : '${groups.available.length} open to join in ${_short(course)}';
  }

  String _short(AmathubaCourse course) {
    final code = learningCourseCode(course);
    return code.isEmpty ? learningCourseTitle(course) : code;
  }
}

class _SectionNote extends StatelessWidget {
  const _SectionNote({required this.section, required this.retry});

  final AmathubaOverviewSection<Object?> section;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: RidgeSpace.m),
    child: ReadableWidth(
      child: RidgeNote(
        learningError(section.trouble!),
        action: 'Try again',
        onAction: retry,
      ),
    ),
  );
}

extension on AmathubaOverviewSection<Object?> {
  /// It has not loaded since Ridge started. An older copy that is still good
  /// needs no word, but courses from the last time do not say how old they are.
  bool get missing => synced == null && trouble != null;
}
