import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../data/study/focus_timer.dart';
import '../../../data/study/study_exam.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../personal/suggest_sheet.dart';
import '../study_controls.dart';
import 'focus_running.dart';
import 'focus_week.dart';

/// Courses the student is likely to study for: those with an exam ahead, with
/// a mark plan or with study time, in that order.
List<String> studyCourses(CampusStore store) => {
  for (final exam in examsAhead(
    published: store.studentPortal.examEvents,
    personal: store.personal,
    now: store.study.focus.now,
  ))
    exam.course,
  for (final plan in store.study.marks.plans) plan.code,
  for (final week in store.study.focus.log.weeks.take(4))
    for (final total in store.study.focus.log.week(week)) total.course,
}.where((code) => code.isNotEmpty).take(6).toList();

/// The focus timer: choose, run, done.
class FocusPage extends StatefulWidget {
  const FocusPage({
    super.key,
    required this.store,
    this.courseCode,
    this.minutes,
  });

  final CampusStore store;
  final String? courseCode;
  final int? minutes;

  @override
  State<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends State<FocusPage> {
  late final FocusTimer timer = widget.store.study.focus;
  late String course = widget.courseCode ?? '';
  late int minutes = (widget.minutes ?? 50).clamp(5, 180);
  int rounds = 1;
  int rest = 10;
  bool refused = false;

  @override
  void initState() {
    super.initState();
    timer.refresh();
    widget.store.study.marks.open();
  }

  Future<void> _start() => timer.start(
    FocusSession(
      course: course,
      focus: Duration(minutes: minutes),
      rest: Duration(minutes: rounds > 1 ? rest : 0),
      rounds: rounds,
      startedAt: timer.now,
    ),
  );

  Future<void> _again(FocusSession last) => timer.start(
    FocusSession(
      course: last.course,
      title: last.title,
      focus: last.focus,
      rest: last.rest,
      rounds: last.rounds,
      startedAt: timer.now,
    ),
  );

  void _stopped(Duration studied) {
    showRidgeToast(
      context,
      studied < const Duration(minutes: 1)
          ? 'Ended'
          : '${studyTime(studied)} of study time saved',
    );
  }

  Future<void> _alerts(bool wanted) async {
    final allowed = await timer.setAlerts(wanted);
    if (mounted) setState(() => refused = wanted && !allowed);
  }

  Future<void> _other() async {
    final choice = await chooseCourse(
      context,
      widget.store,
      current: course,
      day: ClockScope.now(context),
    );
    if (choice != null && mounted) setState(() => course = choice.name);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([timer, widget.store.study.marks]),
    builder: (context, _) {
      final busy = timer.current != null || timer.finished != null;
      return AnimatedSwitcher(
        duration: context.reduceMotion ? Duration.zero : RidgeMotion.emphasized,
        switchInCurve: RidgeMotion.curve,
        child: busy
            ? FocusRunning(
                key: const ValueKey('running'),
                timer: timer,
                onStopped: _stopped,
                onAgain: _again,
              )
            : KeyedSubtree(
                key: const ValueKey('setup'),
                child: _setup(context),
              ),
      );
    },
  );

  Widget _setup(BuildContext context) {
    final monday = FocusLog.weekOf(timer.now), log = timer.log;
    final week = log.week(monday);
    final known = studyCourses(widget.store);
    final whole = Duration(minutes: minutes * rounds + (rounds - 1) * rest);

    final choose = <Widget>[
      Wrap(
        spacing: RidgeSpace.s,
        runSpacing: RidgeSpace.s,
        children: [
          for (final code in {...known, if (course.isNotEmpty) course})
            RidgeChip(
              code,
              selected: code == course,
              onSelected: () =>
                  setState(() => course = code == course ? '' : code),
            ),
          RidgeChip(
            known.isEmpty && course.isEmpty ? 'Choose a course' : 'Another',
            icon: PhosphorIconsRegular.magnifyingGlass,
            selected: false,
            onSelected: _other,
          ),
        ],
      ),
      const SizedBox(height: RidgeSpace.l),
      RidgeCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: RidgeSpace.l,
          children: [
            _Length(
              minutes: minutes,
              onChanged: (value) => setState(() => minutes = value),
            ),
            const Divider(),
            StudyStepper(
              label: 'Rounds',
              value: rounds,
              least: 1,
              most: 6,
              text: rounds == 1 ? 'One round' : '$rounds rounds',
              note: rounds == 1
                  ? 'Add rounds to get breaks in between'
                  : '${studyTime(whole)} with breaks',
              onChanged: (value) => setState(() => rounds = value),
            ),
            if (rounds > 1)
              RidgeSegment<int>(
                value: rest,
                values: const {5: '5 min break', 10: '10 min', 15: '15 min'},
                onChanged: (value) => setState(() => rest = value),
              ),
          ],
        ),
      ),
      if (timer.alerts.available) ...[
        const SizedBox(height: RidgeSpace.m),
        RidgeGroup(
          children: [
            RidgeSwitchRow(
              title: 'Notify me',
              subtitle: 'It can be a few minutes late',
              icon: PhosphorIconsRegular.bell,
              value: timer.wantsAlerts,
              onChanged: _alerts,
            ),
          ],
        ),
        if (refused) ...[
          const SizedBox(height: RidgeSpace.m),
          const RidgeNote(
            'Notifications are off for Ridge. Turn them on in your phone’s '
            'settings, then try again.',
            tone: RidgeTone.caution,
          ),
        ],
      ],
    ];
    final history = <Widget>[
      if (!log.isEmpty) ...[
        RidgeSection(
          'This week',
          first: StudySplit.wide(context),
          action: log.weeks.any((week) => week != monday)
              ? 'Earlier weeks'
              : null,
          onAction: () => showFocusWeeks(context, log, monday),
        ),
        RidgeCard(
          child: week.isEmpty
              ? Text('No study time yet', style: context.type.meta)
              : FocusWeek(totals: week),
        ),
      ],
    ];
    final wide = StudySplit.wide(context) && history.isNotEmpty;
    return RidgePage(
      title: 'Focus timer',
      subtitle: 'Keeps running when you leave Ridge',
      paint: context.rc.coursePaint(course),
      seed: 'Focus timer',
      maxWidth: wide ? RidgeSpace.maxWide : RidgeSpace.maxContent,
      bottomBar: RidgeActionBar(
        child: RidgeButton(
          label: 'Start ${studyTime(whole)}',
          expand: true,
          onPressed: _start,
        ),
      ),
      children: [
        const SizedBox(height: RidgeSpace.m),
        StudySplit(start: choose, end: history, flex: (6, 5)),
      ],
    );
  }
}

/// How long one round is, in the size it deserves.
class _Length extends StatelessWidget {
  const _Length({required this.minutes, required this.onChanged});

  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    Widget button(IconData icon, String label, int next) => RidgeRoundButton(
      icon: icon,
      label: label,
      size: 52,
      color: next < 5 || next > 180 ? c.ink3 : c.ink,
      background: c.neutralFill,
      onTap: next < 5 || next > 180 ? null : () => onChanged(next),
    );
    // Whole fives, also from a planned session of 53 minutes.
    final less = (minutes - 1) ~/ 5 * 5, more = (minutes ~/ 5 + 1) * 5;
    return Column(
      children: [
        Row(
          children: [
            button(PhosphorIconsBold.minus, 'Shorter', less),
            Expanded(
              child: Semantics(
                label: '$minutes minutes',
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: RidgeSpace.m),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$minutes',
                            style: context.type.figure(84, tabular: true),
                          ),
                          TextSpan(
                            text: ' min',
                            style: context.type.heading.copyWith(color: c.ink2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            button(PhosphorIconsBold.plus, 'Longer', more),
          ],
        ),
        const SizedBox(height: RidgeSpace.m),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: RidgeSpace.s,
          runSpacing: RidgeSpace.s,
          children: [
            for (final preset in const [25, 50, 90])
              RidgeChip(
                '$preset min',
                selected: preset == minutes,
                onSelected: () => onChanged(preset),
              ),
          ],
        ),
      ],
    );
  }
}
