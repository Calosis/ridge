import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/learning_api.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import 'courses/course_marks.dart';
import 'learning_content.dart';
import 'learning_course_components.dart';

class AmathubaUpdatesPage extends StatefulWidget {
  const AmathubaUpdatesPage({
    super.key,
    this.courseId,
    this.courseTitle,
    this.client,
  });

  final String? courseId;
  final String? courseTitle;
  final AmathubaClient? client;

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
  bool retryReset = true;

  @override
  void initState() {
    super.initState();
    load(reset: true, preferCached: true);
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
      if (mounted) {
        setState(() {
          error = learningError(e);
          retryReset = reset;
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  VoidCallback? _open(BuildContext context, AmathubaUpdate update) {
    if (update.announcementId case final id?) {
      return () => ridgePush(
        context,
        AmathubaAnnouncementPage(id: id, update: update, client: api),
      );
    }
    if (update.gradeId case final id?) {
      return () =>
          ridgePush(context, AmathubaGradeLoadPage(id: id, client: api));
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final days = <DateTime?, List<AmathubaUpdate>>{};
    for (final item in items) {
      if (widget.courseId != null && item.courseId != widget.courseId) continue;
      final date = item.date;
      final day = date == null ? null : DateUtils.dateOnly(uctTime(date));
      days.putIfAbsent(day, () => []).add(item);
    }
    final courseTitle =
        widget.courseTitle ??
        (widget.courseId == null || days.isEmpty
            ? ''
            : _updateCourseName(days.values.first.first.course));

    return Scaffold(
      appBar: AppBar(title: const Text('Course updates')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: RefreshIndicator(
              onRefresh: () => load(reset: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: coursePagePadding,
                children: [
                  if (courseTitle.isNotEmpty)
                    CourseHeading(courseTitle, size: 32),
                  if (error case final message?) ...[
                    CourseNotice(message),
                    RidgeButton(
                      label: 'Retry',
                      icon: Icons.refresh_rounded,
                      variant: RidgeButtonStyle.outline,
                      onPressed: loading ? null : () => load(reset: retryReset),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (loaded && days.isEmpty && !loading)
                    CourseEmpty(
                      'No recent updates',
                      next == null
                          ? 'Pull down to check for new updates.'
                          : 'Load older updates to look further back.',
                      icon: Icons.notifications_none_rounded,
                    ),
                  for (final entry in days.entries) ...[
                    CourseSection(
                      entry.key == null
                          ? 'Date unavailable'
                          : _updateDate(context, entry.key!),
                    ),
                    CourseSurface(
                      child: Column(
                        children: [
                          for (final (index, item) in entry.value.indexed) ...[
                            if (index > 0)
                              const Divider(indent: 16, endIndent: 16),
                            _CourseUpdateRow(
                              item: item,
                              showCourse: widget.courseId == null,
                              onTap: _open(context, item),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (loading && !loaded)
                    const RidgeLoadingCards()
                  else if (loading)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: RidgeLoader()),
                    ),
                  if (next != null && !loading) ...[
                    const SizedBox(height: 16),
                    RidgeButton(
                      label: 'Load older updates',
                      icon: Icons.expand_more_rounded,
                      variant: RidgeButtonStyle.outline,
                      onPressed: load,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _updateCourseName(String name) {
  final parts = name.split('|');
  if (parts.length > 1 &&
      RegExp(r'^[A-Z]{3}\d{4}[A-Z]?').hasMatch(parts.first.trim())) {
    final title = parts.skip(1).join('|').trim();
    if (title.isNotEmpty) return title;
  }
  return name.trim();
}

String _updateDate(BuildContext context, DateTime local) =>
    '${MaterialLocalizations.of(context).formatMediumDate(local)}, ${local.year}';

class _CourseUpdateRow extends StatelessWidget {
  const _CourseUpdateRow({
    required this.item,
    required this.showCourse,
    this.onTap,
  });

  final AmathubaUpdate item;
  final bool showCourse;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final (label, icon, color) = switch (item) {
      AmathubaUpdate(announcementId: final String _) => (
        'Announcement',
        Icons.campaign_outlined,
        c.atlantic,
      ),
      AmathubaUpdate(gradeId: final String _) => (
        'Mark',
        Icons.grading_outlined,
        c.erica,
      ),
      _ => ('Course activity', Icons.notifications_none_rounded, c.ink2),
    };
    return CourseListRow(
      title: item.message,
      leading: RidgeGlyph(icon, color: color),
      eyebrow: CourseMeta(label),
      details: [
        if (showCourse && item.course.trim().isNotEmpty)
          CourseMeta(_updateCourseName(item.course)),
      ],
      onTap: onTap,
    );
  }
}

class AmathubaAnnouncementPage extends StatelessWidget {
  const AmathubaAnnouncementPage({
    super.key,
    required this.id,
    this.update,
    this.client,
  });

  final String id;
  final AmathubaUpdate? update;
  final AmathubaClient? client;

  AmathubaClient get _api => client ?? AmathubaClient.instance;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final course = _updateCourseName(update?.course ?? '');
    final date = update?.date;
    final local = date == null ? null : uctTime(date);
    return LearningLoad<AmathubaAnnouncement>(
      title: 'Announcement',
      load: () => _api.announcement(id),
      loadInitial: () => _api.announcement(id, preferCached: true),
      padding: coursePagePadding,
      initialLoading: const RidgeLoadingCards(),
      content: (announcement) => [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: SelectionArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (course.isNotEmpty) ...[
                    CourseMeta(course, icon: Icons.school_outlined),
                    const SizedBox(height: 10),
                  ],
                  Semantics(
                    header: true,
                    child: Text(
                      announcement.title,
                      style: RidgeType.display(
                        32,
                        color: c.ink,
                      ).copyWith(height: 1.15),
                    ),
                  ),
                  if (local != null) ...[
                    const SizedBox(height: 12),
                    CourseMeta(
                      '${_updateDate(context, local)} · ${TimeOfDay.fromDateTime(local).format(context)} SAST',
                      icon: Icons.schedule_rounded,
                    ),
                  ],
                  const SizedBox(height: 20),
                  CourseSurface(
                    padding: const EdgeInsets.all(18),
                    child: announcement.body.trim().isEmpty
                        ? const CourseMeta('No announcement text was provided.')
                        : _announcementHtml(context, announcement.body),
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

Widget _announcementHtml(BuildContext context, String body) =>
    nativeLearningHtml(
      context,
      body,
      textStyle: TextStyle(color: context.rc.ink, fontSize: 16, height: 1.6),
      onErrorBuilder: (context, element, _) {
        if (element.localName != 'img') return null;
        final alt = element.attributes['alt']?.trim() ?? '';
        final label = alt.isEmpty
            ? 'Image unavailable'
            : 'Image unavailable · $alt';
        final source = Uri.tryParse(element.attributes['src']?.trim() ?? '');
        final url = source == null || source.toString().isEmpty
            ? null
            : learningOrigin.resolveUri(source);
        if (url == null ||
            url.scheme != 'https' ||
            !url.hasAuthority ||
            url.host.isEmpty ||
            url.userInfo.isNotEmpty) {
          return CourseMeta(label, maxLines: 2);
        }
        return Tooltip(
          message: label,
          child: TextButton(
            onPressed: () => openLink(context, url.toString()),
            child: const Text(
              'Open image in browser',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      },
    );
