import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/announcement_files_api.dart';
import '../../api/amathuba/learning_api.dart';
import '../../core/campus_clock.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'announcement_content.dart';
import 'course_labels.dart';
import 'courses/course_marks.dart';
import 'learning_blank.dart';
import 'learning_content.dart';
import 'learning_course_components.dart';
import 'reading/learning_prose.dart';
import 'reading/lecturer_html.dart';
import 'update_row.dart';
import 'updates_seen.dart';

/// "What is new?" Everything from the student's courses, day by day.
class AmathubaUpdatesPage extends StatefulWidget {
  const AmathubaUpdatesPage({
    super.key,
    this.courseId,
    this.courseTitle,
    this.client,
    this.splits = true,
  });

  final String? courseId;
  final String? courseTitle;
  final AmathubaClient? client;

  /// Shows the open item beside the list when there is room. Off where this
  /// page is itself the item beside a course: items then open on top of it.
  final bool splits;

  @override
  State<AmathubaUpdatesPage> createState() => _UpdatesState();
}

class _UpdatesState extends State<AmathubaUpdatesPage> {
  AmathubaClient get api => widget.client ?? AmathubaClient.instance;

  List<AmathubaUpdate> items = [];
  final cursors = <String>{};
  String? next;
  String? error;
  bool loading = false;
  bool loaded = false;
  _Kind kind = _Kind.all;

  @override
  void initState() {
    super.initState();
    load(reset: true, preferCached: true);
    // This page also opens without the Amathuba tab having been on screen.
    UpdatesSeen.instance.load();
  }

  Future<void> load({bool reset = false, bool preferCached = false}) async {
    if (loading) return;

    setState(() {
      loading = true;
      error = null;
    });
    try {
      final page = await api.updates(
        cursor: reset ? null : next,
        preferCached: preferCached,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          items = [];
          cursors.clear();
        }
        final unique = {for (final item in items) item.id: item};
        for (final item in page.items) {
          unique[item.id] = item;
        }
        items = unique.values.toList()
          ..sort(
            (a, b) =>
                (b.date ?? DateTime(1970)).compareTo(a.date ?? DateTime(1970)),
          );
        next = page.next;
        if (next != null && !cursors.add(next!)) next = null;
        loaded = true;
      });
    } catch (e) {
      if (!mounted) return;
      if (!loaded) {
        setState(() => error = learningError(e));
      } else {
        showLearningTrouble(
          context,
          e,
          onRetry: () {
            if (mounted) load(reset: reset);
          },
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  /// Everything on this page has been seen once the student leaves it.
  @override
  void dispose() {
    final seen = _forCourse(items).toList();
    // After this frame, because the tab underneath listens and rebuilds.
    scheduleMicrotask(
      () => widget.courseId == null
          ? UpdatesSeen.instance.markAllSeen(seen)
          : UpdatesSeen.instance.markOpened(seen),
    );
    super.dispose();
  }

  Iterable<AmathubaUpdate> _forCourse(List<AmathubaUpdate> items) =>
      widget.courseId == null
      ? items
      : items.where((item) => item.courseId == widget.courseId);

  /// [context] is inside the list, so the item opens beside it when it can.
  VoidCallback? _open(BuildContext context, AmathubaUpdate update) {
    final page = updatePage(update, api);
    if (page == null) return null;
    return () {
      UpdatesSeen.instance.open(update);
      RidgeListDetail.open(context, page, id: update.id);
    };
  }

  @override
  Widget build(BuildContext context) {
    final days = <DateTime?, List<AmathubaUpdate>>{};
    for (final item in _forCourse(items).where(kind.shows)) {
      final date = item.date;
      final day = date == null ? null : DateUtils.dateOnly(uctTime(date));
      days.putIfAbsent(day, () => []).add(item);
    }
    final course = widget.courseId;
    final courseTitle =
        widget.courseTitle ??
        (course == null || _forCourse(items).isEmpty
            ? null
            : courseLabel(_forCourse(items).first.course).title);
    final now = ClockScope.now(context);

    final list = RidgePage(
      title: 'Updates',
      subtitle: courseTitle,
      onRefresh: () => load(reset: true),
      refreshing: loading && loaded,
      refreshLabel: 'Refreshing updates',
      pinned: RidgeChipBar<_Kind>(
        value: kind,
        values: {for (final kind in _Kind.values) kind: kind.label},
        onChanged: (value) => setState(() => kind = value),
      ),
      slivers: [
        ListenableBuilder(
          listenable: UpdatesSeen.instance,
          // This context is inside the list, so it has the list's own width.
          builder: (context, _) {
            final entries = days.entries.toList();
            return SliverPadding(
              padding: ridgeGutters(context).copyWith(top: RidgeSpace.s),
              sliver: SliverList.list(
                children: [
                  if (error case final message?)
                    LearningBlank.failed(
                      message,
                      title: 'Couldn’t load updates',
                      onRetry: loading ? null : () => load(reset: true),
                    ),
                  if (loaded && days.isEmpty && !loading)
                    LearningBlank(
                      title: switch (kind) {
                        _Kind.all => 'No recent updates',
                        _Kind.announcements => 'No recent announcements',
                        _Kind.marks => 'No recent marks',
                      },
                      message: next == null
                          ? 'Announcements, new marks and other course news '
                                'show up here.'
                          : 'Load older updates to look further back.',
                      icon: PhosphorIconsDuotone.megaphoneSimple,
                    ),
                  if (loading && !loaded) const RowsSkeleton(count: 5),
                  for (final (index, entry) in entries.indexed)
                    _Day(
                      key: ValueKey(entry.key),
                      title: _dayTitle(entry.key, now),
                      items: entry.value,
                      first: index == 0,
                      showCourse: course == null,
                      now: now,
                      open: (item) => _open(context, item),
                    ),
                  if (next != null && loaded)
                    Padding(
                      padding: const EdgeInsets.only(top: RidgeSpace.xl),
                      child: RidgeButton(
                        label: 'Load older updates',
                        variant: RidgeButtonStyle.tonal,
                        expand: context.window.compact,
                        loading: loading,
                        onPressed: loading ? null : load,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
    if (!widget.splits) return list;
    return RidgeListDetail(
      placeholder: const Scaffold(
        body: Center(
          child: RidgeEmpty(
            title: 'Nothing open',
            message: 'Choose an update to read it here.',
            icon: PhosphorIconsDuotone.megaphoneSimple,
          ),
        ),
      ),
      list: list,
    );
  }
}

enum _Kind {
  all('Everything'),
  announcements('Announcements'),
  marks('Marks');

  const _Kind(this.label);

  final String label;

  bool shows(AmathubaUpdate update) => switch (this) {
    all => true,
    announcements => update.announcementId != null,
    marks => update.gradeId != null,
  };
}

String _dayTitle(DateTime? day, DateTime now) {
  if (day == null) return 'No date';
  final ago = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  return switch (ago) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => day.year == now.year ? dayName(day) : '${dayName(day)} ${day.year}',
  };
}

class _Day extends StatelessWidget {
  const _Day({
    super.key,
    required this.title,
    required this.items,
    required this.first,
    required this.showCourse,
    required this.now,
    required this.open,
  });

  final String title;
  final List<AmathubaUpdate> items;
  final bool first;
  final bool showCourse;
  final DateTime now;
  final VoidCallback? Function(AmathubaUpdate) open;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeSection(title, first: first),
      RidgeGroup(
        inset: updateRowInset,
        children: [
          for (final item in items)
            UpdateRow(
              key: ValueKey(item.id),
              update: item,
              now: now,
              isNew: UpdatesSeen.instance.isNew(item),
              selected: RidgeListDetail.selected(context) == item.id,
              showCourse: showCourse,
              timeOnly: true,
              onTap: open(item),
            ),
        ],
      ),
    ],
  );
}

/// The page an update opens, or null when Amathuba gives it no content.
Widget? updatePage(AmathubaUpdate update, AmathubaClient client) =>
    switch (update) {
      AmathubaUpdate(announcementId: final id?) => AmathubaAnnouncementPage(
        id: id,
        update: update,
        client: client,
      ),
      AmathubaUpdate(gradeId: final id?) => AmathubaGradeLoadPage(
        id: id,
        update: update,
        client: client,
      ),
      _ => null,
    };

class AmathubaAnnouncementPage extends StatefulWidget {
  const AmathubaAnnouncementPage({
    super.key,
    required this.id,
    this.update,
    this.client,
  });

  final String id;
  final AmathubaUpdate? update;
  final AmathubaClient? client;

  @override
  State<AmathubaAnnouncementPage> createState() => _AnnouncementState();
}

class _AnnouncementState extends State<AmathubaAnnouncementPage> {
  String get id => widget.id;
  AmathubaUpdate? get update => widget.update;
  AmathubaClient get _api => widget.client ?? AmathubaClient.instance;

  Future<AnnouncementNews>? _news;

  /// The words and the files are kept in two places, and neither has to wait
  /// for the other.
  Future<AmathubaAnnouncement> _open() {
    final announcement = _api.announcement(id, preferCached: true);
    _news = _api.announcementNews(
      update?.courseId ?? '',
      id,
      title: announcement.then((announcement) => announcement.title),
      preferCached: true,
    )..ignore();
    return announcement;
  }

  Future<AmathubaAnnouncement> _again() {
    _news = null;
    return _api.announcement(id);
  }

  @override
  Widget build(BuildContext context) {
    final look = UpdateLook.of(context, update);
    return LearningLoad<AmathubaAnnouncement>(
      // The alert carries the title, so the page opens with it in place.
      title: update?.message ?? 'Announcement',
      titleOf: (announcement) => announcement.title,
      longTitle: true,
      paint: look?.paint,
      seed: look?.seed,
      header: look?.byline(PhosphorIconsFill.megaphoneSimple),
      load: _again,
      loadInitial: _open,
      content: (announcement) => [
        const SizedBox(height: RidgeSpace.l),
        AnnouncementContent(
          client: _api,
          courseId: update?.courseId ?? '',
          id: id,
          announcement: announcement,
          coming: _news,
          words: lecturerHtmlIsEmpty(announcement.body)
              ? const LearningBlank(
                  title: 'No text',
                  message: 'This announcement only has a title.',
                  icon: PhosphorIconsDuotone.megaphoneSimple,
                )
              : RidgeReading(
                  folds: false,
                  child: LearningProse(
                    announcement.body,
                    client: _api,
                    known: '${update?.course ?? ''} ${announcement.title}',
                  ),
                ),
        ),
      ],
    );
  }
}
