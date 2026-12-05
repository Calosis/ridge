import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/learning_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_landscape.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_navigation.dart';
import '../../../ui/ridge_select.dart';
import '../course_labels.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import 'amathuba_course_page.dart';

class AmathubaCoursesPage extends StatefulWidget {
  const AmathubaCoursesPage({
    super.key,
    this.initialTab = 0,
    this.client,
    this.initialCourses,
    this.pendingCourses,
  });

  final int initialTab;
  final AmathubaClient? client;
  final List<AmathubaCourse>? initialCourses;
  final Future<List<AmathubaCourse>>? pendingCourses;

  @override
  State<AmathubaCoursesPage> createState() => _CoursesState();
}

class _CoursesState extends State<AmathubaCoursesPage> {
  String search = '';
  int? year;
  bool pinnedOnly = false;
  bool filtersReady = false;
  bool activeOnly = false;
  AmathubaCourseFilterStore? settings;
  String? saveError;

  @override
  void initState() {
    super.initState();
    restoreFilters();
  }

  Future<void> restoreFilters() async {
    try {
      final store = AmathubaCourseFilterStore(
        await SharedPreferences.getInstance(),
      );
      final saved = store.read();
      if (!mounted) return;
      settings = store;
      year = saved.year;
      pinnedOnly = saved.pinnedOnly;
    } catch (_) {
      saveError = 'Couldn’t restore course filters.';
    }
    if (mounted) setState(() => filtersReady = true);
  }

  Future<void> saveFilters() async {
    try {
      await settings?.save(year: year, pinnedOnly: pinnedOnly);
      if (mounted && saveError != null) setState(() => saveError = null);
    } catch (_) {
      if (mounted) {
        setState(
          () => saveError = 'Couldn’t save course filters. Please try again.',
        );
      }
    }
  }

  void setFilters({required int? newYear, required bool pinned}) {
    setState(() {
      year = newYear;
      pinnedOnly = pinned;
    });
    unawaited(saveFilters());
  }

  void openCourse(AmathubaCourse course) => ridgePush(
    context,
    AmathubaCoursePage(
      course: course,
      initialTab: widget.initialTab,
      client: widget.client,
    ),
  );

  @override
  Widget build(BuildContext context) => LearningLoad<List<AmathubaCourse>>(
    title: 'Amathuba',
    padding: coursePagePadding,
    load: (widget.client ?? AmathubaClient.instance).courses,
    loadInitial: () =>
        (widget.client ?? AmathubaClient.instance).courses(preferCached: true),
    initialData: widget.initialCourses,
    pending: widget.pendingCourses,
    content: (courses) {
      if (!filtersReady) return [const Center(child: RidgeLoader())];
      final years = courses.map((c) => c.year).whereType<int>().toSet().toList()
        ..sort((a, b) => b.compareTo(a));
      final visible =
          filterAmathubaCourses(courses, year: year, pinnedOnly: pinnedOnly)
              .where(
                (course) =>
                    (!activeOnly || course.active) &&
                    learningMatches(search, [
                      course.name,
                      course.code,
                      course.semester,
                    ]),
              )
              .toList()
            ..sort(
              (a, b) => learningCourseCode(a).compareTo(learningCourseCode(b)),
            );
      final pinned = visible.where((course) => course.pinned).toList();
      final sections = <String, List<AmathubaCourse>>{};
      for (final courseYear in [...years, null]) {
        final entries = visible
            .where((course) => !course.pinned && course.year == courseYear)
            .toList();
        if (entries.isNotEmpty) {
          sections[courseYear?.toString() ?? 'Other courses'] = entries;
        }
      }

      return [
        CourseToolHeading(
          'Your courses',
          searchHint: 'Search by code or name',
          query: search,
          onSearch: (value) => setState(() => search = value),
        ),
        if (courses.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RidgeSelect<int>(
                label: 'Course year',
                compact: true,
                value: year ?? -1,
                options: [
                  const RidgeOption(-1, 'All years'),
                  for (final value in {
                    ...years,
                    if (year != null && year != 0) year!,
                  })
                    RidgeOption(value, '$value'),
                  if (courses.any((course) => course.year == null) || year == 0)
                    const RidgeOption(0, 'No year listed'),
                ],
                onChanged: (value) => setFilters(
                  newYear: value == -1 ? null : value,
                  pinned: pinnedOnly,
                ),
              ),
              RidgeChip(
                'Pinned',
                selected: pinnedOnly,
                onSelected: () =>
                    setFilters(newYear: year, pinned: !pinnedOnly),
              ),
              RidgeChip(
                'Active',
                selected: activeOnly,
                onSelected: () => setState(() => activeOnly = !activeOnly),
              ),
            ],
          ),
        ],
        if (saveError != null) CourseNotice(saveError!),
        if (pinned.isNotEmpty) ...[
          CourseSection('Pinned courses', count: pinned.length),
          _PinnedCourseRail(courses: pinned, onOpen: openCourse),
        ],
        for (final section in sections.entries)
          _CourseYearSection(
            year: section.key,
            courses: section.value,
            onOpen: openCourse,
          ),
        if (visible.isEmpty)
          CourseEmpty(
            courses.isEmpty ? 'No courses available' : 'No matching courses',
            courses.isEmpty
                ? 'Your courses will appear here when they’re available in Amathuba.'
                : 'Try a different course name or clear your filters.',
            icon: Icons.menu_book_outlined,
          ),
        if (visible.isEmpty && (year != null || pinnedOnly || activeOnly))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                activeOnly = false;
                setFilters(newYear: null, pinned: false);
              },
              child: const Text('Clear filters'),
            ),
          ),
      ];
    },
  );
}

class _CourseYearSection extends StatelessWidget {
  const _CourseYearSection({
    required this.year,
    required this.courses,
    required this.onOpen,
  });

  final String year;
  final List<AmathubaCourse> courses;
  final ValueChanged<AmathubaCourse> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.rc;
    return Padding(
      padding: const EdgeInsets.only(top: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      year,
                      style: RidgeType.display(27, color: colors.ink),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                CourseMeta(
                  '${courses.length} ${courses.length == 1 ? 'course' : 'courses'}',
                ),
              ],
            ),
          ),
          CourseSurface(
            child: Column(
              children: [
                for (final (index, course) in courses.indexed) ...[
                  if (index > 0) const Divider(indent: 28, endIndent: 15),
                  _courseRow(context, course),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _courseRow(BuildContext context, AmathubaCourse course) {
    final colors = context.rc;
    final code = learningCourseCode(course);
    final accent = colors.course(code.isEmpty ? course.name : code);
    final metadata = [
      if (course.semester.isNotEmpty) course.semester,
      if (!course.active) 'Inactive',
    ].join(' · ');
    return InkWell(
      key: ValueKey(course.id),
      onTap: () => onOpen(course),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        child: Row(
          children: [
            Container(
              width: 3,
              height: 28,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .8),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    learningCourseTitle(course),
                    style: RidgeType.display(20, color: colors.ink),
                  ),
                  if (code.isNotEmpty || metadata.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (code.isNotEmpty)
                          Text(
                            code,
                            style: RidgeType.mono(
                              size: 11.5,
                              color: colors.ink2,
                            ),
                          ),
                        if (metadata.isNotEmpty) CourseMeta(metadata),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(Icons.chevron_right_rounded, size: 20, color: colors.ink2),
          ],
        ),
      ),
    );
  }
}

class _PinnedCourseRail extends StatelessWidget {
  const _PinnedCourseRail({required this.courses, required this.onOpen});

  final List<AmathubaCourse> courses;
  final ValueChanged<AmathubaCourse> onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final wideCards = MediaQuery.textScalerOf(context).scale(16) > 21;
      final tileWidth = courses.length == 1
          ? width
          : wideCards
          ? width * .86
          : courses.length == 2
          ? (width - 10) / 2
          : (width * .44).clamp(144.0, 235.0);
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, course) in courses.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                SizedBox(width: tileWidth, child: _tile(context, course)),
              ],
            ],
          ),
        ),
      );
    },
  );

  Widget _tile(BuildContext context, AmathubaCourse course) {
    const ink = RidgeColors.cream;
    final code = learningCourseCode(course);
    final accent = context.rc.course(code);
    final title = learningCourseTitle(course);
    final meta = [
      if (course.semester.isNotEmpty)
        course.semester
      else if (course.year != null)
        '${course.year}',
      if (!course.active) 'Inactive',
    ].join(' · ');
    return Material(
      color: Color.alphaBlend(
        accent.withValues(alpha: .14),
        courseCoverColor(context),
      ),
      shape: ridgeShape(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onOpen(course),
        child: Tooltip(
          message: title,
          excludeFromSemantics: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        code,
                        style: RidgeType.mono(size: 10.5, color: ink),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(Icons.push_pin_outlined, size: 15, color: ink),
                  ],
                ),
                const SizedBox(height: 13),
                Text(
                  title,
                  style: RidgeType.display(21, color: ink),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const Spacer(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        meta,
                        style: TextStyle(
                          fontSize: 11,
                          color: ink.withValues(alpha: .78),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(
                      Icons.arrow_outward_rounded,
                      size: 17,
                      color: ink,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
