import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../core/campus_clock.dart';
import '../../../data/amathuba/assignment_deadline.dart';
import '../../../data/portal/student_models.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';
import '../learning_blank.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import '../learning_web_button.dart';
import 'activity_parts.dart';
import 'amathuba_assignment_page.dart';

/// What is still to hand in, most urgent first. Handed-in work settles at the
/// end of the list.
class AmathubaAssignmentsPane extends StatelessWidget {
  const AmathubaAssignmentsPane({
    super.key,
    required this.orgUnitId,
    this.client,
    this.courseSeed,
    this.padding = coursePagePadding,
    this.above,
  });

  final OrgUnit orgUnitId;
  final AmathubaClient? client;

  /// Chooses the pigment and ridge of the pages opened from here.
  final String? courseSeed;
  final EdgeInsetsGeometry padding;

  /// What else is new in the course, before the work.
  final Widget? above;

  @override
  Widget build(BuildContext context) {
    final api = client ?? AmathubaClient.instance;
    return LearningLoad<List<AmathubaAssignment>>(
      title: 'Assignments',
      embedded: true,
      load: () => api.assignments(orgUnitId),
      loadInitial: () => api.assignments(orgUnitId, preferCached: true),
      initialLoading: const _AssignmentsLoading(),
      above: above,
      errorAction: LearningWebButton.row(
        orgUnitId: orgUnitId,
        tool: 'Assignments',
        bare: true,
      ),
      padding: padding,
      content: (items) => [
        _AssignmentBrowser(
          orgUnitId: orgUnitId,
          client: api,
          courseSeed: courseSeed,
          items: items,
        ),
      ],
    );
  }
}

enum _Filter { all, notSubmitted, week, submitted }

class _AssignmentBrowser extends StatefulWidget {
  const _AssignmentBrowser({
    required this.orgUnitId,
    required this.client,
    required this.courseSeed,
    required this.items,
  });

  final OrgUnit orgUnitId;
  final AmathubaClient client;
  final String? courseSeed;
  final List<AmathubaAssignment> items;

  @override
  State<_AssignmentBrowser> createState() => _AssignmentBrowserState();
}

class _AssignmentBrowserState extends State<_AssignmentBrowser> {
  /// What each row says. Updated as checks arrive.
  final _receipts = <String, AssignmentReceipt>{};

  /// What the sections are built from. Updated once per round of checks, so
  /// rows do not shuffle one by one while a student is reading them.
  var _grouping = <String, AssignmentReceipt>{};

  int _revision = 0;
  int? _session;
  bool _checking = true;
  String query = '';
  _Filter filter = _Filter.all;
  final _expanded = <AssignmentStage>{};

  @override
  void initState() {
    super.initState();
    unawaited(_loadReceipts());
  }

  @override
  void didUpdateWidget(covariant _AssignmentBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    final moved =
        oldWidget.orgUnitId != widget.orgUnitId ||
        oldWidget.client != widget.client;
    if (moved || oldWidget.items != widget.items) {
      unawaited(_loadReceipts(forget: moved));
    }
  }

  Future<void> _loadReceipts({bool forget = false}) async {
    final revision = ++_revision;
    // A refresh keeps the last answers on screen until new ones arrive, but
    // never across courses or accounts.
    if (forget || _session != widget.client.sessionRevision) {
      _receipts.clear();
      _grouping = {};
    }
    _session = widget.client.sessionRevision;
    _checking = true;
    final now = uctTime(DateTime.now());
    final next =
        (widget.items.toList()..sort((a, b) => compareDeadlines(a, b, now)))
            .iterator;
    await Future.wait(
      List.generate(4, (_) async {
        while (mounted && revision == _revision && next.moveNext()) {
          await _loadReceipt(next.current.id, revision);
        }
      }),
    );
    if (mounted && revision == _revision) {
      setState(() {
        _checking = false;
        _grouping = Map.of(_receipts);
      });
    }
  }

  Future<void> _loadReceipt(String id, int revision) async {
    AssignmentReceipt receipt;
    try {
      receipt = AssignmentReceipt.of(
        await widget.client.assignmentRecords(widget.orgUnitId, id),
      );
    } catch (error) {
      receipt = AssignmentReceipt(
        troubleOf(error) == Trouble.notAllowed
            ? ReceiptState.refused
            : ReceiptState.unavailable,
      );
    }
    if (mounted && revision == _revision) {
      setState(() => _receipts[id] = receipt);
    }
  }

  void _open(AmathubaAssignment assignment) => unawaited(
    RidgeListDetail.open(
      context,
      AmathubaAssignmentPage(
        orgUnitId: widget.orgUnitId,
        assignment: assignment,
        client: widget.client,
        courseSeed: widget.courseSeed,
        onStatus: (records) {
          if (!mounted) return;
          setState(() {
            _receipts[assignment.id] = AssignmentReceipt.of(records);
            if (!_checking) _grouping = Map.of(_receipts);
          });
        },
      ),
      id: _id(assignment),
    ),
  );

  static String _id(AmathubaAssignment assignment) =>
      'assignment ${assignment.id}';

  bool _matches(AmathubaAssignment item, DateTime now) {
    final state = _receipts[item.id]?.state;
    return switch (filter) {
          _Filter.all => true,
          _Filter.submitted => state == ReceiptState.submitted,
          _Filter.notSubmitted =>
            state == ReceiptState.none || state == ReceiptState.completed,
          _Filter.week =>
            assignmentStage(item, null, now) == AssignmentStage.soon,
        } &&
        learningMatches(query, [item.name]);
  }

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final selected = RidgeListDetail.selected(context);
    if (widget.items.isEmpty) {
      return LearningBlank(
        title: 'No assignments',
        message: 'They show up here when your lecturer adds them to Amathuba.',
        doors: [
          LearningWebButton.row(
            orgUnitId: widget.orgUnitId,
            tool: 'Assignments',
            bare: true,
          ),
        ],
      );
    }

    final items = widget.items.toList()
      ..sort((a, b) => compareDeadlines(a, b, now));
    final stages = {
      for (final item in items)
        item.id: assignmentStage(item, _grouping[item.id], now),
    };
    final visible = items.where((item) => _matches(item, now)).toList();
    final sections = [
      for (final stage in AssignmentStage.values)
        (stage, [...visible.where((item) => stages[item.id] == stage)]),
    ].where((section) => section.$2.isNotEmpty).toList();
    final browsing = filter == _Filter.all && query.trim().isEmpty;
    final (answer, detail) = _answer(items, stages, now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchableAnswer(
          answer,
          detail: detail,
          searchHint: 'Search assignments',
          query: query,
          onSearch: items.length > 4 || query.isNotEmpty
              ? (value) => setState(() => query = value)
              : null,
        ),
        if (items.length > 4)
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.m),
            child: RidgeChipBar<_Filter>(
              value: filter,
              values: const {
                _Filter.all: 'All',
                _Filter.notSubmitted: 'Not handed in',
                _Filter.week: 'Next 7 days',
                _Filter.submitted: 'Handed in',
              },
              onChanged: (value) => setState(() => filter = value),
            ),
          ),
        _CheckNotice(
          items: items,
          receipts: _receipts,
          now: now,
          filtered:
              filter == _Filter.submitted || filter == _Filter.notSubmitted,
          onRetry: () => unawaited(_loadReceipts()),
        ),
        ActivitySwitch(
          value: (
            filter,
            [for (final s in sections) '${s.$1}${s.$2.length}'].join(),
          ),
          child: visible.isEmpty
              ? _NothingMatches(
                  checking:
                      _checking &&
                      filter != _Filter.all &&
                      filter != _Filter.week,
                )
              : RidgeColumns(
                  flow: true,
                  minWidth: activityColumn,
                  gap: RidgeSpace.xl,
                  runGap: 20,
                  children: [
                    for (final (index, (stage, work)) in sections.indexed)
                      Column(
                        key: ValueKey(stage),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _section(
                          stage,
                          work,
                          now,
                          index == 0,
                          browsing,
                          selected,
                        ),
                      ),
                  ],
                ),
        ),
        LearningWebButton.row(orgUnitId: widget.orgUnitId, tool: 'Assignments'),
      ],
    );
  }

  /// The count is only stated once every open assignment has been checked.
  (String, String?) _answer(
    List<AmathubaAssignment> items,
    Map<String, AssignmentStage> stages,
    DateTime now,
  ) {
    if (_checking && _grouping.isEmpty) {
      return ('Assignments', 'Checking what you have handed in');
    }
    final open = items.where((item) => stages[item.id]!.open).toList();
    if (open.any((item) => !(_receipts[item.id]?.known ?? false))) {
      return ('Assignments', null);
    }
    if (open.isEmpty) return ('Nothing to hand in', null);

    final late = open
        .where((item) => stages[item.id] == AssignmentStage.overdue)
        .length;
    final next = open.where((item) => item.due != null).firstOrNull;
    return (
      '${open.length} to hand in',
      late == 1
          ? 'One is overdue but still open'
          : late > 1
          ? '$late are overdue but still open'
          : next == null
          ? null
          : 'Next: ${inSentence(plainDeadline(next.due!, now))}',
    );
  }

  List<Widget> _section(
    AssignmentStage stage,
    List<AmathubaAssignment> work,
    DateTime now,
    bool first,
    bool browsing,
    Object? selected,
  ) {
    // The nearest deadline is the answer to the page, so it gets the room.
    final urgent =
        first &&
        browsing &&
        (stage == AssignmentStage.overdue || stage == AssignmentStage.soon);
    final rest = urgent ? work.skip(1).toList() : work;
    final folds = browsing && !stage.open && rest.length > 4;
    final open = _expanded.contains(stage);
    final shown = folds && !open ? rest.take(3) : rest;
    return [
      RidgeSection(stage.title, first: true),
      if (urgent)
        _NextDeadline(
          assignment: work.first,
          receipt: _receipts[work.first.id],
          overdue: stage == AssignmentStage.overdue,
          now: now,
          selected: selected == _id(work.first),
          onTap: () => _open(work.first),
        ),
      if (urgent && rest.isNotEmpty) const SizedBox(height: RidgeSpace.m),
      if (rest.isNotEmpty)
        RidgeResize(
          child: RidgeGroup(
            inset: 72,
            children: [
              for (final item in shown)
                _AssignmentRow(
                  key: ValueKey(item.id),
                  assignment: item,
                  receipt: _receipts[item.id],
                  stage: stage,
                  now: now,
                  selected: selected == _id(item),
                  onTap: () => _open(item),
                ),
            ],
          ),
        ),
      if (folds)
        Align(
          alignment: Alignment.centerLeft,
          child: RidgeButton(
            label: open ? 'Show fewer' : 'Show all ${rest.length}',
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: () => setState(
              () => open ? _expanded.remove(stage) : _expanded.add(stage),
            ),
          ),
        ),
    ];
  }
}

class _CheckNotice extends StatelessWidget {
  const _CheckNotice({
    required this.items,
    required this.receipts,
    required this.filtered,
    required this.now,
    required this.onRetry,
  });

  final List<AmathubaAssignment> items;
  final Map<String, AssignmentReceipt> receipts;

  /// A submission filter hides whatever could not be checked.
  final bool filtered;
  final DateTime now;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    ReceiptState? state(AmathubaAssignment item) => receipts[item.id]?.state;
    // Once a deadline has passed there is nothing left to do about it.
    final failed = items
        .where(
          (item) =>
              state(item) == ReceiptState.unavailable &&
              assignmentStage(item, null, now).open,
        )
        .length;
    final hidden = filtered
        ? items
              .where(
                (item) =>
                    state(item) == ReceiptState.unavailable ||
                    state(item) == ReceiptState.refused,
              )
              .length
        : 0;
    final checking = items
        .where((item) => !receipts.containsKey(item.id))
        .length;
    String count(int number) =>
        number == 1 ? 'one assignment' : '$number assignments';
    // A filter leaves out the past ones as well, so they count there.
    final message = failed > 0
        ? filtered
              ? 'Ridge couldn’t check ${count(hidden)}, '
                    'so ${hidden == 1 ? 'it isn’t' : 'they aren’t'} listed here.'
              : 'Ridge couldn’t check ${count(failed)}.'
        : filtered && checking > 0
        ? 'Checking ${checking == 1 ? 'one more submission' : '$checking more submissions'}.'
        : null;
    if (message == null && hidden > 0) {
      return Padding(
        padding: const EdgeInsets.only(bottom: RidgeSpace.m),
        child: Text(
          'Amathuba doesn’t say what was handed in for ${count(hidden)}, '
          'so ${hidden == 1 ? 'it isn’t' : 'they aren’t'} listed here.',
          style: context.type.meta,
        ),
      );
    }
    return ActivityReveal(
      visible: message != null,
      child: Padding(
        padding: const EdgeInsets.only(bottom: RidgeSpace.m),
        child: RidgeNote(
          message ?? '',
          action: failed > 0 ? 'Try again' : null,
          onAction: onRetry,
        ),
      ),
    );
  }
}

class _NothingMatches extends StatelessWidget {
  const _NothingMatches({required this.checking});

  final bool checking;

  @override
  Widget build(BuildContext context) => LearningBlank(
    icon: checking
        ? PhosphorIconsRegular.hourglass
        : PhosphorIconsRegular.magnifyingGlass,
    title: checking ? 'Checking submissions' : 'No matching assignments',
    message: checking
        ? 'They show up here as Ridge checks them.'
        : 'Try another search or choose All.',
  );
}

(String, IconData, Color?) _receiptLabel(
  BuildContext context,
  AssignmentReceipt? receipt,
  DateTime now,
) {
  final c = context.rc;
  final on = receipt?.date == null
      ? ''
      : ' ${inSentence(plainDeadline(receipt!.date!, now).split(',').first)}';
  return switch (receipt?.state ?? ReceiptState.checking) {
    ReceiptState.checking => (
      'Checking submission',
      PhosphorIconsBold.dotsThree,
      null,
    ),
    ReceiptState.submitted => (
      'Handed in$on',
      PhosphorIconsFill.checkCircle,
      c.fynbos,
    ),
    ReceiptState.completed => (
      'Completed$on. No submission on Amathuba',
      PhosphorIconsBold.check,
      null,
    ),
    ReceiptState.none => (
      'No submission on Amathuba',
      PhosphorIconsBold.circleDashed,
      null,
    ),
    ReceiptState.unavailable => (
      'Ridge couldn’t check your submission',
      PhosphorIconsBold.circleDashed,
      null,
    ),
    ReceiptState.refused => (
      'Only Amathuba shows your submission',
      PhosphorIconsBold.circleDashed,
      null,
    ),
  };
}

/// The nearest deadline: when, what, and a dial that empties over its last
/// week.
class _NextDeadline extends StatelessWidget {
  const _NextDeadline({
    required this.assignment,
    required this.receipt,
    required this.overdue,
    required this.now,
    required this.selected,
    required this.onTap,
  });

  final AmathubaAssignment assignment;
  final AssignmentReceipt? receipt;
  final bool overdue;
  final DateTime now;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final (label, icon, color) = _receiptLabel(context, receipt, now);
    final until = overdue ? assignment.close! : assignment.due!;
    final stacked = stacksDial(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          overdue
              ? 'Closes ${inSentence(plainDeadline(until, now))}'
              : plainDeadline(until, now),
          style: context.type.heading,
        ),
        const SizedBox(height: 5),
        Text(
          assignment.name,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: context.type.lead,
        ),
        const SizedBox(height: RidgeSpace.m),
        if (overdue)
          ActivityFact(
            'Was due ${inSentence(plainDeadline(assignment.due!, now))}',
            icon: PhosphorIconsFill.warning,
            color: c.amber,
          ),
        ActivityFact(label, icon: icon, color: color),
        if (assignment.group)
          const ActivityFact(
            'Group assignment',
            icon: PhosphorIconsBold.usersThree,
          ),
      ],
    );
    final dial = DeadlineDial(
      until: until,
      window: overdue
          ? assignment.close!.difference(assignment.due!)
          : const Duration(days: 7),
      color: overdue ? c.amber : c.sun,
      now: now,
    );
    return Semantics(
      selected: selected ? true : null,
      child: RidgeCard(
        onTap: onTap,
        color: selected ? Color.alphaBlend(c.neutralFill, c.surface) : null,
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: RidgeSpace.m,
                children: [dial, words],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: RidgeSpace.l,
                children: [
                  Expanded(child: words),
                  dial,
                ],
              ),
      ),
    );
  }
}

class _AssignmentRow extends StatelessWidget {
  const _AssignmentRow({
    super.key,
    required this.assignment,
    required this.receipt,
    required this.stage,
    required this.now,
    required this.selected,
    required this.onTap,
  });

  final AmathubaAssignment assignment;
  final AssignmentReceipt? receipt;
  final AssignmentStage stage;
  final DateTime now;
  final bool selected;
  final VoidCallback onTap;

  String? get _timing {
    final due = assignment.due;
    final start = assignment.start;
    final close = assignment.close;
    if (stage == AssignmentStage.done) return null;
    if (start != null && uctTime(start).isAfter(now)) {
      return 'Opens ${inSentence(plainDeadline(start, now))}';
    }
    if (stage == AssignmentStage.overdue || due == null) {
      return close == null
          ? null
          : '${stage == AssignmentStage.past ? 'Closed' : 'Closes'} '
                '${inSentence(plainDeadline(close, now))}';
    }
    if (stage == AssignmentStage.soon) return plainDeadline(due, now);

    final local = uctTime(due);
    return [
      '${campusDays[local.weekday - 1]}, ${hhmm(due)}',
      if (stage == AssignmentStage.later)
        'in ${local.difference(now).inDays} days',
      if (local.year != now.year) '${local.year}',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final settled = stage == AssignmentStage.done;
    final (label, icon, color) = _receiptLabel(context, receipt, now);
    final due = assignment.due;
    final timing = [?_timing, if (assignment.group) 'Group'].join(' · ');
    return SelectableRow(
      selected: selected,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 16, 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 44,
              child: settled
                  ? const _SettledMark()
                  : due == null
                  ? Icon(
                      PhosphorIconsDuotone.calendarBlank,
                      size: 28,
                      color: c.ink3,
                    )
                  : _DayBlock(due, quiet: !stage.open),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    assignment.name,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.lead.copyWith(
                      color: stage.open ? c.ink : c.ink2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (timing.isNotEmpty)
                    Text(
                      timing,
                      style: context.type.meta.copyWith(
                        color: stage == AssignmentStage.soon ? c.ink : c.ink2,
                      ),
                    ),
                  // Open work is not handed in yet: that is why it is listed.
                  // Rows only speak up when there is something else to say.
                  // Nor is there anything to say about past work that Amathuba
                  // says nothing about.
                  if (stage.open
                      ? receipt?.state != ReceiptState.none
                      : receipt?.state != ReceiptState.unavailable &&
                            receipt?.state != ReceiptState.refused)
                    ActivityFact(
                      label,
                      icon: settled ? null : icon,
                      color: color,
                    ),
                ],
              ),
            ),
            if (receipt?.score case final score?) ...[
              const SizedBox(width: RidgeSpace.m),
              _RowMark(score: score, outOf: assignment.denominator),
            ],
            const SizedBox(width: RidgeSpace.s),
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Icon(
                PhosphorIconsRegular.caretRight,
                size: 16,
                color: c.ink3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A date as it looks on a wall calendar.
class _DayBlock extends StatelessWidget {
  const _DayBlock(this.date, {required this.quiet});

  final DateTime date;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final local = uctTime(date);
    return Semantics(
      label: plainDay(date, ClockScope.now(context)),
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          children: [
            Text(
              '${local.day}',
              style: context.type
                  .figure(24)
                  .copyWith(color: quiet ? c.ink3 : c.ink),
            ),
            const SizedBox(height: 1),
            Text(
              campusMonths[local.month - 1].substring(0, 3),
              style: context.type.micro.copyWith(color: quiet ? c.ink3 : null),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettledMark extends StatelessWidget {
  const _SettledMark();

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.rc.washOf(context.rc.fynbos),
      ),
      child: Icon(PhosphorIconsBold.check, size: 15, color: context.rc.fynbos),
    ),
  );
}

class _RowMark extends StatelessWidget {
  const _RowMark({required this.score, required this.outOf});

  final num score;
  final num? outOf;

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        'Mark: ${markText(score)}${outOf == null ? '' : ' out of ${markText(outOf!)}'}',
    excludeSemantics: true,
    child: Text.rich(
      TextSpan(
        text: markText(score),
        style: context.type.figure(18, tabular: true),
        children: [
          if (outOf != null)
            TextSpan(text: ' / ${markText(outOf!)}', style: context.type.meta),
        ],
      ),
    ),
  );
}

class _AssignmentsLoading extends StatelessWidget {
  const _AssignmentsLoading();

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 9),
        const SkeletonBlock(width: 168, height: 26, radius: RidgeRadius.tag),
        const SizedBox(height: 13),
        const SkeletonBlock(width: 210),
        const SizedBox(height: 34),
        const SkeletonBlock(
          width: double.infinity,
          height: 132,
          radius: RidgeRadius.card,
        ),
        const SizedBox(height: 34),
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 26),
            child: Row(
              children: [
                const SizedBox(width: 14),
                const SkeletonBlock(width: 34, height: 38),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FractionallySizedBox(
                        widthFactor: i.isEven ? .85 : .65,
                        child: const SkeletonBlock(height: 14),
                      ),
                      const SizedBox(height: 9),
                      const FractionallySizedBox(
                        widthFactor: .45,
                        child: SkeletonBlock(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
