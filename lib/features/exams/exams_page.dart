import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart' show StudentSession;
import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import '../schedule/schedule_agenda.dart';
import 'day/exam_day_row.dart';
import 'exam_agreement_card.dart';
import 'exam_seasons.dart';
import 'exam_stage.dart';
import 'exam_ticket.dart';
import 'exam_widgets.dart';

/// When and where is my next exam, and which seat?
class ExamsPage extends StatelessWidget {
  const ExamsPage({super.key, required this.sync, this.store});

  final ExamSync sync;
  final CampusStore? store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([sync, sync.portal]),
    builder: (context, _) {
      final now = ClockScope.now(context);
      final instant = now.subtract(const Duration(hours: 2));
      final portal = sync.portal;
      final future = upcomingExams(portal.examEvents, instant);
      final past =
          portal.examEvents
              .where(
                (e) => e.start != null && !(e.end ?? e.start)!.isAfter(instant),
              )
              .toList()
            ..sort((a, b) => b.start!.compareTo(a.start!));
      final loaded = portal.examsUpdated != null;
      final next = loaded ? future.firstOrNull : null;
      final busy = sync.loading || sync.interactive;
      return RidgePage(
        title: 'Exams',
        onRefresh: () => refreshExams(context, sync),
        refreshing: sync.loading,
        refreshLabel: loaded ? 'Refreshing exams' : 'Loading exams',
        actions: [
          if (loaded || portal.authenticated)
            RidgeRoundButton(
              icon: PhosphorIconsRegular.arrowsClockwise,
              label: 'Refresh timetable',
              onTap: busy
                  ? null
                  : portal.session == StudentSession.ended ||
                        next != null && sync.needsInteraction
                  ? () => connectExams(context, sync)
                  : () => refreshExams(context, sync),
            ),
        ],
        maxWidth: next == null ? RidgeSpace.maxContent : RidgeSpace.maxWide,
        children: [
          if (portal.authenticated && !sync.loading)
            if (sync.agreement case final agreement?)
              Padding(
                padding: const EdgeInsets.only(bottom: RidgeSpace.l),
                child: ExamAgreementCard(sync: sync, agreement: agreement),
              ),
          if (!loaded)
            _FirstVisit(sync: sync, store: store)
          else if (next == null) ...[
            ExamSyncPanel(sync: sync),
            if (past.isNotEmpty)
              const RidgeEmpty(
                title: 'All your exams are done',
                message: 'UCT’s next timetable will show up here.',
              ),
            _Seasons(sync: sync, store: store),
            if (past.isNotEmpty)
              _PastExams(exams: past, store: store, open: store == null),
            ExamSource(sync: sync),
          ] else
            // With room for two, the next exam stays beside the others.
            RidgeColumns(
              flow: true,
              maxColumns: 2,
              minWidth: 296,
              gap: RidgeSpace.xl,
              runGap: 0,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ExamSyncPanel(sync: sync),
                    if (store case final store?)
                      ExamStageNote(store: store, exam: next),
                    ExamTicket(
                      event: next,
                      store: store,
                      note: changeWords(sync.changesOf(next), now),
                    ),
                    if (store case final store?)
                      Padding(
                        padding: const EdgeInsets.only(top: RidgeSpace.m),
                        child: RidgeGroup(
                          children: [ExamDayRow(store: store, exam: next)],
                        ),
                      ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (future.length > 1) const RidgeSection('Coming up'),
                    for (var i = 1; i < future.length; i++) ...[
                      if (i > 1) _Between(future[i - 1], future[i]),
                      ExamCard(
                        event: future[i],
                        store: store,
                        named: false,
                        staged: false,
                        note: changeWords(sync.changesOf(future[i]), now),
                      ),
                    ],
                    if (past.isNotEmpty) _PastExams(exams: past, store: store),
                    ExamSource(sync: sync),
                  ],
                ),
              ],
            ),
        ],
      );
    },
  );
}

/// Nothing has been read from UCT on this device yet. Says why, with the one
/// action that moves it on.
class _FirstVisit extends StatelessWidget {
  const _FirstVisit({required this.sync, required this.store});

  final ExamSync sync;
  final CampusStore? store;

  @override
  Widget build(BuildContext context) {
    final portal = sync.portal;
    if (portal.offline) {
      return RidgeOfflineNote(waiting: 'Your exams', onRetry: portal.restore);
    }
    if (sync.loading || portal.session == StudentSession.unconfirmed) {
      return const _TicketSkeleton();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!portal.authenticated || sync.needsSignIn)
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.l),
            child: RidgeSignIn.section(
              title: 'Your exam dates, venues and seats',
              scene: DeskScene.exams,
              ended: portal.session == StudentSession.ended || sync.needsSignIn,
              onSignIn: sync.interactive
                  ? null
                  : () => connectExams(context, sync),
            ),
          ),
        // Nobody needs an account to see when UCT holds exams.
        _Seasons(sync: sync, store: store),
        if (portal.authenticated) ExamSource(sync: sync),
      ],
    );
  }
}

/// When the next exams are, or in few words that there are none here.
class _Seasons extends StatelessWidget {
  const _Seasons({required this.sync, required this.store});

  final ExamSync sync;
  final CampusStore? store;

  @override
  Widget build(BuildContext context) => store == null
      ? const RidgeEmpty(
          title: 'No exams here yet',
          message: 'They show up here when UCT publishes them.',
        )
      : ExamSeasonsView(sync: sync, store: store!);
}

/// How long there is to prepare between two exams.
class _Between extends StatelessWidget {
  const _Between(this.before, this.after);

  final StudentEvent before;
  final StudentEvent after;

  String get label {
    final days = dateOnly(uctTime(after.start!))
        .difference(dateOnly(uctTime(before.start!)))
        .inDays;
    final gap = after.start!.difference(before.end ?? before.start!);
    return switch (days) {
      0 when gap >= const Duration(minutes: 1) =>
        'Same day, ${spanLabel(gap)} apart',
      0 => 'Same day',
      1 => 'The next day',
      2 => '1 day in between',
      _ => '${days - 1} days in between',
    };
  }

  @override
  Widget build(BuildContext context) => Padding(
    // In line with the words on the cards above and below.
    padding: const EdgeInsets.symmetric(
      horizontal: RidgeSpace.l,
      vertical: RidgeSpace.s,
    ),
    child: Text(label, style: context.type.meta),
  );
}

class _PastExams extends StatefulWidget {
  const _PastExams({
    required this.exams,
    required this.store,
    this.open = false,
  });

  final List<StudentEvent> exams;
  final CampusStore? store;

  /// Open at first, where nothing else is left to see.
  final bool open;

  @override
  State<_PastExams> createState() => _PastExamsState();
}

class _PastExamsState extends State<_PastExams>
    with AutomaticKeepAliveClientMixin {
  late bool open = widget.open;

  /// Turning the device can move it off screen for a moment.
  @override
  bool get wantKeepAlive => open;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.rc;
    final instant = ClockScope.now(context).subtract(const Duration(hours: 2));
    final count = widget.exams.length;
    return Padding(
      padding: const EdgeInsets.only(top: RidgeSpace.l),
      child: RidgeResize(
        duration: RidgeMotion.emphasized,
        curve: RidgeMotion.enter,
        child: RidgeGroup(
          children: [
            MergeSemantics(
              child: Semantics(
                expanded: open,
                child: RidgeRow(
                  title: 'Past exams',
                  subtitle: open
                      ? null
                      : '$count ${count == 1 ? 'exam' : 'exams'}',
                  icon: PhosphorIconsDuotone.checkCircle,
                  trailing: AnimatedRotation(
                    turns: open ? .5 : 0,
                    duration: context.reduceMotion
                        ? Duration.zero
                        : RidgeMotion.standard,
                    curve: RidgeMotion.curve,
                    child: Icon(
                      PhosphorIconsRegular.caretDown,
                      size: 16,
                      color: c.ink3,
                    ),
                  ),
                  onTap: () => setState(() {
                    open = !open;
                    updateKeepAlive();
                  }),
                ),
              ),
            ),
            if (open)
              for (final exam in widget.exams)
                RidgeRow(
                  title: switch (ExamDetails(exam).subject) {
                    '' => 'Exam',
                    final subject => subject,
                  },
                  subtitle: [
                    ?examReference(ExamDetails(exam)),
                    examDate(exam),
                  ].join(' · '),
                  icon: isExamComplete(exam, instant)
                      ? PhosphorIconsDuotone.checkCircle
                      : PhosphorIconsDuotone.clockCounterClockwise,
                  color: c.course(exam.courseCode),
                  onTap: () =>
                      showExamDetail(context, exam, store: widget.store),
                ),
          ],
        ),
      ),
    );
  }
}

class _TicketSkeleton extends StatelessWidget implements RidgeStandIn {
  const _TicketSkeleton();

  @override
  Widget build(BuildContext context) => const RidgeSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RidgeSpace.m,
      children: [
        SkeletonBlock(height: 200, radius: RidgeRadius.card),
        SkeletonBlock(height: 190, radius: RidgeRadius.card),
        SizedBox(height: RidgeSpace.xl),
        SkeletonBlock(height: 138, radius: RidgeRadius.card),
      ],
    ),
  );
}
