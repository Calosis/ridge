import 'package:material_ui/material_ui.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../app/campus_store.dart';
import '../../api/amathuba/learning_api.dart';
import '../../core/campus_clock.dart';
import '../../data/amathuba/amathuba_overview.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import '../services/uct_web_page.dart';
import 'amathuba_updates_page.dart';
import 'courses/amathuba_course_page.dart';
import 'courses/amathuba_courses_page.dart';
import 'learning_content.dart';
import 'course_labels.dart';
import 'course_pins.dart';
import 'courses/course_cover.dart';
import 'learning_blank.dart';
import 'learning_course_components.dart';
import 'learning_snapshot.dart';
import 'news/overview_doors.dart';
import 'news/overview_news.dart';
import 'open_activity.dart';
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
        _news(),
        _elsewhere(),
      ];
    }
    return [
      _troubles(),
      RidgeColumns(
        flow: true,
        maxColumns: 2,
        gap: RidgeSpace.xl,
        children: [_due(), _news(first: true)],
      ),
      _Shelf(overview: this, grid: true),
      _elsewhere(),
      const SizedBox.shrink(),
    ];
  }

  /// When nothing can be reached there is one message, not one per section.
  bool get _offline =>
      controller.lastSynced == null &&
      controller.courses.trouble != null &&
      controller.work.trouble != null &&
      controller.updates.trouble != null;

  /// The page has its sign-in at the same place, and fades from one to the
  /// other.
  Widget _troubles() => RidgeArrival(
    stamp: _offline ? 'failed' : 'fine',
    child: !_offline
        ? const SizedBox(width: double.infinity)
        : ReadableWidth(
            child: LearningBlank.failed(
              learningError(controller.courses.trouble!),
              title: 'Couldn’t load Amathuba',
              trouble: controller.courses.trouble,
              onRetry: controller.refreshing ? null : controller.refresh,
            ),
          ),
  );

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

  Widget _news({bool first = false}) {
    final section = controller.updates;
    if (_offline && section.value == null) return const SizedBox.shrink();
    return OverviewNews(
      controller: controller,
      first: first,
      gradeOf: gradeOf,
      onOpen: openUpdate,
      onAll: openUpdates,
      note: section.missing && !_offline
          ? _SectionNote(
              section: section,
              retry: controller.refreshing ? null : controller.refresh,
            )
          : null,
    );
  }

  Widget _elsewhere() => OverviewDoors(overview: this);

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

  void openUpdates([String? courseId]) => open(
    AmathubaUpdatesPage(
      courseId: courseId,
      client: controller.client,
      gradeOf: gradeOf,
    ),
  );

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
        104 +
        MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6).scale(66);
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
        // Pinning one moves it to the front.
        ListenableBuilder(
          listenable: CoursePins.instance,
          builder: (context, _) {
            final courses = switch (section.value) {
              final all? => CoursePins.instance.shelf(
                controller.currentCourses,
                all,
              ),
              null => null,
            };
            return RidgeArrival(
              stamp: courses?.map((course) => course.id).join(' '),
              child: switch (courses) {
                null when section.loading => _waiting(width, height),
                null => const SizedBox(width: double.infinity),
                [] when section.value!.isEmpty => const LearningBlank(
                  title: 'No courses yet',
                  message:
                      'Your courses show up here when they open on Amathuba.',
                  place: LearningPlace.courses,
                ),
                _ when grid => CourseGrid(
                  children: [for (final course in courses) _cover(course)],
                ),
                _ => _row(courses, width, height),
              },
            );
          },
        ),
      ],
    );
  }

  Widget _row(List<AmathubaCourse> courses, double width, double height) =>
      RidgeBleed(
        child: SizedBox(
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: RidgeSpace.gutter),
            itemCount: courses.length,
            separatorBuilder: (_, _) => const SizedBox(width: RidgeSpace.m),
            itemBuilder: (context, index) => SizedBox(
              key: ValueKey(courses[index].id),
              width: width,
              child: _cover(courses[index]),
            ),
          ),
        ),
      );

  Widget _waiting(double width, double height) => RidgeBleed(
    child: RidgeSkeleton(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: RidgeSpace.gutter),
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
  );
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
        posted: RidgePosted(section.trouble!, who: 'Amathuba'),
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
