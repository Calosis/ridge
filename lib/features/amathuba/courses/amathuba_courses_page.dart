import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transition_lab/transition_lab.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../app/campus_store.dart';
import '../../../api/amathuba/learning_api.dart';
import '../../../core/campus_clock.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_select.dart';
import '../../../ui/ridge_skeleton.dart';
import '../course_labels.dart';
import '../course_pins.dart';
import '../learning_blank.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import 'amathuba_course_page.dart';
import 'course_cover.dart';

/// Every course by year. Also the way to pick a course for its discussions,
/// groups or marks, through [initialTab].
class AmathubaCoursesPage extends StatefulWidget {
  const AmathubaCoursesPage({
    super.key,
    this.initialTab = 0,
    this.client,
    this.initialCourses,
    this.pendingCourses,
    this.store,
  });

  final int initialTab;
  final AmathubaClient? client;
  final List<AmathubaCourse>? initialCourses;
  final Future<List<AmathubaCourse>>? pendingCourses;
  final CampusStore? store;

  @override
  State<AmathubaCoursesPage> createState() => _CoursesState();
}

// The filter's other choices are years, and 0 for courses without one.
const _all = -1, _pinned = -2, _active = -3;

class _CoursesState extends State<AmathubaCoursesPage> {
  String search = '';
  int filter = _all;
  bool filtersReady = false;
  AmathubaCourseFilterStore? settings;

  @override
  void initState() {
    super.initState();
    restoreFilters();
  }

  Future<void> restoreFilters() async {
    await CoursePins.instance.load();
    try {
      final store = AmathubaCourseFilterStore(
        await SharedPreferences.getInstance(),
      );
      final saved = store.read();
      if (!mounted) return;
      settings = store;
      filter = saved.pinnedOnly ? _pinned : saved.year ?? _all;
    } catch (_) {
      // Then it starts with all years, as the filter says.
    }
    if (mounted) setState(() => filtersReady = true);
  }

  void setFilter(int value) {
    setState(() => filter = value);
    unawaited(saveFilter());
  }

  Future<void> saveFilter() async {
    try {
      await settings?.save(
        year: filter < 0 ? null : filter,
        pinnedOnly: filter == _pinned,
      );
    } catch (_) {
      if (mounted) {
        showRidgeToast(
          context,
          'Not saved. Check that your phone has space left, then try again.',
        );
      }
    }
  }

  void openCourse(AmathubaCourse course) => pushFromCover(
    context,
    ('courses', course.id),
    AmathubaCoursePage(
      course: course,
      initialTab: widget.initialTab,
      client: widget.client,
      store: widget.store,
    ),
  );

  bool _shows(AmathubaCourse course) =>
      switch (filter) {
        _all => true,
        _pinned => CoursePins.instance.contains(course),
        _active => course.active,
        0 => course.year == null,
        final year => course.year == year,
      } &&
      learningMatches(search, [course.name, course.code, course.semester]);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: CoursePins.instance,
    builder: (context, _) => LearningLoad<List<AmathubaCourse>>(
      title: switch (widget.initialTab) {
        1 => 'Discussions',
        2 => 'Groups',
        3 => 'Marks by course',
        _ => 'Courses',
      },
      subtitle: widget.initialTab == 0 ? null : 'Choose a course',
      load: (widget.client ?? AmathubaClient.instance).courses,
      loadInitial: () => (widget.client ?? AmathubaClient.instance).courses(
        preferCached: true,
      ),
      initialData: widget.initialCourses,
      pending: widget.pendingCourses,
      initialLoading: const _CoursesSkeleton(),
      maxWidth: RidgeSpace.maxWide,
      pinnedOf: _controls,
      // Two lines of text with the space around them, or one.
      pinnedHeight: _stacked
          ? 2 * (MediaQuery.textScalerOf(context).scale(23) + 26) + 20
          : 60,
      content: _content,
    ),
  );

  /// Large text on a phone leaves no room for a field beside the filter.
  bool get _stacked =>
      largeText(context) && !context.window.short && context.window.compact;

  Widget _controls(List<AmathubaCourse>? courses) {
    final years = {
      for (final course in courses ?? const <AmathubaCourse>[]) ?course.year,
      if (filter > 0) filter,
    }.toList()..sort((a, b) => b.compareTo(a));
    // One tree at every text size, so that typed text is never lost.
    return ReadableWidth(
      child: Flex(
        direction: _stacked ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: _stacked
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        spacing: RidgeSpace.s,
        children: [
          Flexible(
            fit: _stacked ? FlexFit.loose : FlexFit.tight,
            child: RidgeSearchField(
              hint: 'Search courses',
              onChanged: (value) => setState(() => search = value),
            ),
          ),
          RidgeSelect<int>(
            label: 'Show courses',
            compact: true,
            value: filter,
            options: [
              const RidgeOption(_all, 'All years'),
              const RidgeOption(
                _pinned,
                'Pinned',
                icon: PhosphorIconsRegular.pushPin,
              ),
              const RidgeOption(_active, 'Active'),
              for (final year in years) RidgeOption(year, '$year'),
              if (filter == 0 ||
                  (courses?.any((course) => course.year == null) ?? false))
                const RidgeOption(0, 'No year listed'),
            ],
            onChanged: setFilter,
          ),
        ],
      ),
    );
  }

  List<Widget> _content(List<AmathubaCourse> courses) {
    if (!filtersReady) return const [_CoursesSkeleton()];
    final visible = courses.where(_shows).toList()
      ..sort((a, b) => courseSeed(a).compareTo(courseSeed(b)));
    if (visible.isEmpty) {
      return [
        LearningBlank(
          title: courses.isEmpty ? 'No courses yet' : 'No courses match',
          message: courses.isEmpty
              ? 'They show up here when Amathuba lists them.'
              : filter == _all
              ? 'Try another name or code.'
              : 'Try another name or code, or show all years.',
          icon: PhosphorIconsDuotone.books,
          action: filter == _all ? null : 'Show all years',
          onAction: () => setFilter(_all),
        ),
      ];
    }

    final pins = CoursePins.instance;
    final pinned = visible.where(pins.contains).toList();
    final rest = visible.where((course) => !pins.contains(course)).toList();
    final years = {for (final course in rest) course.year}.toList()
      ..sort((a, b) => (b ?? 0).compareTo(a ?? 0));
    // This year's courses, or the most recent ones during the holidays.
    final thisYear = ClockScope.now(context).year;
    final current = years.contains(thisYear) ? thisYear : years.firstOrNull;
    return [
      if (pinned.isNotEmpty) ...[
        const RidgeSection('Pinned', first: true),
        _grid(pinned),
      ],
      for (final (index, year) in years.indexed) ...[
        RidgeSection(
          year == null ? 'Other courses' : '$year',
          first: index == 0 && pinned.isEmpty,
        ),
        if (year != null && year == current || !context.window.compact)
          _grid(rest.where((course) => course.year == year).toList())
        else
          RidgeGroup(
            inset: _rowInset,
            children: [
              for (final course in rest.where((c) => c.year == year))
                _CourseRow(
                  key: ValueKey(course.id),
                  course: course,
                  onOpen: () => openCourse(course),
                ),
            ],
          ),
      ],
    ];
  }

  Widget _grid(List<AmathubaCourse> courses) => CourseGrid(
    children: [
      for (final course in courses)
        CourseCover(
          key: ValueKey(course.id),
          course: course,
          tag: ('courses', course.id),
          pinButton: true,
          news: courseNews(course, discussionsOnly: widget.initialTab == 1),
          onOpen: () => openCourse(course),
        ),
    ],
  );
}

/// Where the hairline between course rows starts.
const _rowInset = 74.0;

class _CourseRow extends StatelessWidget {
  const _CourseRow({super.key, required this.course, required this.onOpen});

  final AmathubaCourse course;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final code = learningCourseCode(course);
    return RidgeRow(
      onLongPress: () => toggleCoursePin(context, course),
      leading: ZoomSource(
        tag: ('courses', course.id),
        borderRadius: RidgeRadius.tile,
        child: SizedBox.square(
          dimension: 44,
          child: RidgeCover(
            paint: coursePaintOf(context, course),
            seed: courseSeed(course),
            radius: RidgeRadius.tile,
            padding: EdgeInsets.zero,
            child: const SizedBox.expand(),
          ),
        ),
      ),
      title: learningCourseTitle(course),
      subtitle: [
        if (code.isNotEmpty) code,
        if (course.semester.isNotEmpty) course.semester,
        // Of a course from an earlier year that is no news.
        if (!course.active &&
            (course.year ?? 0) >= ClockScope.now(context).year)
          'Not active',
      ].join(' · '),
      trailing: CoursePinButton(course: course),
      onTap: onOpen,
    );
  }
}

class _CoursesSkeleton extends StatelessWidget {
  const _CoursesSkeleton();

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: CourseGrid(
      children: [
        for (var i = 0; i < 4; i++)
          const SkeletonBlock(
            height: double.infinity,
            radius: RidgeRadius.card,
          ),
      ],
    ),
  );
}
