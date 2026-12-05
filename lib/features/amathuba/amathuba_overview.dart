import 'package:material_ui/material_ui.dart';
import 'package:html/parser.dart' as html;
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/learning_api.dart';
import '../../core/campus_clock.dart';
import '../../data/amathuba/amathuba_overview.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_select.dart';
import '../../ui/ridge_skeleton.dart';
import 'amathuba_course_tools_page.dart';
import 'amathuba_learning_page.dart';
import 'learning_snapshot.dart';
import 'released_marks_deck.dart';

String _courseCode(AmathubaCourse course) =>
    RegExp(r'^[A-Z]{3}\d{4}[A-Z]?').firstMatch(course.code)?.group(0) ??
    course.code.split(RegExp(r'[_ |]')).firstOrNull ??
    course.name;

String _courseName(AmathubaCourse course) => course.name.contains('|')
    ? course.name.split('|').skip(1).join('|').trim()
    : course.name;

final _markCourseLabel = RegExp(
  r'^([A-Z]{3}\d{4}[A-Z]?)(?:[ _]+((?:19|20)\d{2}))?\s*\|\s*(\S.*)$',
);

String _preview(String value) =>
    (html
                .parseFragment(
                  value.replaceAll(
                    RegExp(
                      r'<br\s*/?>|</(?:p|div|li|td|th|tr)>',
                      caseSensitive: false,
                    ),
                    ' ',
                  ),
                )
                .text ??
            '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

String _when(BuildContext context, DateTime date) {
  final local = uctTime(date), now = ClockScope.now(context);
  final day = DateTime(local.year, local.month, local.day);
  final today = DateTime(now.year, now.month, now.day);
  final label = day == today
      ? 'Today'
      : day == today.subtract(const Duration(days: 1))
      ? 'Yesterday'
      : '${local.day} ${campusMonths[local.month - 1].substring(0, 3)}${local.year != now.year ? ' ${local.year}' : ''}';
  return '$label · ${TimeOfDay.fromDateTime(local).format(context)}';
}

class AmathubaOverview extends StatelessWidget {
  const AmathubaOverview({
    super.key,
    required this.controller,
    required this.open,
    required this.openWork,
  });

  final AmathubaOverviewController controller;
  final void Function(Widget page) open;
  final ValueChanged<AmathubaWorkFilter> openWork;

  void openCourse(AmathubaCourse course, [int tab = 0]) => open(
    AmathubaCoursePage(
      course: course,
      initialTab: tab,
      client: controller.client,
    ),
  );

  void openCourses([int tab = 0]) {
    final courses = controller.courses;
    final synced = courses.synced;
    open(
      AmathubaCoursesPage(
        initialTab: tab,
        client: controller.client,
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
    if (update.announcementId != null) {
      open(
        AmathubaAnnouncementPage(
          id: update.announcementId!,
          update: update,
          client: controller.client,
        ),
      );
    } else if (update.gradeId != null) {
      open(
        AmathubaGradeLoadPage(id: update.gradeId!, client: controller.client),
      );
    } else {
      open(
        AmathubaUpdatesPage(
          courseId: update.courseId.isEmpty ? null : update.courseId,
          client: controller.client,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          campusDate(ClockScope.now(context)),
          style: TextStyle(fontSize: 12, color: c.ink2),
        ),
        const SizedBox(height: 8),
        Text('Your learning.', style: RidgeType.display(38, color: c.ink)),
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(Icons.check_circle_outline, size: 14, color: c.fynbos),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                controller.refreshing
                    ? 'Refreshing your learning overview…'
                    : controller.lastSynced == null
                    ? 'Connected to Amathuba'
                    : 'Connected · Updated ${TimeOfDay.fromDateTime(uctTime(controller.lastSynced!)).format(context)}',
                style: TextStyle(fontSize: 12, color: c.ink2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _TwoColumns(
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _week(context),
              const SizedBox(height: 14),
              _tools(context),
            ],
          ),
          right: _updates(context),
        ),
        const SizedBox(height: 28),
        _TwoColumns(left: _courses(context), right: _feedback(context)),
        const SizedBox(height: 32),
        _focus(context),
      ],
    );
  }

  Widget _week(BuildContext context) {
    final work = controller.work;
    final now = controller.now();
    final due = work.value == null
        ? null
        : filterAmathubaWork(work.value!, AmathubaWorkFilter.dueSoon, now);
    final overdue = work.value == null
        ? null
        : filterAmathubaWork(work.value!, AmathubaWorkFilter.overdue, now);
    final next = work.value
        ?.where((w) => !w.completed && w.due != null && !w.due!.isBefore(now))
        .firstOrNull;
    final undated =
        work.value?.where((w) => !w.completed && w.due == null).length ?? 0;
    return LearningSnapshot(
      courses: controller.courses.value == null
          ? null
          : controller.currentCourses.length,
      dueSoon: due?.length,
      overdue: overdue?.length,
      undated: undated,
      nextTitle: next?.title,
      nextWhen: next == null ? null : _when(context, next.due!),
      error: work.error == null
          ? null
          : work.value == null
          ? 'Deadlines unavailable. Pull down to retry.'
          : 'Couldn’t refresh deadlines. Showing the previous sync.',
      onCourses: openCourses,
      onWork: openWork,
    );
  }

  Widget _tools(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 460 ? 4 : 2;
      final width = (constraints.maxWidth - 10 * (columns - 1)) / columns;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final tool in [
            (
              'Assignments',
              PhosphorIconsRegular.clipboardText,
              0,
              context.rc.disa,
            ),
            (
              'Discussions',
              PhosphorIconsRegular.chatsCircle,
              1,
              context.rc.atlantic,
            ),
            ('Groups', PhosphorIconsRegular.usersThree, 2, context.rc.fynbos),
            ('Marks', PhosphorIconsRegular.chartBar, 3, context.rc.erica),
          ])
            SizedBox(
              width: width,
              child: RidgeCard(
                padding: const EdgeInsets.all(14),
                onTap: () => openCourses(tool.$3),
                child: Row(
                  children: [
                    Icon(tool.$2, color: tool.$4, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tool.$1,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _courses(BuildContext context) {
    final section = controller.courses;
    final current = controller.currentCourses;
    final featured = (current.isNotEmpty ? current : controller.orderedCourses)
        .take(4)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle('Your courses', action: 'View all', onTap: openCourses),
        if (section.value != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              current.any((c) => c.year == controller.now().year)
                  ? '${current.length} courses in ${controller.now().year}'
                  : '${section.value!.length} courses in Amathuba',
              style: TextStyle(fontSize: 12, color: context.rc.ink2),
            ),
          ),
        _SectionState(section: section, retry: controller.refresh),
        if (section.value?.isEmpty == true)
          const _QuietNote('No courses are available to this connection.'),
        if (featured.isNotEmpty)
          RidgeCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < featured.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 20,
                      endIndent: 20,
                      color: context.rc.line,
                    ),
                  _courseRow(context, featured[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _courseRow(BuildContext context, AmathubaCourse course) {
    final color = context.rc.course(_courseCode(course));
    final notifications = [
      if ((course.assignmentUpdates ?? 0) > 0)
        '${course.assignmentUpdates} assignment updates',
      if ((course.discussionUpdates ?? 0) > 0)
        '${course.discussionUpdates} discussion updates',
    ];
    return RidgePress(
      onTap: () => openCourse(course),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 4,
              height: 46,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _courseCode(course),
                    style: TextStyle(
                      fontFamily: 'GeistMono',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _courseName(course),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (notifications.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        notifications.join(' · '),
                        style: TextStyle(fontSize: 11, color: context.rc.ink2),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              course.pinned ? Icons.push_pin_outlined : Icons.chevron_right,
              size: 17,
              color: context.rc.ink3,
            ),
          ],
        ),
      ),
    );
  }

  Widget _updates(BuildContext context) {
    final section = controller.updates;
    final items = section.value?.take(3).toList() ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          'Recent activity',
          action: 'View all',
          onTap: () => open(AmathubaUpdatesPage(client: controller.client)),
        ),
        _SectionState(section: section, retry: controller.refresh),
        if (section.value?.isEmpty == true)
          const _QuietNote(
            'No course updates to show yet. Announcements and released marks will appear here.',
          ),
        for (final update in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: RidgeCard(
              onTap: () => openUpdate(update),
              padding: const EdgeInsets.all(18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    update.gradeId != null
                        ? PhosphorIconsRegular.exam
                        : PhosphorIconsRegular.megaphone,
                    size: 22,
                    color: update.gradeId != null
                        ? context.rc.fynbos
                        : context.rc.amber,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          update.message,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          update.course,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: context.rc.ink2,
                          ),
                        ),
                        if (update.date != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              _when(context, update.date!),
                              style: TextStyle(
                                fontSize: 11,
                                color: context.rc.ink3,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, size: 16, color: context.rc.ink3),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _feedback(BuildContext context) {
    final marks = controller.releasedMarks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          'Marks & feedback',
          action: 'All marks',
          onTap: () => openCourses(3),
        ),
        if (marks.isEmpty &&
            controller.releasedMarksLoading &&
            controller.updates.error == null)
          const RidgeLoadingCards()
        else if (marks.isEmpty)
          RidgeCard(
            onTap: () => openCourses(3),
            child: ReleasedMarkContent(
              label: 'Published by your lecturers',
              status: controller.updates.error != null
                  ? 'Recent marks couldn’t load. Open All marks to try again.'
                  : 'Open a course to see its marks and lecturer feedback.',
            ),
          )
        else if (marks.length == 1)
          RidgeCard(
            onTap: () => openUpdate(marks.first.update),
            child: _markContent(context, marks.first, 0),
          )
        else
          ReleasedMarksDeck(
            key: ValueKey(marks.map((mark) => mark.update.gradeId).join(',')),
            cards: [
              for (final (index, mark) in marks.indexed)
                _markContent(context, mark, index),
            ],
            onOpen: (index) => openUpdate(marks[index].update),
          ),
      ],
    );
  }

  Widget _markContent(
    BuildContext context,
    AmathubaReleasedMark mark,
    int index,
  ) {
    final grade = mark.grade.value;
    final feedback = grade?.feedback?.trim();
    final course = mark.update.course.trim();
    final courseParts = _markCourseLabel.firstMatch(course);
    return ReleasedMarkContent(
      label: index == 0 ? 'Latest released mark' : 'Released mark',
      status: mark.grade.loading
          ? 'Loading mark…'
          : 'Open to try loading this mark again.',
      course: courseParts?.group(3) ?? course,
      courseCode: courseParts?.group(1),
      courseYear: courseParts?.group(2),
      date: mark.update.date == null ? null : _when(context, mark.update.date!),
      grade: grade,
      feedback: feedback == null || feedback.isEmpty
          ? null
          : _preview(feedback),
    );
  }

  Widget _focus(BuildContext context) {
    final course = controller.focusedCourse;
    final filters = controller.courseFocusFilters;
    const pinnedLabel = 'Pinned';
    const noYearLabel = 'No year listed';
    final choices = {
      for (final item in controller.orderedCourses)
        if (item.orgUnitId != null) item.id: item,
    };
    final years =
        choices.values.map((item) => item.year).nonNulls.toSet().toList()
          ..sort((a, b) => b.compareTo(a));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('In your courses'),
        Text(
          'Conversations and the people you’re learning with.',
          style: TextStyle(fontSize: 13, color: context.rc.ink2),
        ),
        const SizedBox(height: 16),
        if (course != null)
          SizedBox(
            width: 480,
            child: RidgeSelect<String>(
              label: 'Course focus',
              searchHint: 'Search by code or name',
              selectedFilters: {
                if (filters.pinnedOnly) 0: pinnedLabel,
                if (filters.year case final year?)
                  1: year == 0 ? noYearLabel : '$year',
              },
              onFiltersChanged: (selected) => controller.setCourseFocusFilters(
                year: selected[1] == noYearLabel
                    ? 0
                    : int.tryParse(selected[1] ?? ''),
                pinnedOnly: selected[0] == pinnedLabel,
              ),
              filterGroups: [
                {pinnedLabel: (id) => choices[id]?.pinned == true},
                {
                  for (final year in years)
                    '$year': (id) => choices[id]?.year == year,
                  if (choices.values.any((item) => item.year == null))
                    noYearLabel: (id) => choices[id]?.year == null,
                },
              ],
              icon: PhosphorIconsRegular.graduationCap,
              value: course.id,
              options: [
                for (final item in choices.values)
                  RidgeOption(
                    item.id,
                    '${_courseCode(item)}${item.year == null ? '' : ' · ${item.year}'} · ${_courseName(item)}',
                  ),
              ],
              onChanged: controller.selectCourse,
            ),
          ),
        const SizedBox(height: 16),
        if (course == null)
          const _QuietNote(
            'Your discussion and group previews will appear when your courses load.',
          )
        else
          _TwoColumns(
            left: _discussionPreview(context, course),
            right: _groupPreview(context, course),
            breakpoint: 700,
          ),
      ],
    );
  }

  Widget _discussionPreview(BuildContext context, AmathubaCourse course) {
    final section = controller.forums;
    return RidgeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            'Discussions',
            action: 'Open',
            onTap: () => openCourse(course, 1),
            compact: true,
          ),
          _SectionState(section: section, retry: controller.refreshFocus),
          if (section.value case final forums?) ...[
            Text(
              '${forums.length} ${forums.length == 1 ? 'forum' : 'forums'}${(course.discussionUpdates ?? 0) > 0 ? ' · ${course.discussionUpdates} updates' : ''}',
              style: TextStyle(fontSize: 12, color: context.rc.ink2),
            ),
            if (forums.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'No discussion forums are available in this course.',
                ),
              ),
            for (final forum in forums.take(3))
              _PreviewRow(
                icon: PhosphorIconsRegular.chatCircle,
                color: context.rc.atlantic,
                title: forum.name,
                subtitle: forum.locked ? 'Locked' : null,
                onTap: () => open(
                  AmathubaDiscussionTopicsPage(
                    orgUnitId: course.orgUnitId!,
                    forum: forum,
                    client: controller.client,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _groupPreview(BuildContext context, AmathubaCourse course) {
    final section = controller.groups;
    return RidgeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            'Your groups',
            action: 'Manage',
            onTap: () => openCourse(course, 2),
            compact: true,
          ),
          _SectionState(section: section, retry: controller.refreshFocus),
          if (section.value case final groups?) ...[
            Text(
              '${groups.mine.length} joined${groups.availableError == null ? ' · ${groups.available.length} available to join' : ''}',
              style: TextStyle(fontSize: 12, color: context.rc.ink2),
            ),
            if (groups.mine.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('You haven’t joined a group in this course.'),
              ),
            for (final group in groups.mine.take(2))
              _PreviewRow(
                icon: PhosphorIconsRegular.usersThree,
                color: context.rc.fynbos,
                title: group.name,
                subtitle: _preview(group.description).isEmpty
                    ? group.category
                    : _preview(group.description),
                onTap: () => openCourse(course, 2),
              ),
            if (groups.available.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'There are groups open for self-enrolment.',
                  style: TextStyle(fontSize: 12, color: context.rc.fynbos),
                ),
              ),
            if (groups.availableError != null)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Available groups couldn’t refresh. Open Groups to retry.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _TwoColumns extends StatelessWidget {
  const _TwoColumns({
    required this.left,
    required this.right,
    this.breakpoint = 900,
  });

  final Widget left;
  final Widget right;
  final double breakpoint;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth >= breakpoint
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 6, child: left),
              const SizedBox(width: 24),
              Expanded(flex: 5, child: right),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [left, const SizedBox(height: 28), right],
          ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(
    this.title, {
    this.action,
    this.onTap,
    this.compact = false,
  });

  final String title;
  final String? action;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: compact ? 4 : 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: compact
                ? const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)
                : RidgeType.display(24, color: context.rc.ink),
          ),
        ),
        if (action != null)
          TextButton(
            onPressed: onTap,
            child: Text(action!, style: const TextStyle(fontSize: 12)),
          ),
      ],
    ),
  );
}

class _QuietNote extends StatelessWidget {
  const _QuietNote(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => RidgeCard(
    child: Text(
      message,
      style: TextStyle(fontSize: 14, height: 1.5, color: context.rc.ink2),
    ),
  );
}

class _SectionState<T> extends StatelessWidget {
  const _SectionState({required this.section, required this.retry});

  final AmathubaOverviewSection<T> section;
  final Future<void> Function() retry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (section.loading && section.value == null) const RidgeLoadingCards(),
      if (section.error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                section.value == null
                    ? section.error!
                    : 'Couldn’t refresh. Showing the previous sync.',
                style: TextStyle(fontSize: 12, color: context.rc.ink2),
              ),
              TextButton(
                onPressed: section.loading ? null : retry,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
    ],
  );
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgePress(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: context.rc.ink2),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right, size: 16, color: context.rc.ink3),
        ],
      ),
    ),
  );
}
