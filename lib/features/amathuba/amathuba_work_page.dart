import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/learning_api.dart';
import '../../core/campus_clock.dart';
import '../../data/amathuba/assignment_deadline.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart' show SkeletonBlock;
import 'assignments/work_lead.dart';
import 'assignments/work_picture.dart' show WorkSheet;
import 'course_labels.dart';
import 'learning_blank.dart';
import 'learning_content.dart';
import 'learning_course_components.dart';
import 'open_activity.dart';
import 'work_row.dart';

/// "What do I owe?" in full: every activity Amathuba lists, by urgency.
class AmathubaWorkPage extends StatefulWidget {
  const AmathubaWorkPage({
    super.key,
    required this.client,
    this.initialItems,
    this.pendingItems,
    this.initialFilter = AmathubaWorkFilter.toDo,
  });

  final AmathubaClient client;
  final List<AmathubaActivity>? initialItems;
  final Future<List<AmathubaActivity>>? pendingItems;
  final AmathubaWorkFilter initialFilter;

  @override
  State<AmathubaWorkPage> createState() => _WorkState();
}

class _WorkState extends State<AmathubaWorkPage> {
  late List<AmathubaActivity>? items = widget.initialItems;
  late bool showingSnapshot =
      widget.initialItems != null && widget.pendingItems != null;
  late AmathubaWorkFilter filter = widget.initialFilter;
  bool busy = false;
  String? error;

  /// The groups that are shown to their end.
  final _open = <_WorkGroup>{};

  @override
  void initState() {
    super.initState();
    if (items == null || widget.pendingItems != null) {
      refresh(pending: widget.pendingItems);
    }
  }

  Future<void> refresh({Future<List<AmathubaActivity>>? pending}) async {
    if (busy) return;

    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await (pending ?? widget.client.activities());
      if (mounted) {
        setState(() {
          items = result;
          showingSnapshot = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      // Seven days instead of the whole list is worth a note that stays.
      if (items == null || showingSnapshot) {
        setState(() => error = learningError(e));
      } else {
        showLearningTrouble(
          context,
          e,
          onRetry: () {
            if (mounted) refresh();
          },
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final all = items;
    final visible = filterAmathubaWork(
      all ?? [],
      filter,
      // Deadlines are real instants; the campus clock runs two hours ahead.
      now.subtract(const Duration(hours: 2)),
    );
    // What is due next leads, and doesn't stand in the list once more.
    final lead = switch (filter) {
      AmathubaWorkFilter.toDo || AmathubaWorkFilter.dueSoon =>
        (visible
                .where(
                  (item) =>
                      item.due != null && !uctTime(item.due!).isBefore(now),
                )
                .toList()
              ..sort((a, b) => a.due!.compareTo(b.due!)))
            .firstOrNull,
      _ => null,
    };
    final groups = <_WorkGroup, List<AmathubaActivity>>{};
    for (final item in visible) {
      if (identical(item, lead)) continue;
      groups.putIfAbsent(_WorkGroup.of(item, now), () => []).add(item);
    }
    final ordered = [
      for (final group in _WorkGroup.values)
        if (groups[group] case final items?) (group, group.sort(items)),
    ];
    final columns = ordered.length > 1 && fitsTwoColumns(context);
    return RidgePage(
      title: 'Work',
      maxWidth: RidgeSpace.maxWide,
      actions: [
        RidgeRoundButton(
          icon: PhosphorIconsRegular.arrowsClockwise,
          label: 'Refresh work',
          onTap: busy ? null : refresh,
        ),
      ],
      pinned: RidgeChipBar<AmathubaWorkFilter>(
        value: filter,
        values: const {
          AmathubaWorkFilter.toDo: 'To do',
          AmathubaWorkFilter.dueSoon: 'Next 7 days',
          AmathubaWorkFilter.overdue: 'Overdue',
          AmathubaWorkFilter.completed: 'Completed',
        },
        onChanged: (value) => setState(() => filter = value),
      ),
      onRefresh: refresh,
      refreshing: busy && all != null,
      refreshLabel: showingSnapshot
          ? 'Loading the full list'
          : 'Refreshing work',
      children: [
        if (error case final message?)
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.l),
            child: ReadableWidth(
              child: all == null
                  ? LearningBlank.failed(
                      message,
                      title: 'Couldn’t load your work',
                      onRetry: busy ? null : refresh,
                    )
                  : RidgeNote(
                      message,
                      title: 'Only the next 7 days are shown',
                      action: 'Try again',
                      onAction: busy ? null : refresh,
                    ),
            ),
          ),
        // Seven days without work say nothing about the whole list.
        if (busy && (all == null || showingSnapshot && visible.isEmpty))
          const RidgeWaiting(
            child: ReadableWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: RidgeSpace.xl,
                children: [
                  SkeletonBlock(
                    width: double.infinity,
                    height: 300,
                    radius: RidgeRadius.card,
                  ),
                  RowsSkeleton(count: 3),
                ],
              ),
            ),
          ),
        if (all != null && visible.isEmpty && !showingSnapshot)
          ReadableWidth(
            child: WorkClear(
              title: switch (filter) {
                AmathubaWorkFilter.toDo => 'Nothing left to do',
                AmathubaWorkFilter.dueSoon => 'Nothing due in the next 7 days',
                AmathubaWorkFilter.overdue => 'Nothing overdue',
                AmathubaWorkFilter.completed => 'Nothing completed yet',
              },
              message: 'Ridge shows the last 14 days and the next 28.',
            ),
          ),
        if (columns)
          RidgeColumns(
            flow: true,
            maxColumns: 2,
            gap: RidgeSpace.xl,
            runGap: 0,
            children: [
              if (lead != null) _lead(context, now, lead),
              for (final (index, (group, items)) in ordered.indexed)
                _group(
                  context,
                  now,
                  group,
                  items,
                  first: index < (lead == null ? 2 : 1),
                ),
            ],
          )
        else ...[
          if (lead != null)
            ReadableWidth(
              key: const ValueKey('lead'),
              child: _lead(context, now, lead),
            ),
          for (final (index, (group, items)) in ordered.indexed)
            ReadableWidth(
              key: ValueKey(group),
              child: _group(
                context,
                now,
                group,
                items,
                first: index == 0 && lead == null,
              ),
            ),
        ],
        if (visible.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.l),
            child: ReadableWidth(
              child: Text(
                [
                  if (showingSnapshot)
                    'Loading the rest.'
                  else
                    'Ridge shows the last 14 days and the next 28.',
                  if (visible.any((item) => item.completed))
                    '“Completed” doesn’t always mean handed in.',
                ].join(' '),
                style: context.type.meta,
              ),
            ),
          ),
      ],
    );
  }

  VoidCallback? _opens(BuildContext context, AmathubaActivity item) =>
      activityPage(item) == null ? null : () => openActivity(context, item);

  Widget _lead(BuildContext context, DateTime now, AmathubaActivity item) {
    final label = courseLabel(item.course);
    return WorkLead(
      key: ValueKey(item.id),
      course: WorkRow.seedOf(item),
      sheet: WorkSheet.open,
      until: item.due!,
      now: now,
      title: item.title,
      when: 'Due ${inSentence(plainDeadline(item.due!, now))}',
      place: [
        label.code,
        label.title,
      ].where((part) => part.isNotEmpty).join(' · '),
      onTap: _opens(context, item),
    );
  }

  /// So many are shown of what is over, before "Show all".
  static const _few = 3;

  Widget _group(
    BuildContext context,
    DateTime now,
    _WorkGroup group,
    List<AmathubaActivity> items, {
    required bool first,
  }) {
    // What is overdue is listed, but what is still to come has the room.
    final folds =
        group == _WorkGroup.overdue &&
        filter == AmathubaWorkFilter.toDo &&
        items.length > _few + 1;
    final open = _open.contains(group);
    final shown = folds && !open ? items.take(_few).toList() : items;
    return Column(
      key: ValueKey(group),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeSection(group.title, first: first),
        RidgeArrival(
          stamp: shown.map((item) => item.id).join(' '),
          child: RidgeGroup(
            inset: workDayInset,
            children: [
              for (final (i, item) in shown.indexed)
                WorkRow(
                  key: ValueKey(item.id),
                  item: item,
                  now: now,
                  dated: i == 0 || !_sameDay(shown[i - 1], item),
                  onTap: _opens(context, item),
                ),
            ],
          ),
        ),
        if (folds)
          Align(
            alignment: Alignment.centerLeft,
            child: RidgeButton(
              label: open ? 'Show fewer' : 'Show all ${items.length}',
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: () =>
                  setState(() => open ? _open.remove(group) : _open.add(group)),
            ),
          ),
      ],
    );
  }

  static bool _sameDay(AmathubaActivity a, AmathubaActivity b) =>
      a.due != null &&
      b.due != null &&
      DateUtils.isSameDay(uctTime(a.due!), uctTime(b.due!));
}

/// The order of the list: what needs the student first.
enum _WorkGroup {
  overdue('Overdue'),
  today('Today'),
  week('Next 7 days'),
  later('Later'),
  undated('No due date'),
  completed('Completed');

  const _WorkGroup(this.title);

  static _WorkGroup of(AmathubaActivity item, DateTime now) {
    if (item.completed) return completed;
    if (item.due == null) return undated;
    final due = uctTime(item.due!);
    if (due.isBefore(now)) return overdue;
    if (DateUtils.isSameDay(due, now)) return today;
    return due.isBefore(now.add(const Duration(days: 7))) ? week : later;
  }

  final String title;

  /// The nearest deadline first; for what has passed, the latest.
  List<AmathubaActivity> sort(List<AmathubaActivity> items) =>
      items..sort((a, b) {
        final first = a.due, second = b.due;
        if (first == null || second == null) {
          return first == second
              ? a.title.compareTo(b.title)
              : first == null
              ? 1
              : -1;
        }
        return this == overdue || this == completed
            ? second.compareTo(first)
            : first.compareTo(second);
      });
}
