import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/live/live.dart';
import '../../data/start/registration_page.dart';
import '../../data/start/start_advice.dart';
import '../../data/start/start_list.dart';
import '../../data/start/start_pages.dart';
import '../../data/start/start_plan.dart';
import '../../data/start/start_sources.dart';
import '../../data/start/start_task.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/landscape/start/start_climb.dart';
import '../../ui/landscape/start/start_scene.dart';
import '../../ui/landscape/year/year_ground.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_refresh.dart';
import '../campus_info/academic_dates_page.dart';
import '../campus_info/year_header.dart';
import 'start_setup.dart';
import 'start_step_view.dart';
import 'start_words.dart';

/// From now to the first lecture: what a student has to do before the year
/// begins, in the order of its dates, to tick off one by one.
class StartPage extends StatefulWidget {
  const StartPage({super.key, required this.store});

  final CampusStore store;

  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  CampusStore get store => widget.store;
  StartList get list => store.startList;

  /// Null before the student has said who they are.
  StartPlan? _plan(BuildContext context) {
    final now = ClockScope.now(context), year = startYear(now);
    final who = list.who(year);
    return who == null
        ? null
        : StartPlan(
            year: year,
            who: who,
            now: now,
            facts: StartFacts.of(store.live, who),
            done: list.done(year),
            skipped: list.skipped(year),
          );
  }

  void _tick(int year, StartTask task, {required bool done}) {
    HapticFeedback.lightImpact();
    list.tick(year, task, done: done);
  }

  void _open(StartTask task) =>
      showStartStep(context, store: store, task: task, plan: _plan);

  void _change(StartPlan plan) => showRidgeSheet<void>(
    context,
    title: 'Who are you this year?',
    builder: (context) => StartSetup(
      who: plan.who,
      action: 'Save',
      onDone: (who) {
        list.setWho(plan.year, who);
        Navigator.pop(context);
      },
    ),
  );

  void _putAway(int year) {
    list.putAway(year, away: true);
    showRidgeToast(
      context,
      'It’s off Home. You find it in the Hub and in search.',
      icon: PhosphorIconsRegular.archive,
      action: 'Undo',
      onAction: () => list.putAway(year, away: false),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: list,
    builder: (context, _) {
      final now = ClockScope.now(context), year = startYear(now);
      final who = list.who(year);
      final live = store.live;
      final feeds = who == null
          ? <LiveFeed>[
              live.terms,
              live.academicDays,
              live.feed<RegistrationDates>(registrationDates),
            ]
          : StartFacts.feedsFor(live, who);
      return Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Each asks its page again when it has aged. They show nothing.
            for (final feed in feeds)
              LiveBuilder<Object>(
                key: ValueKey(feed.source.id),
                feed: feed,
                builder: (_, _) => const SizedBox.shrink(),
              ),
            Positioned.fill(
              child: RidgeRefresh(
                onRefresh: () => refreshLive(context, feeds),
                child: ListenableBuilder(
                  listenable: Listenable.merge(feeds),
                  builder: (context, _) => _page(context, now, year),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _page(BuildContext context, DateTime now, int year) {
    final plan = _plan(context);
    final classes =
        plan?.classes ??
        firstLecture(
          year,
          StartFacts(
            calendar: store.live.academicYear,
            dates: store.live
                .feed<RegistrationDates>(registrationDates)
                .value
                .valueOrNull,
          ),
        );
    final head = startHeadline(classes, year, now);
    return CustomScrollView(
      key: const PageStorageKey('ridge-page-start'),
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        YearHeader(
          name: 'Start of the year',
          place: (season: CapeSeason.on(now), away: false),
          count: head.count,
          unit: head.unit,
          words: head.words,
          detail: head.detail,
          stage: (
            air: 88,
            covers: StartClimb.covers,
            build: (light, scale, land) => StartClimb(
              light: light,
              scale: scale,
              land: land,
              season: CapeSeason.on(now),
              done: plan?.doneCount ?? 0,
              of: plan?.count ?? 0,
            ),
          ),
        ),
        SliverPadding(
          padding: ridgeGutters(context).copyWith(top: RidgeSpace.l),
          sliver: SliverList.list(
            children: plan == null
                ? _setup(context, year)
                : _list(context, plan, now),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: RidgeSpace.xl + MediaQuery.paddingOf(context).bottom,
          ),
        ),
      ],
    );
  }

  List<Widget> _setup(BuildContext context, int year) => [
    Semantics(
      header: true,
      child: Text('Who are you this year?', style: context.type.title),
    ),
    const SizedBox(height: RidgeSpace.xs),
    Text(
      'What you have to do, and when, depends on it.',
      style: context.type.body.copyWith(color: context.rc.ink2),
    ),
    const SizedBox(height: RidgeSpace.l),
    StartSetup(
      action: 'Make my list',
      onDone: (who) {
        HapticFeedback.lightImpact();
        list.setWho(year, who);
      },
    ),
    const SizedBox(height: RidgeSpace.m),
    Text(
      'It stays on this phone.',
      textAlign: TextAlign.center,
      style: context.type.meta,
    ),
  ];

  List<Widget> _list(BuildContext context, StartPlan plan, DateTime now) {
    final next = plan.next(now);
    final facts = StartFacts.of(store.live, plan.who);
    final later = [
      for (final step in plan.open)
        if (step.task != next?.task) step,
    ];
    final behind = [
      for (final step in plan.steps)
        if (step.isDone || step.state == StartState.over) step,
    ];
    final left = [
      for (final step in plan.steps)
        if (step.state == StartState.skipped) step,
    ];
    final live = store.live;
    final own = live.feed<RegistrationPage>(registrationOf(plan.who.faculty));

    Widget group(List<StartStep> steps) => RidgeGroup(
      children: [
        for (final step in steps)
          StartStepRow(
            key: ValueKey(step.task),
            step: step,
            plan: plan,
            now: now,
            // Said once, by the card over the list.
            quiet: own.value is LiveMissing,
            onTick: (done) => _tick(plan.year, step.task, done: done),
            onOpen: () => _open(step.task),
          ),
      ],
    );
    return [
      _Who(plan, onTap: () => _change(plan)),
      const SizedBox(height: RidgeSpace.m),
      RidgeResize(
        child: AnimatedSwitcher(
          duration: context.reduceMotion
              ? Duration.zero
              : RidgeMotion.emphasized,
          switchInCurve: RidgeMotion.curve,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?current],
          ),
          child: next == null
              ? _AllDone(key: const ValueKey('done'), plan: plan, store: store)
              : StartNextCard(
                  key: ValueKey(next.task),
                  store: store,
                  plan: plan,
                  step: next,
                  facts: facts,
                  now: now,
                  onOpen: () => _open(next.task),
                  onDone: () => _tick(plan.year, next.task, done: true),
                ),
        ),
      ),
      if (own.value is LiveMissing) ...[
        const SizedBox(height: RidgeSpace.m),
        RidgeCard(
          child: LiveMissingNote(
            own,
            what: 'The dates of your faculty',
            onRetry: () =>
                refreshLive(context, StartFacts.feedsFor(live, plan.who)),
          ),
        ),
      ],
      if (later.isNotEmpty) ...[const RidgeSection('After that'), group(later)],
      if (behind.isNotEmpty) ...[
        const RidgeSection('Behind you'),
        group(behind),
      ],
      if (left.isNotEmpty) ...[const RidgeSection('Not for you'), group(left)],
      const SizedBox(height: RidgeSpace.m),
      LiveSourceLine(own),
      LiveSourceLine(live.terms),
      const SizedBox(height: RidgeSpace.s),
      if (list.isAway(plan.year)) ...[
        Text(
          'It’s off Home. You find it in the Hub and in search.',
          textAlign: TextAlign.center,
          style: context.type.meta,
        ),
        const SizedBox(height: RidgeSpace.s),
        Align(
          child: RidgeButton(
            label: 'Show it on Home again',
            variant: RidgeButtonStyle.tonal,
            small: true,
            onPressed: () => list.putAway(plan.year, away: false),
          ),
        ),
      ] else
        Align(
          child: RidgeButton(
            label: 'Take it off Home',
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: () => _putAway(plan.year),
          ),
        ),
    ];
  }
}

/// Who the list is for, and how much of it is done.
class _Who extends StatelessWidget {
  const _Who(this.plan, {required this.onTap});

  final StartPlan plan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: RidgeSpace.xs,
      children: [
        RidgePress(
          onTap: onTap,
          label: '${plan.who.words}. Change',
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(plan.who.words, style: context.type.lead)),
                const SizedBox(width: 6),
                Icon(PhosphorIconsRegular.caretDown, size: 14, color: c.ink2),
              ],
            ),
          ),
        ),
        Text(startProgress(plan), style: context.type.meta),
      ],
    );
  }
}

/// What comes next, large: its picture, when, and where it is done.
class StartNextCard extends StatelessWidget {
  const StartNextCard({
    super.key,
    required this.store,
    required this.plan,
    required this.step,
    required this.facts,
    required this.now,
    required this.onOpen,
    required this.onDone,
  });

  final CampusStore store;
  final StartPlan plan;
  final StartStep step;
  final StartFacts facts;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final title = startTitle(step.task);
    final when = startWhenWords(step, now, plan.year);
    final summary = startSummary(
      step,
      plan,
      StartAdvice.of(step.task, plan.who, plan.year, facts),
    );
    final action = startAction(step, plan, facts, store);
    final large =
        MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
        MediaQuery.sizeOf(context).width < 350;
    final buttons = [
      RidgeButton(
        label: action.label,
        expand: true,
        icon: action.leaves ? PhosphorIconsRegular.arrowSquareOut : null,
        onPressed: () => action.open(context),
      ),
      RidgeButton(
        label: 'Done',
        expand: large,
        icon: PhosphorIconsRegular.check,
        variant: RidgeButtonStyle.tonal,
        onPressed: onDone,
      ),
    ];
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RidgePress(
            depth: .99,
            onTap: onOpen,
            label: 'Next: $title. $when. $summary Tell me more',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StartScene(step.task, height: 156),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Next', style: context.type.label),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(title, style: context.type.title),
                          ),
                          const SizedBox(width: RidgeSpace.s),
                          Icon(
                            PhosphorIconsRegular.caretRight,
                            size: 18,
                            color: context.rc.ink3,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(when, style: context.type.lead),
                      if (summary.isNotEmpty) ...[
                        const SizedBox(height: RidgeSpace.s),
                        Text(
                          summary,
                          style: context.type.body.copyWith(
                            color: context.rc.ink2,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: large
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      buttons.first,
                      const SizedBox(height: RidgeSpace.s),
                      buttons.last,
                    ],
                  )
                : IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: buttons.first),
                        const SizedBox(width: RidgeSpace.s),
                        buttons.last,
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _AllDone extends StatelessWidget {
  const _AllDone({super.key, required this.plan, required this.store});

  final StartPlan plan;
  final CampusStore store;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StartScene(StartTask.lectures, height: 156),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('That’s everything', style: context.type.title),
              const SizedBox(height: 4),
              Text(
                'You’re ready for ${plan.year}.',
                style: context.type.body.copyWith(color: context.rc.ink2),
              ),
              const SizedBox(height: RidgeSpace.l),
              RidgeButton(
                label: 'See the whole year',
                variant: RidgeButtonStyle.tonal,
                expand: true,
                onPressed: () =>
                    ridgePush<void>(context, AcademicDatesPage(store: store)),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// One line of the list: tick it on the left, or open it.
class StartStepRow extends StatelessWidget {
  const StartStepRow({
    super.key,
    required this.step,
    required this.plan,
    required this.now,
    required this.onTick,
    required this.onOpen,
    this.quiet = false,
  });

  final StartStep step;
  final StartPlan plan;
  final DateTime now;
  final ValueChanged<bool> onTick;
  final VoidCallback onOpen;

  /// Leaves out that its dates couldn't be looked up.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final title = startTitle(step.task);
    final skipped = step.state == StartState.skipped;
    final when = skipped || quiet && step.when is StartUnread
        ? ''
        : startWhenWords(step, now, plan.year);
    return Row(
      children: [
        Semantics(
          container: true,
          checked: step.isDone,
          child: RidgePress(
            label: '$title, done',
            haptic: true,
            onTap: () => onTick(!step.isDone),
            child: SizedBox(
              width: 54,
              height: 72,
              child: Center(child: _Tick(step.isDone)),
            ),
          ),
        ),
        Expanded(
          child: RidgePress(
            depth: .985,
            onTap: onOpen,
            label: when.isEmpty ? title : '$title. $when',
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 76),
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            title,
                            style: context.type.lead.copyWith(
                              color: step.isDone || skipped ? c.ink2 : null,
                            ),
                          ),
                          if (when.isNotEmpty && !step.isDone) ...[
                            const SizedBox(height: 2),
                            Text(when, style: context.type.meta),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (StartPiece.fits(context)) ...[
                    const SizedBox(width: RidgeSpace.m),
                    StartPiece(step.task, isOver: step.isDone || skipped),
                  ],
                  const SizedBox(width: RidgeSpace.m),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Tick extends StatelessWidget {
  const _Tick(this.done);

  final bool done;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
    switchInCurve: RidgeMotion.settle,
    transitionBuilder: (child, animation) => ScaleTransition(
      scale: Tween(begin: .6, end: 1.0).animate(animation),
      child: FadeTransition(opacity: animation, child: child),
    ),
    child: Icon(
      done ? PhosphorIconsFill.checkCircle : PhosphorIconsRegular.circle,
      key: ValueKey(done),
      size: 26,
      color: done ? context.rc.fynbos : context.rc.ink2,
    ),
  );
}
