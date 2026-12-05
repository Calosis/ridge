import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../core/campus_clock.dart';
import '../../../data/portal/student_models.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_navigation.dart';
import '../../../ui/ridge_select.dart';
import '../course_labels.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import '../learning_web_button.dart';
import 'amathuba_assignment_page.dart';

class AmathubaAssignmentsPane extends StatelessWidget {
  const AmathubaAssignmentsPane({
    super.key,
    required this.orgUnitId,
    this.client,
    this.padding = coursePagePadding,
  });

  final String orgUnitId;
  final AmathubaClient? client;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final api = client ?? AmathubaClient.instance;
    return LearningLoad<List<AmathubaAssignment>>(
      title: 'Assignments',
      embedded: true,
      load: () => api.assignments(orgUnitId),
      loadInitial: () => api.assignments(orgUnitId, preferCached: true),
      errorAction: LearningWebButton(orgUnitId: orgUnitId, tool: 'Assignments'),
      padding: padding,
      content: (items) => [
        _AssignmentBrowser(orgUnitId: orgUnitId, client: api, items: items),
      ],
    );
  }
}

enum _ReceiptStatus { checking, submitted, completed, noReceipt, unavailable }

enum _ReceiptFilter { any, submitted, noReceipt }

class _AssignmentBrowser extends StatefulWidget {
  const _AssignmentBrowser({
    required this.orgUnitId,
    required this.client,
    required this.items,
  });

  final String orgUnitId;
  final AmathubaClient client;
  final List<AmathubaAssignment> items;

  @override
  State<_AssignmentBrowser> createState() => _AssignmentBrowserState();
}

class _AssignmentBrowserState extends State<_AssignmentBrowser> {
  final _statuses = <String, _ReceiptStatus>{};
  int _revision = 0;
  String query = '';
  bool dueSoonOnly = false;
  _ReceiptFilter filter = _ReceiptFilter.any;

  @override
  void initState() {
    super.initState();
    unawaited(_loadStatuses());
  }

  @override
  void didUpdateWidget(covariant _AssignmentBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items != widget.items ||
        oldWidget.orgUnitId != widget.orgUnitId ||
        oldWidget.client != widget.client) {
      unawaited(_loadStatuses());
    }
  }

  Future<void> _loadStatuses() async {
    final revision = ++_revision;
    _statuses.clear();
    final now = DateTime.now();
    final items = widget.items.toList()
      ..sort((a, b) => _compareDeadlines(a, b, now));
    final next = items.iterator;
    await Future.wait(
      List.generate(4, (_) async {
        while (mounted && revision == _revision && next.moveNext()) {
          await _loadStatus(next.current.id, revision);
        }
      }),
    );
  }

  Future<void> _loadStatus(String id, int revision) async {
    _ReceiptStatus status;
    try {
      final records = await widget.client.assignmentRecords(
        widget.orgUnitId,
        id,
      );
      status = records.any((record) => record.submitted)
          ? _ReceiptStatus.submitted
          : records.any((record) => record.completed != null)
          ? _ReceiptStatus.completed
          : _ReceiptStatus.noReceipt;
    } catch (_) {
      status = _ReceiptStatus.unavailable;
    }
    if (mounted && revision == _revision) {
      setState(() => _statuses[id] = status);
    }
  }

  bool _matchesReceipt(AmathubaAssignment assignment) => switch (filter) {
    _ReceiptFilter.any => true,
    _ReceiptFilter.submitted =>
      _statuses[assignment.id] == _ReceiptStatus.submitted,
    _ReceiptFilter.noReceipt => {
      _ReceiptStatus.noReceipt,
      _ReceiptStatus.completed,
    }.contains(_statuses[assignment.id]),
  };

  @override
  Widget build(BuildContext context) {
    // ClockScope exposes SAST wall time represented as UTC.
    final now = ClockScope.now(context).subtract(const Duration(hours: 2));
    final week = now.add(const Duration(days: 7));
    bool dueSoon(AmathubaAssignment item) =>
        item.due != null &&
        !item.due!.isBefore(now) &&
        item.due!.isBefore(week);
    final dates = widget.items
        .where(
          (item) =>
              (!dueSoonOnly || dueSoon(item)) &&
              learningMatches(query, [item.name]),
        )
        .toList();
    final visible = dates.where(_matchesReceipt).toList()
      ..sort((a, b) => _compareDeadlines(a, b, now));
    final sections = <String, List<AmathubaAssignment>>{};
    for (final item in visible) {
      final group = item.due == null
          ? 'No due date'
          : item.due!.isBefore(now)
          ? 'Past deadlines'
          : 'Upcoming deadlines';
      sections.putIfAbsent(group, () => []).add(item);
    }
    final checking = dates
        .where((item) => !_statuses.containsKey(item.id))
        .length;
    final unavailable = dates
        .where((item) => _statuses[item.id] == _ReceiptStatus.unavailable)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CourseToolHeading(
          'Assignments',
          searchHint: 'Search assignments',
          query: query,
          onSearch: widget.items.isEmpty
              ? null
              : (value) => setState(() => query = value),
        ),
        if (widget.items.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RidgeSelect<_ReceiptFilter>(
                label: 'Submission status',
                compact: true,
                value: filter,
                options: const [
                  RidgeOption(_ReceiptFilter.any, 'All statuses'),
                  RidgeOption(_ReceiptFilter.submitted, 'Submitted'),
                  RidgeOption(_ReceiptFilter.noReceipt, 'No receipt'),
                ],
                onChanged: (value) => setState(() => filter = value),
              ),
              RidgeChip(
                'Next 7 days',
                selected: dueSoonOnly,
                onSelected: () => setState(() => dueSoonOnly = !dueSoonOnly),
              ),
            ],
          ),
        ],
        if (filter != _ReceiptFilter.any && (checking > 0 || unavailable > 0))
          CourseNotice(
            [
              if (checking > 0)
                'Checking ${checking == 1 ? 'one submission status' : '$checking submission statuses'}…',
              if (unavailable > 0)
                '${unavailable == 1 ? 'One assignment has' : '$unavailable assignments have'} an unavailable status. Choose All statuses to see ${unavailable == 1 ? 'it' : 'them'}.',
            ].join(' '),
          ),
        if (visible.isEmpty)
          CourseEmpty(
            widget.items.isEmpty
                ? 'No assignments'
                : filter != _ReceiptFilter.any && checking > 0
                ? 'Checking submissions'
                : 'No matching assignments',
            widget.items.isEmpty
                ? 'Assignments will appear here when they’re available in Amathuba.'
                : filter != _ReceiptFilter.any && checking > 0
                ? 'Results will appear as submission statuses load.'
                : 'Try another search or change your filters.',
            icon: Icons.assignment_outlined,
          ),
        for (final section in sections.entries) ...[
          CourseSection(section.key, count: section.value.length),
          const Divider(),
          for (final assignment in section.value)
            _assignmentRow(
              context,
              assignment,
              highlightDate: dueSoon(assignment),
            ),
        ],
        LearningWebButton(orgUnitId: widget.orgUnitId, tool: 'Assignments'),
      ],
    );
  }

  Widget _assignmentRow(
    BuildContext context,
    AmathubaAssignment assignment, {
    required bool highlightDate,
  }) {
    final status = _statuses[assignment.id] ?? _ReceiptStatus.checking;
    final (label, icon) = switch (status) {
      _ReceiptStatus.checking => ('Checking submission…', Icons.more_horiz),
      _ReceiptStatus.submitted => ('Submitted', Icons.task_alt),
      _ReceiptStatus.completed => (
        'Completed · No submission recorded',
        Icons.check,
      ),
      _ReceiptStatus.noReceipt => (
        'No submission recorded',
        Icons.description_outlined,
      ),
      _ReceiptStatus.unavailable => (
        'Submission status unavailable',
        Icons.info_outline,
      ),
    };
    final revision = _revision;
    final due = assignment.due;
    final local = due == null ? null : uctTime(due);
    final showCalendar =
        local != null && MediaQuery.textScalerOf(context).scale(14) <= 20;
    Future<void> openAssignment() async {
      await ridgePush(
        context,
        AmathubaAssignmentPage(
          orgUnitId: widget.orgUnitId,
          assignment: assignment,
          client: widget.client,
        ),
      );
      if (mounted && revision == _revision) {
        await _loadStatus(assignment.id, revision);
      }
    }

    final work = CourseListRow(
      title: assignment.name,
      details: [
        if (local != null)
          CourseMeta(
            showCalendar
                ? _deadlineTime(context, local)
                : learningDateLabel(context, due, ''),
            icon: showCalendar ? Icons.schedule_outlined : Icons.event_outlined,
            color: highlightDate ? context.rc.ink : null,
          ),
        CourseMeta(
          label,
          icon: icon,
          color: status == _ReceiptStatus.submitted ? context.rc.fynbos : null,
        ),
      ],
      trailing: Icon(Icons.chevron_right, size: 18, color: context.rc.ink2),
    );
    final colors = context.rc;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showCalendar) ...[
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _DeadlineDate(local, upcoming: highlightDate),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(child: work),
      ],
    );
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: openAssignment,
        child: Column(
          children: [
            if (showCalendar)
              Stack(
                children: [
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: 57,
                    child: ColoredBox(
                      color: colors.line,
                      child: const SizedBox(width: 1),
                    ),
                  ),
                  Positioned(
                    top: 20,
                    left: 54,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: highlightDate ? colors.atlantic : colors.ink3,
                      ),
                      child: const SizedBox.square(dimension: 7),
                    ),
                  ),
                  row,
                ],
              )
            else
              row,
            Divider(indent: showCalendar ? 64 : 0),
          ],
        ),
      ),
    );
  }
}

class _DeadlineDate extends StatelessWidget {
  const _DeadlineDate(this.date, {required this.upcoming});

  final DateTime date;
  final bool upcoming;

  @override
  Widget build(BuildContext context) {
    final colors = context.rc;
    final ink = upcoming ? colors.primary : colors.ink2;
    return Semantics(
      label: MaterialLocalizations.of(context).formatFullDate(date),
      excludeSemantics: true,
      child: SizedBox(
        width: 52,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${date.day}', style: RidgeType.display(27, color: ink)),
            const SizedBox(height: 3),
            Text(
              campusMonths[date.month - 1].substring(0, 3),
              style: RidgeType.mono(size: 11, color: ink),
            ),
          ],
        ),
      ),
    );
  }
}

String _deadlineTime(BuildContext context, DateTime date) {
  final now = ClockScope.now(context);
  final day = campusDays[date.weekday - 1].substring(0, 3);
  final time = TimeOfDay.fromDateTime(date).format(context);
  return '${date.year == now.year ? day : '$day, ${date.year}'} · $time SAST';
}

int _compareDeadlines(
  AmathubaAssignment a,
  AmathubaAssignment b,
  DateTime now,
) {
  final first = a.due, second = b.due;
  if (first == null && second == null) return a.name.compareTo(b.name);
  if (first == null) return 1;
  if (second == null) return -1;

  final past = first.isBefore(now);
  if (past != second.isBefore(now)) return past ? 1 : -1;

  return past ? second.compareTo(first) : first.compareTo(second);
}
