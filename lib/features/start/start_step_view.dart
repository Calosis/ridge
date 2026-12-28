import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/live/live.dart';
import '../../data/practical/guide_article.dart';
import '../../data/practical/parking.dart';
import '../../data/practical/practical_sources.dart';
import '../../data/start/registration_page.dart';
import '../../data/start/start_advice.dart';
import '../../data/start/start_dates.dart';
import '../../data/start/start_list.dart' show startYear;
import '../../data/start/start_pages.dart';
import '../../data/start/start_plan.dart';
import '../../data/start/start_sources.dart';
import '../../data/start/start_task.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/landscape/start/start_scene.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../campus_info/academic_dates_page.dart';
import '../practical/guide_text.dart';
import '../practical/practical_topics.dart';
import 'start_words.dart';

/// Where a step is done: UCT's own page, or a page of Ridge that says how.
/// Ridge does none of it itself.
({String label, bool leaves, void Function(BuildContext context) open})
startAction(
  StartStep step,
  StartPlan plan,
  StartFacts facts,
  CampusStore store,
) {
  final advice = StartAdvice.of(step.task, plan.who, plan.year, facts);
  ({String label, bool leaves, void Function(BuildContext) open}) guide(
    String label,
    String id,
  ) => (
    label: label,
    leaves: false,
    open: (context) => openPracticalGuide(context, store, id),
  );
  ({String label, bool leaves, void Function(BuildContext) open}) page(
    String label,
    Uri address,
  ) => (
    label: label,
    leaves: linkLeaves(address),
    open: (context) => openLink(context, '$address'),
  );

  switch (step.task) {
    case StartTask.account:
      final password = facts.it?.link('temporary password');
      return password == null
          ? page('Open UCT’s list', OfficialPage.newStudentChecklist.uri)
          : page('Set a password', password);
    case StartTask.preRegister || StartTask.register:
      return page('Open PeopleSoft', OfficialPage.studentsOnline.uri);
    case StartTask.fees:
      final document = advice.links.firstOrNull;
      return document == null
          ? page('Open UCT’s fees page', OfficialPage.paymentDeadlines.uri)
          : page('Open the ${plan.year} fees', document.address);
    case StartTask.arrive:
      return guide('Ways to campus', 'transport');
    case StartTask.orientation:
      final programmes = advice.links;
      return programmes.length == 1
          ? page('Open the programme', programmes.single.address)
          : page(
              'Open UCT’s programmes',
              OfficialPage.orientationProgrammes.uri,
            );
    case StartTask.card:
      return guide('Where to get it', 'card');
    case StartTask.wifi:
      return guide('Show me how', 'wifi');
    case StartTask.parking:
      return guide('How to get one', 'parking');
    case StartTask.lectures:
      return (
        label: 'See the whole year',
        leaves: false,
        open: (context) => ridgePush<void>(
          context,
          AcademicDatesPage(store: store, day: plan.classes),
        ),
      );
  }
}

/// The official pages that say what is known about [step].
List<LiveFeed> startFeeds(StartStep step, StartPlan plan, LiveData live) => [
  switch (step.task) {
    StartTask.account || StartTask.wifi => live.feed<ItChecklist>(itChecklist),
    StartTask.preRegister => live.feed<PreRegistration>(preRegistration),
    StartTask.fees => live.feed<GuideArticle>(paymentDeadlinesGuide),
    StartTask.arrive ||
    StartTask.parking => live.feed<ParkingGuide>(parkingSource),
    StartTask.orientation => live.feed<List<OrientationProgramme>>(
      orientationProgrammes,
    ),
    StartTask.register => live.feed<RegistrationPage>(
      registrationOf(plan.who.faculty),
    ),
    StartTask.card => live.feed<GuideArticle>(studentCardGuide),
    StartTask.lectures => live.terms,
  },
  if (step.task == StartTask.orientation ||
      step.when is StartOn && (step.when as StartOn).all)
    live.feed<RegistrationDates>(registrationDates),
];

/// All about one step: when, what UCT says, and where it is done.
Future<void> showStartStep(
  BuildContext context, {
  required CampusStore store,
  required StartTask task,
  required StartPlan? Function(BuildContext context) plan,
}) {
  final first = plan(context);
  final step = first?.step(task);
  if (first == null || step == null) return Future.value();
  final list = store.startList;
  return showRidgeSheet<void>(
    context,
    title: startTitle(task),
    subtitle: startWhenWords(step, ClockScope.now(context), first.year),
    builder: (context) => ListenableBuilder(
      listenable: Listenable.merge([
        list,
        ...StartFacts.feedsFor(store.live, first.who),
      ]),
      builder: (context, _) {
        final now = plan(context);
        final step = now?.step(task);
        return now == null || step == null
            ? const SizedBox.shrink()
            : _StepSheet(store: store, plan: now, step: step);
      },
    ),
  );
}

class _StepSheet extends StatelessWidget {
  const _StepSheet({
    required this.store,
    required this.plan,
    required this.step,
  });

  final CampusStore store;
  final StartPlan plan;
  final StartStep step;

  @override
  Widget build(BuildContext context) {
    final facts = StartFacts.of(store.live, plan.who);
    final advice = StartAdvice.of(step.task, plan.who, plan.year, facts);
    final action = startAction(step, plan, facts, store);
    final task = step.task;
    final registration = task == StartTask.register ? plan.registration : null;
    final summary = startSummary(step, plan, advice);
    final says = [
      for (final sentence in advice.says)
        if (sentence != summary) sentence,
    ];
    final feeds = startFeeds(step, plan, store.live);

    Widget gap(Widget child) => Padding(
      padding: const EdgeInsets.only(top: RidgeSpace.m),
      child: child,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipPath(
          clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.tile)),
          child: StartScene(task, height: 118),
        ),
        // The table under it may say the same.
        if (summary.isNotEmpty &&
            !(registration?.rows.any((row) => row.note == summary) ??
                false)) ...[
          const SizedBox(height: RidgeSpace.l),
          Text(summary, style: context.type.body),
        ],
        for (final sentence in says) ...[
          const SizedBox(height: RidgeSpace.s),
          Text(sentence, style: context.type.body),
        ],
        if (registration != null) ..._registration(context, registration, gap),
        if (advice.items.isNotEmpty)
          gap(
            RidgeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, item) in advice.items.indexed) ...[
                    if (i > 0) const SizedBox(height: RidgeSpace.m),
                    _Item(
                      number: advice.items.length > 1 ? i + 1 : null,
                      child: GuideText(item, store: store),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (_links(advice) case final links when links.isNotEmpty)
          gap(
            RidgeGroup(
              children: [
                for (final link in links)
                  RidgeRow(
                    icon: link.isFile
                        ? PhosphorIconsDuotone.filePdf
                        : PhosphorIconsDuotone.article,
                    color: context.rc.atlantic,
                    title: link.label,
                    titleLines: 4,
                    external: linkLeaves(link.address),
                    onTap: () => openLink(context, '${link.address}'),
                  ),
              ],
            ),
          ),
        for (final feed in feeds) ...[
          if (feed.value is LiveMissing)
            gap(LiveMissingNote(feed, what: 'UCT’s page')),
        ],
        const SizedBox(height: RidgeSpace.s),
        for (final feed in feeds) LiveSourceLine(feed),
        const SizedBox(height: RidgeSpace.s),
        RidgeButton(
          label: action.label,
          icon: action.leaves ? PhosphorIconsRegular.arrowSquareOut : null,
          expand: true,
          onPressed: () => action.open(context),
        ),
        const SizedBox(height: RidgeSpace.s),
        RidgeButton(
          label: step.isDone ? 'Not done yet' : 'I’ve done this',
          icon: step.isDone ? null : PhosphorIconsRegular.check,
          variant: RidgeButtonStyle.tonal,
          expand: true,
          onPressed: () {
            Navigator.pop(context);
            store.startList.tick(plan.year, task, done: !step.isDone);
            HapticFeedback.lightImpact();
          },
        ),
        if (!step.isDone)
          RidgeButton(
            label: step.state == StartState.skipped
                ? 'Put it back on my list'
                : 'This isn’t for me',
            variant: RidgeButtonStyle.quiet,
            expand: true,
            onPressed: () {
              Navigator.pop(context);
              store.startList.skip(
                plan.year,
                task,
                skipped: step.state != StartState.skipped,
              );
            },
          ),
      ],
    );
  }

  /// Without the one that the button opens.
  List<GuideLink> _links(StartAdvice advice) =>
      (step.task == StartTask.orientation || step.task == StartTask.fees) &&
          advice.links.length == 1
      ? const []
      : advice.links;

  List<Widget> _registration(
    BuildContext context,
    RegistrationPage page,
    Widget Function(Widget child) gap,
  ) {
    final now = ClockScope.now(context);
    final deadline = page.rules.where((rule) => rule.by != null).firstOrNull;
    final others = [
      for (final rule in page.rules)
        if (rule != deadline) rule.text,
    ];
    return [
      if (deadline != null)
        gap(
          RidgeNote(
            [deadline.text, ...others].join(' '),
            title: 'Last day: ${dayName(deadline.by!, now)}',
            tone: RidgeTone.caution,
          ),
        )
      else if (others.isNotEmpty)
        gap(RidgeNote(others.join(' '), tone: RidgeTone.caution)),
      if (page.rows.isNotEmpty)
        gap(
          RidgeGroup(
            children: [
              for (final row in page.rows)
                _RegistrationRow(row, opens: page.opens, now: now),
            ],
          ),
        ),
      if (page.guides.isNotEmpty)
        gap(
          RidgeGroup(
            children: [
              for (final guide in page.guides)
                RidgeRow(
                  icon: PhosphorIconsDuotone.filePdf,
                  color: context.rc.atlantic,
                  title: guide.link.label,
                  titleLines: 4,
                  // Its name on the page has no year, but its address may.
                  subtitle: _oldYear(guide.link.address, plan.year),
                  external: linkLeaves(guide.link.address),
                  onTap: () => openLink(context, '${guide.link.address}'),
                ),
            ],
          ),
        ),
    ];
  }

  /// "UCT's guide for 2026", while the new one isn't there.
  static String? _oldYear(Uri address, int year) {
    final named = RegExp(r'(?<!\d)20\d\d(?!\d)')
        .allMatches(address.pathSegments.lastOrNull ?? '');
    final found = named.map((match) => int.parse(match[0]!)).lastOrNull;
    return found == null || found >= year ? null : 'Still the one for $found';
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.number, required this.child});

  final int? number;
  final Widget child;

  @override
  Widget build(BuildContext context) => number == null
      ? child
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 26,
              child: Text('$number', style: context.type.lead),
            ),
            Expanded(child: child),
          ],
        );
}

/// One line of UCT's table: the day first, then for whom, how and where.
class _RegistrationRow extends StatelessWidget {
  const _RegistrationRow(this.row, {required this.opens, required this.now});

  final RegistrationRow row;
  final bool opens;
  final DateTime now;

  String get _when {
    if (row.isUnclear) return 'No clear day yet';
    if (row.dates.isEmpty) return '';
    if (row.dates.length > 1) return row.printedIn(startYear(now));
    final StartSpan span = row.dates.single;
    if (!span.sure) return row.printed;
    return span.isOneDay
        ? '${span.from || opens ? 'From ' : ''}${dayName(span.first, now)}'
        : rangeWords(span.first, span.last, now);
  }

  /// "Refer to Note (1) below" leads nowhere here.
  static final _lost = RegExp(
    r'^(?:refer to|see) note\b',
    caseSensitive: false,
  );

  String _tidy(String text) => text.replaceFirst(RegExp(r'\*+$'), '').trim();

  @override
  Widget build(BuildContext context) {
    final who = [for (final line in row.who) _tidy(line)];
    final how = [
      if (row.time.isNotEmpty) row.time,
      if (row.how.isNotEmpty && row.how != 'Registration') _tidy(row.how),
      if (row.where.isNotEmpty) row.where,
    ];
    final when = _when;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (when.isNotEmpty) Text(when, style: context.type.lead),
            if (who.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(who.join(', '), style: context.type.body),
            ],
            for (final line in how) ...[
              const SizedBox(height: 3),
              Text(line, style: context.type.meta),
            ],
            if (row.note.isNotEmpty && !_lost.hasMatch(row.note)) ...[
              const SizedBox(height: 3),
              Text(row.note, style: context.type.meta),
            ],
            for (final other in row.more) ...[
              const SizedBox(height: 3),
              Text('${other.label}: ${other.text}', style: context.type.meta),
            ],
          ],
        ),
      ),
    );
  }
}
