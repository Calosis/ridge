import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../core/home_widgets/coursework_feed.dart';
import '../../data/personal/personal_calendar.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../amathuba/open_activity.dart';
import 'personal_notice.dart';
import 'personal_sheets.dart';
import 'personal_words.dart';
import 'quick_task.dart';
import 'task_groups.dart';
import 'task_row.dart';

/// What the student wants to get done, in the order it is due, with the
/// coursework Amathuba lists in between. Only the student's own can be ticked.
class TasksPage extends StatefulWidget {
  const TasksPage({super.key, required this.store});

  final CampusStore store;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  /// Ticked just now. They stay a moment, so the tick is seen and a slip of
  /// the finger can be put right in place.
  final Set<String> _settling = {};
  final List<Timer> _timers = [];
  bool _showDone = false;

  /// Keeps what is being typed when the screen turns.
  final _quick = GlobalKey();

  PersonalCalendar get _calendar => widget.store.personal;

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    super.dispose();
  }

  Future<void> _setDone(PersonalTask task, bool done) async {
    if (done) setState(() => _settling.add(task.id));
    HapticFeedback.lightImpact();
    try {
      final change = await _calendar.setTaskDone(task.id, done);
      if (!mounted) return;
      if (!done) {
        setState(() => _settling.remove(task.id));
        return;
      }
      _timers.add(
        Timer(const Duration(milliseconds: 1100), () {
          if (mounted) setState(() => _settling.remove(task.id));
        }),
      );
      showRidgeToast(
        context,
        '${task.title} is done',
        action: 'Undo',
        onAction: () => undoPersonalChange(context, change),
      );
    } on PersonalSaveException catch (error) {
      if (!mounted) return;
      setState(() => _settling.remove(task.id));
      showRidgeToast(context, error.message);
    }
  }

  Widget _task(PersonalTask task, DateTime now) => TaskRow(
    key: ValueKey(task.id),
    task: task,
    now: now,
    onDone: (done) => _setDone(task, done),
    onOpen: () => editPersonalTask(context, widget.store, task),
  );

  Widget _line(TaskItem item, DateTime now) => switch (item.work) {
    final work? => CourseworkRow(
      key: ValueKey(work.id),
      work: work,
      onOpen: () => openActivity(context, work),
    ),
    null => _task(item.task!, now),
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_calendar, CourseworkFeed.instance]),
    builder: (context, _) {
      final now = ClockScope.now(context);
      final feed = CourseworkFeed.instance;
      final diary = TaskDiary(
        now,
        tasks: _calendar.tasks,
        work: feed.items ?? const [],
        settling: _settling,
      );
      final open = _calendar.tasks.where((task) => !task.isDone).length;
      final done =
          _calendar.tasks
              .where((task) => task.isDone && !_settling.contains(task.id))
              .toList()
            ..sort((a, b) => b.done!.compareTo(a.done!));
      final dated = [
        if (diary.late.isNotEmpty)
          DiaryDay(
            key: const ValueKey('late'),
            first: true,
            label: 'Overdue',
            margin: Padding(
              padding: const EdgeInsets.only(top: 1),
              // One word, a hair wider than the margin.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'Overdue',
                  style: context.type.label.copyWith(color: context.rc.amber),
                ),
              ),
            ),
            children: [for (final item in diary.late) _line(item, now)],
          ),
        for (final (index, MapEntry(key: day, value: items))
            in diary.days.entries.indexed)
          DiaryDay(
            key: ValueKey(day),
            first: index == 0 && diary.late.isEmpty,
            label: DiaryDate.labelOf(day, now),
            margin: DiaryDate(day, now: now),
            children: [for (final item in items) _line(item, now)],
          ),
      ];
      final work = _coursework(feed, now);
      final listed = [
        if (dated.isNotEmpty) _sheet(dated),
        if (work != null)
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.m),
            child: Text(work, style: context.type.meta),
          ),
      ];
      final add = QuickTask(key: _quick, store: widget.store);
      // What has a date and what has none stand side by side given the room.
      final beside = context.window.expanded;
      final other = [
        if (diary.undated.isNotEmpty) ...[
          RidgeSection('Any time', first: !beside && dated.isEmpty),
          _sheet([for (final item in diary.undated) _line(item, now)]),
        ],
        if (done.isNotEmpty) ..._done(done, now),
      ];
      final empty = !diary.isEmpty
          ? null
          : done.isEmpty
          ? const RidgeEmpty(
              title: 'Nothing to do yet',
              message: 'Write down a reading, an email to send or a form to hand in.',
            )
          : const RidgeEmpty(
              title: 'All done',
              message: 'There is nothing left on your list.',
              compact: true,
            );
      return RidgePage(
        title: 'Tasks',
        subtitle: open == 0 ? null : '$open to do',
        maxWidth: beside ? RidgeSpace.maxWide : RidgeSpace.maxContent,
        bottomBar: beside ? null : RidgeActionBar(child: add),
        children: [
          PersonalNotice(
            widget.store,
            padding: const EdgeInsets.only(bottom: RidgeSpace.l),
          ),
          // The offer to bring things along stays here after a "not now".
          if (!_calendar.offersVisitorItems && _calendar.fromVisitor != null)
            Padding(
              padding: const EdgeInsets.only(bottom: RidgeSpace.l),
              child: VisitorItems(store: widget.store),
            ),
          if (beside)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: _column([?empty, ...listed])),
                const SizedBox(width: RidgeSpace.xxl),
                Expanded(
                  flex: 2,
                  child: _column([
                    add,
                    ...other,
                    const SizedBox(height: RidgeSpace.xl),
                    _kept(),
                  ]),
                ),
              ],
            )
          else ...[
            ?empty,
            ...listed,
            ...other,
            const SizedBox(height: RidgeSpace.xl),
            _kept(),
          ],
        ],
      );
    },
  );

  Widget _column(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );

  List<Widget> _done(List<PersonalTask> done, DateTime now) => [
    RidgeSection(
      'Done',
      action: _showDone ? 'Hide' : 'Show ${done.length}',
      onAction: () => setState(() => _showDone = !_showDone),
    ),
    RidgeResize(
      child: !_showDone
          ? const SizedBox(width: double.infinity)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sheet([for (final task in done) _task(task, now)]),
                const SizedBox(height: RidgeSpace.s),
                RidgeButton(
                  label: 'Delete all that are done',
                  variant: RidgeButtonStyle.quiet,
                  small: true,
                  onPressed: () => deletePersonal(
                    context,
                    () => _calendar.removeTasks([
                      for (final task in done) task.id,
                    ]),
                  ),
                ),
              ],
            ),
    ),
  ];

  /// One surface for lines that belong together.
  Widget _sheet(List<Widget> lines) => RidgeCard(
    padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
    child: _column(lines),
  );

  /// Where the coursework in the list is from, in a line.
  String? _coursework(CourseworkFeed feed, DateTime now) {
    if (feed.items == null) {
      return widget.store.studentPortal.authenticated
          ? 'Open Amathuba once to see your coursework here'
          : null;
    }
    final checked = feed.synced == null
        ? null
        : campusDay(uctTime(feed.synced!));
    return [
      'Coursework from Amathuba, a week ahead',
      if (checked != null && checked != campusDay(now))
        'updated ${dayInSentence(checked, now)}',
    ].join(', ');
  }

  /// What can be lost is said at once, the rest when somebody asks.
  Widget _kept() => RidgeFolds([
    RidgeFold(
      title: 'Only on this phone',
      summary: 'If you lose it, your tasks are gone too',
      icon: PhosphorIconsRegular.deviceMobile,
      child: Text(
        _calendar.isVisitor
            ? 'The same goes for what you add to your calendar. If you sign '
                  'in later, you can bring everything along.'
            : 'The same goes for what you add to your calendar. Signing out '
                  'hides everything until you sign in again.',
        style: context.type.body,
      ),
    ),
  ]);
}
