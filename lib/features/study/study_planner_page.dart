import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart' show StudentSession;
import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/personal/personal_models.dart';
import '../../data/portal/student_models.dart' show hhmm, uctTime;
import '../../data/study/mark_outlook.dart';
import '../../data/study/mark_plan.dart';
import '../../data/study/study_desk.dart';
import '../../data/study/study_planner.dart';
import '../../data/study/uct_marks.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../personal/personal_words.dart';
import 'focus/focus_running.dart';
import 'focus/focus_week.dart';
import 'marks/course_sheet.dart';
import 'marks/need_answer.dart';
import 'plan/exam_sheet.dart';
import 'study_controls.dart';
import 'study_entries.dart';

/// Everything for studying in one place: the exams ahead, the marks needed,
/// and the focus timer.
class StudyPlannerPage extends StatefulWidget {
  const StudyPlannerPage({super.key, required this.store});

  final CampusStore store;

  @override
  State<StudyPlannerPage> createState() => _StudyPlannerPageState();
}

class _StudyPlannerPageState extends State<StudyPlannerPage> {
  late final CampusStore store = widget.store;
  late final StudyDesk study = store.study;
  bool moreExams = false;

  @override
  void initState() {
    super.initState();
    study.marks.open();
    study.focus.refresh();
  }

  Future<void> _addExam() async {
    final exam = await showExamSheet(context, store);
    if (exam != null && mounted) openStudyPlan(context, store, exam);
  }

  Future<void> _addCourse() async {
    final plan = await showCourseSheet(context);
    if (plan == null || !mounted) return;
    study.marks.save(plan);
    openMarkPlan(context, store, plan);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      study.marks,
      study.focus,
      store.personal,
      store.studentPortal,
    ]),
    builder: (context, _) {
      final now = ClockScope.now(context);
      final exams = examsAhead(
        published: store.studentPortal.examEvents,
        personal: store.personal,
        now: campusInstant(now),
      );
      final plans = study.marks.plans, waiting = study.marks.fromVisitor;
      final monday = FocusLog.weekOf(campusInstant(now));
      final week = study.focus.log.week(monday);
      final shown = moreExams ? exams : exams.take(4).toList();
      return RidgePage(
        title: 'Study planner',
        maxWidth: StudySplit.wide(context)
            ? RidgeSpace.maxWide
            : RidgeSpace.maxContent,
        children: [
          StudySplit(
            start: [
              FocusCard(store: store),
              RidgeSection(
                'Exams ahead',
                action: exams.isEmpty ? null : 'Add',
                onAction: exams.isEmpty ? null : _addExam,
              ),
              if (exams.isEmpty)
                _Invite(
                  icon: PhosphorIconsRegular.exam,
                  title: 'Add an exam or test',
                  line: switch (store.studentPortal.session) {
                    StudentSession.active || StudentSession.unconfirmed =>
                      'UCT’s exams show up here when they’re out',
                    StudentSession.visitor ||
                    StudentSession.ended => 'Then plan study time for it',
                  },
                  onTap: _addExam,
                )
              else
                RidgeGroup(
                  inset: 76,
                  children: [
                    for (final exam in shown)
                      _ExamRow(store: store, exam: exam, now: now),
                    if (shown.length < exams.length)
                      RidgeRow(
                        title: '${exams.length - shown.length} more',
                        onTap: () => setState(() => moreExams = true),
                      ),
                  ],
                ),
            ],
            end: [
              RidgeSection(
                'What do I need?',
                first: StudySplit.wide(context),
                action: plans.isEmpty ? null : 'Add a course',
                onAction: _addCourse,
              ),
              if (waiting.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: RidgeSpace.m),
                  child: RidgeNote(
                    waiting.length == 1
                        ? 'You added ${waiting.single.name} before you '
                              'signed in.'
                        : 'You added ${waiting.length} courses before you '
                              'signed in.',
                    action: 'Move to my account',
                    onAction: study.marks.bringFromVisitor,
                  ),
                ),
              if (plans.isEmpty)
                _Invite(
                  icon: PhosphorIconsRegular.mountains,
                  title: 'Add a course',
                  line: 'See the mark you need in the rest',
                  onTap: _addCourse,
                )
              else
                RidgeGroup(
                  inset: 76,
                  children: [
                    for (final plan in plans)
                      _PlanRow(store: store, plan: plan),
                  ],
                ),
              if (week.isNotEmpty) ...[
                RidgeSection(
                  'Studied this week',
                  action: study.focus.log.weeks.length > 1
                      ? 'Earlier weeks'
                      : null,
                  onAction: () =>
                      showFocusWeeks(context, study.focus.log, monday),
                ),
                RidgeCard(child: FocusWeek(totals: week)),
              ],
            ],
          ),
        ],
      );
    },
  );
}

/// An empty section says what it is for, and starts it.
class _Invite extends StatelessWidget {
  const _Invite({
    required this.icon,
    required this.title,
    required this.line,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgeGroup(
    children: [
      RidgeRow(
        icon: icon,
        color: context.rc.link,
        title: title,
        subtitle: line,
        trailing: Icon(
          PhosphorIconsBold.plus,
          size: 18,
          color: context.rc.link,
        ),
        onTap: onTap,
      ),
    ],
  );
}

/// The way into the focus timer, and what it is doing.
class FocusCard extends StatelessWidget {
  const FocusCard({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final timer = store.study.focus, session = timer.current;
    final now = timer.now;
    final ends = session?.endOf(session.part(now));
    final paint = context.rc.coursePaint(session?.course ?? '');
    final title = session == null
        ? 'Focus timer'
        : session.restingAt(now)
        ? 'Break'
        : sessionName(session);
    return RidgeCover(
      paint: paint,
      seed: 'Focus timer',
      onTap: () => openFocusTimer(context, store),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 112),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: RidgeSpace.l,
          children: [
            Row(
              spacing: RidgeSpace.m,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: context.type.heading.copyWith(color: paint.onSolid),
                  ),
                ),
                Icon(
                  session == null || session.paused
                      ? PhosphorIconsFill.playCircle
                      : PhosphorIconsFill.timer,
                  size: 32,
                  color: paint.onSolid,
                ),
              ],
            ),
            if (session == null)
              Wrap(
                spacing: RidgeSpace.s,
                runSpacing: RidgeSpace.s,
                children: [
                  for (final minutes in const [25, 50, 90])
                    _Length(
                      minutes: minutes,
                      paint: paint,
                      onTap: () =>
                          openFocusTimer(context, store, minutes: minutes),
                    ),
                ],
              )
            else
              Text(
                session.paused
                    ? 'Paused, ${minutesLeft(session.left(now))} left'
                    : 'Until ${hhmm(ends!)}',
                style: context.type.body.copyWith(color: paint.onSolid),
              ),
          ],
        ),
      ),
    );
  }
}

/// Opens the timer at this length.
class _Length extends StatelessWidget {
  const _Length({
    required this.minutes,
    required this.paint,
    required this.onTap,
  });

  final int minutes;
  final RidgePaint paint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgePress(
    onTap: onTap,
    label: 'Focus for $minutes minutes',
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: ShapeDecoration(
        color: paint.onSolid.withValues(alpha: context.isNight ? .11 : .16),
        shape: ridgeShape(RidgeRadius.control),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          '$minutes min',
          style: context.type.label.copyWith(color: paint.onSolid),
        ),
      ),
    ),
  );
}

class _ExamRow extends StatelessWidget {
  const _ExamRow({required this.store, required this.exam, required this.now});

  final CampusStore store;
  final StudyExam exam;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final paint = context.rc.coursePaint(exam.seed);
    final days = exam.day.difference(campusDay(now)).inDays;
    final at = uctTime(exam.start);
    // Only what there is. "Plan" says the rest.
    final planned = plannedFor(exam, store.personal.entries).isEmpty
        ? null
        : studyPlanLine(store, exam, now);
    return RidgeRow(
      leading: SizedBox(
        width: 44,
        child: Column(
          children: [
            Text(
              '$days',
              textScaler: TextScaler.noScaling,
              style: RidgeType.figure(24, color: paint.tone),
            ),
            Text(
              days == 1 ? 'day' : 'days',
              textScaler: TextScaler.noScaling,
              style: context.type.micro,
            ),
          ],
        ),
      ),
      title: exam.name,
      subtitle: [
        '${dateWords(exam.day, now)}, ${clockOf(at.hour * 60 + at.minute)}',
        ?planned,
      ].join('\n'),
      subtitleLines: 6,
      trailing: planned != null
          ? null
          : Text(
              'Plan',
              style: context.type.label.copyWith(color: context.rc.link),
            ),
      onTap: () => openStudyPlan(context, store, exam),
    );
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.store, required this.plan});

  final CampusStore store;
  final MarkPlan plan;

  @override
  Widget build(BuildContext context) {
    final paint = context.rc.coursePaint(plan.seed);
    // Marks from Amathuba are only read on the page itself.
    final outlook = MarkOutlook(plan);
    final need = outlook.need(plan.target);
    final figure = !outlook.ready || need is! NeedMark
        ? null
        : '${neededWhole(need.percent)}%';
    return RidgeRow(
      leading: SizedBox(
        width: 44,
        child: figure == null
            ? Icon(PhosphorIconsRegular.percent, size: 24, color: paint.tone)
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  figure,
                  textScaler: TextScaler.noScaling,
                  style: RidgeType.figure(20, color: paint.tone),
                ),
              ),
      ),
      title: plan.name,
      subtitle: outlook.waiting
          ? 'Opens with your Amathuba marks'
          : !outlook.ready
          ? 'Add what each part counts'
          : figure != null
          ? 'needed in ${restOf(outlook)} to finish on ${plan.target}%'
          : needLine(outlook, plan.target),
      onTap: () => openMarkPlan(context, store, plan),
    );
  }
}
