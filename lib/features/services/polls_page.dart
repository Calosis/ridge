import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/polls/poll_client.dart';
import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../data/content_json.dart';
import '../../data/freshness.dart';
import '../../data/portal/student_models.dart';
import '../../data/services/uct_products.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import '../student/student_login_page.dart';
import 'content_status.dart';
import 'poll_options.dart';
import 'service_widgets.dart';

/// Polls to answer, and the ones already answered.
class QuickPollsPage extends StatefulWidget {
  const QuickPollsPage({
    super.key,
    required this.store,
    this.productId = '9143',
  });

  final CampusStore store;
  final String productId;

  @override
  State<QuickPollsPage> createState() => _QuickPollsPageState();
}

class _QuickPollsPageState extends State<QuickPollsPage> {
  bool history = false;
  List<QuickPoll> open = const [];
  List<QuickPoll> answered = const [];
  Object? error;
  bool loading = false;

  /// Asking UCT whether the last session still holds.
  bool asking = false;

  /// When UCT last answered.
  DateTime? at;
  int revision = 0;
  late int generation;

  /// Whose polls these are.
  String? owner;
  late final client = PollClient(portal);

  StudentPortal get portal => widget.store.studentPortal;

  List<QuickPoll> get polls => history ? answered : open;

  Map<String, dynamic> get config => object(
    object(widget.store.content.config['productContent'])[widget.productId],
  );

  @override
  void initState() {
    super.initState();
    // Read here: a lazy first read would come after a change, and miss it.
    generation = portal.generation;
    owner = portal.account;
    portal.addListener(session);
    portal.authenticated ? load() : ask();
  }

  void session() {
    if (generation == portal.generation) {
      // "UCT did not answer" may have turned into "ended".
      setState(() {});
      return;
    }

    generation = portal.generation;
    revision++;
    setState(() {
      loading = false;
      error = null;
      // Only UCT ending the sign-in, or somebody else, takes the polls away.
      if (portal.session == StudentSession.ended || portal.account != owner) {
        open = answered = const [];
        at = null;
      }
      owner = portal.account;
    });
    if (portal.authenticated) load();
  }

  /// Asks UCT again who is signed in. The polls follow by themselves.
  Future<void> ask() async {
    if (asking) return;
    setState(() => asking = true);
    await portal.restore();
    if (mounted) setState(() => asking = false);
  }

  @override
  void dispose() {
    revision++;
    portal.removeListener(session);
    super.dispose();
  }

  /// [asked] when the student wants newer ones, and is told when there are none
  /// to be had.
  Future<void> load({bool asked = false}) async {
    if (!portal.authenticated) return;
    final current = ++revision;
    final past = history;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final rows = await client.load(history: past);
      if (mounted && current == revision) {
        setState(() {
          past ? answered = rows : open = rows;
          at = DateTime.now();
        });
      }
    } catch (e) {
      if (mounted && current == revision) {
        setState(() => error = e);
        if (asked && polls.isNotEmpty) {
          showRidgeTrouble(context, e, onRetry: () => load(asked: true));
        }
      }
    } finally {
      if (mounted && current == revision) setState(() => loading = false);
    }
  }

  Future<void> signIn() async {
    // The new session loads the polls by itself.
    await StudentLoginPage.open(context, portal);
  }

  /// A poll is open beside the list. Its id also holds the answer it was opened
  /// with, so that choosing another one there counts.
  static bool _shows(BuildContext context, QuickPoll poll) =>
      switch (RidgeListDetail.selected(context)) {
        (final String id, _) => id == poll.occurrence,
        _ => false,
      };

  void show(BuildContext context, QuickPoll poll, {String? choice}) {
    if (choice == null && _shows(context, poll)) return;
    RidgeListDetail.open(
      context,
      PollDetailPage(
        key: ValueKey((poll.occurrence, history, choice)),
        store: widget.store,
        poll: poll,
        client: client,
        history: history,
        config: config,
        initialChoice: choice,
        onAnswered: () {
          if (mounted) load();
        },
      ),
      id: (poll.occurrence, choice),
    );
  }

  void about(List<String> help) => showRidgeSheet<void>(
    context,
    title: 'About quick polls',
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final block in help)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(block, style: context.type.body),
          ),
        ContentStatus(content: widget.store.content),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final help = [
      for (final block in (config['help'] as List? ?? const []))
        block.toString(),
    ];
    final state = portal.session;
    final ended = state == StudentSession.ended;
    final offline = portal.offline && !asking;
    return ServicePanes(
      placeholder: const PanePlaceholder(title: 'Choose a poll'),
      builder: (context, split) => RidgePage(
        title: 'Quick polls',
        onRefresh: () => portal.authenticated ? load(asked: true) : ask(),
        refreshLabel: 'Checking for polls',
        actions: [
          if (help.isNotEmpty)
            RidgeRoundButton(
              icon: PhosphorIconsRegular.info,
              label: 'About quick polls',
              onTap: () => about(help),
            ),
        ],
        pinned: portal.authenticated
            ? RidgeSegment<bool>(
                value: history,
                values: const {false: 'To answer', true: 'Answered'},
                onChanged: (value) {
                  if (value == history) return;
                  setState(() => history = value);
                  load();
                },
              )
            : null,
        children: [
          const SizedBox(height: 4),
          if (ended || state == StudentSession.visitor)
            RidgeSignIn(
              title: 'Answer UCT’s quick polls',
              scene: DeskScene.polls,
              gives: const [
                RidgeBenefit(
                  PhosphorIconsDuotone.chatCircleText,
                  'Short questions from UCT',
                  RidgeHue.erica,
                ),
                RidgeBenefit(
                  PhosphorIconsDuotone.chartBar,
                  'What others said, if UCT shares it',
                  RidgeHue.atlantic,
                ),
                RidgeBenefit(
                  PhosphorIconsDuotone.clockCounterClockwise,
                  'Your answers, to look back at',
                  RidgeHue.fynbos,
                ),
              ],
              message: ended ? 'Sign in again to see your polls.' : null,
              ended: ended,
              onSignIn: signIn,
            )
          else if (offline && at == null)
            RidgeOfflineNote(waiting: 'UCT’s polls', onRetry: ask)
          else ...[
            if (error != null && polls.isEmpty)
              RidgeTrouble(error!, what: 'the polls', onRetry: load),
            if ((loading || at == null && error == null) && polls.isEmpty)
              const RidgeLoadingCards(count: 2)
            else if (!loading && error == null && polls.isEmpty)
              RidgeEmpty(
                title: history
                    ? 'Nothing answered yet'
                    : 'You’re all caught up',
                message: history
                    ? 'Polls you answer are kept here.'
                    : 'No open polls right now. New ones show up here.',
              ),
            if (history && polls.isNotEmpty)
              RidgeGroup(
                inset: 16,
                children: [
                  for (final poll in polls)
                    RidgeRow(
                      title: poll.question,
                      titleLines: 4,
                      subtitle: _answer(poll),
                      selected: _shows(context, poll),
                      onTap: () => show(context, poll),
                    ),
                ],
              )
            else if (polls.isNotEmpty)
              RidgeColumns(
                flow: true,
                children: [
                  for (final (index, poll) in polls.indexed)
                    RidgeEntrance(
                      key: ValueKey(poll.occurrence),
                      order: index,
                      child: _OpenPoll(
                        poll: poll,
                        chosen: _shows(context, poll),
                        onOpen: ([choice]) =>
                            show(context, poll, choice: choice),
                      ),
                    ),
                ],
              ),
            if (polls.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: RidgeSpace.xl),
                child: RidgeUpdated(
                  at,
                  goodFor: GoodFor.days,
                  loading: loading,
                  onRetry: offline ? ask : () => load(asked: true),
                ),
              ),
          ],
        ],
      ),
    );
  }

  static String _answer(QuickPoll poll) {
    final chosen = poll.anonymous || poll.freeText
        ? ''
        : [
            for (final answer in poll.answers)
              if (poll.chosen.contains(scalar(answer['answerId'])))
                plainText(answer['answer']),
          ].join(', ');
    final date = poll.responded;
    return [
      if (chosen.isNotEmpty) 'You chose $chosen',
      if (date != null) 'Answered ${shortDate(uctTime(date))}',
    ].join('\n');
  }
}

/// A question with its answers in reach: choosing one starts the reply.
class _OpenPoll extends StatelessWidget {
  const _OpenPoll({
    required this.poll,
    required this.chosen,
    required this.onOpen,
  });

  final QuickPoll poll;

  /// Being answered beside the list.
  final bool chosen;
  final void Function([String? choice]) onOpen;

  static const _limit = 5;

  @override
  Widget build(BuildContext context) {
    final answers = poll.answers;
    final posted = poll.posted;
    return RidgeCard(
      onTap: onOpen,
      color: chosen ? context.rc.washOf(context.rc.link) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(poll.question, style: context.type.lead),
          const SizedBox(height: 14),
          if (poll.freeText)
            RidgeSearchField(
              hint: 'Write your answer',
              icon: PhosphorIconsRegular.pencilSimple,
              color: context.isNight ? context.rc.raised : context.rc.sunk,
              onTap: onOpen,
            )
          else
            Wrap(
              spacing: RidgeSpace.s,
              runSpacing: RidgeSpace.s,
              children: [
                for (final answer in answers.take(_limit))
                  RidgeChip(
                    plainText(answer['answer']),
                    selected: false,
                    onSelected: () => onOpen(scalar(answer['answerId'])),
                  ),
                if (answers.length > _limit)
                  RidgeChip(
                    '${answers.length - _limit} more',
                    selected: false,
                    onSelected: onOpen,
                  ),
              ],
            ),
          const SizedBox(height: 14),
          Text(
            [
              pollInstruction(poll),
              if (posted != null) 'Posted ${shortDate(uctTime(posted))}',
            ].join(' · '),
            style: context.type.meta,
          ),
        ],
      ),
    );
  }
}

class PollDetailPage extends StatefulWidget {
  const PollDetailPage({
    super.key,
    required this.store,
    required this.poll,
    required this.client,
    required this.history,
    required this.config,
    this.initialChoice,
    this.onAnswered,
  });

  final CampusStore store;
  final QuickPoll poll;
  final PollClient client;
  final bool history;
  final Map<String, dynamic> config;

  /// An answer already picked on the way here.
  final String? initialChoice;

  /// Lets the list behind this page catch up.
  final VoidCallback? onAnswered;

  @override
  State<PollDetailPage> createState() => _PollDetailPageState();
}

class _PollDetailPageState extends State<PollDetailPage> {
  late final selected = {?widget.initialChoice};
  final input = TextEditingController();
  bool busy = false;
  bool submitted = false;
  bool counting = false;
  String? error;
  String? resultsError;
  PollResults? results;

  QuickPoll get poll => widget.poll;

  bool get done => widget.history || submitted;

  bool get hasResults => widget.config['results'] == true && !poll.freeText;

  bool get ready =>
      poll.freeText ? input.text.trim().isNotEmpty : selected.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (widget.history && hasResults) loadResults();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> loadResults() async {
    setState(() {
      counting = true;
      resultsError = null;
    });
    try {
      final data = await widget.client.results(poll);
      if (mounted) {
        setState(
          () => results = PollResults.parse(object(data['data'] ?? data)),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => resultsError = troubleWords(e));
      }
    } finally {
      if (mounted) setState(() => counting = false);
    }
  }

  Future<void> submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.client.respond(poll, answers: selected, text: input.text);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => submitted = true);
      widget.onAnswered?.call();
      if (hasResults) loadResults();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = switch (e) {
            PortalException(trouble: Trouble.other, :final message) => message,
            _ => undoneWords('Not sent', e),
          },
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void choose(String id) => setState(() {
    if (poll.multiple) {
      if (!selected.remove(id)) selected.add(id);
    } else {
      selected
        ..clear()
        ..add(id);
    }
  });

  @override
  Widget build(BuildContext context) {
    final responded = poll.responded;
    final chosen = widget.history
        ? (poll.anonymous ? const <String>{} : poll.chosen)
        : selected;
    return RidgePage(
      title: poll.question,
      longTitle: true,
      paint: context.rc.paint(RidgeHue.protea),
      seed: poll.question,
      header: RidgeByline(
        name: 'Quick poll',
        detail: widget.history
            ? responded == null
                  ? 'You answered this poll'
                  : 'You answered on ${shortDate(uctTime(responded))}'
            : submitted
            ? null
            : pollInstruction(poll),
        icon: PhosphorIconsDuotone.chartBarHorizontal,
      ),
      bottomBar: widget.history || submitted && RidgePane.isRoot(context)
          ? null
          : RidgeActionBar(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: RidgeNote(error!, tone: RidgeTone.error),
                    ),
                  submitted
                      ? RidgeButton(
                          label: 'Back to polls',
                          expand: true,
                          variant: RidgeButtonStyle.tonal,
                          onPressed: () => Navigator.pop(context),
                        )
                      : RidgeButton(
                          label: 'Send answer',
                          expand: true,
                          loading: busy,
                          onPressed: ready ? submit : null,
                        ),
                ],
              ),
            ),
      children: [
        const SizedBox(height: RidgeSpace.l),
        RidgeResize(
          curve: RidgeMotion.enter,
          child: submitted
              ? _Thanks(
                  blocks: poll.responseMessage(selected, [
                    for (final block
                        in (widget.config['acknowledgement'] as List? ??
                            const []))
                      block.toString(),
                  ]),
                )
              : const SizedBox(width: double.infinity),
        ),
        if (poll.wellbeing || poll.anonymous)
          _Disclosures([
            if (poll.wellbeing)
              (
                PhosphorIconsRegular.heartbeat,
                'This poll asks about your wellbeing.',
              ),
            if (poll.anonymous)
              (
                PhosphorIconsRegular.eyeSlash,
                widget.history
                    ? 'UCT marked this poll as anonymous, so your choice isn’t shown.'
                    : 'UCT has marked this poll as anonymous.',
              ),
          ]),
        const SizedBox(height: 8),
        if (poll.freeText)
          if (done)
            RidgeCard(
              child: Text(
                widget.history
                    ? plainText(poll.raw['freeTextResponse'])
                    : input.text.trim(),
                style: context.type.body,
              ),
            )
          else
            RidgeTextField(
              label: 'Your answer',
              controller: input,
              minLines: 5,
              maxLines: 10,
              maxLength: poll.characterLimit,
              enabled: !busy,
              onChanged: (_) => setState(() {}),
            )
        else
          for (final answer in poll.answers)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PollOption(
                label: plainText(answer['answer']),
                multiple: poll.multiple,
                selected: chosen.contains(scalar(answer['answerId'])),
                share: results?.share(answer),
                locked: done || results != null,
                onTap: done || busy || results != null
                    ? null
                    : () => choose(scalar(answer['answerId'])),
              ),
            ),
        if (hasResults) _resultsFooter(context),
      ],
    );
  }

  Widget _resultsFooter(BuildContext context) {
    final results = this.results;
    if (resultsError != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: RidgeNote(
          resultsError!,
          title: 'Couldn’t load the poll’s results',
          action: 'Try again',
          onAction: loadResults,
        ),
      );
    }
    if (results != null) {
      return Row(
        children: [
          Expanded(
            child: Text(switch (results.total) {
              0 => 'No answers yet',
              1 => '1 answer',
              final total => '${groupedNumber(total)} answers',
            }, style: context.type.meta),
          ),
          if (!done)
            RidgeButton(
              label: 'Back to answering',
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: () => setState(() => this.results = null),
            ),
        ],
      );
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: counting
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text('Counting answers', style: context.type.meta),
            )
          : RidgeButton(
              label: 'See the results so far',
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: loadResults,
            ),
    );
  }
}

/// What happens with an answer, before it is given.
class _Disclosures extends StatelessWidget {
  const _Disclosures(this.lines);

  final List<(IconData, String)> lines;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: ShapeDecoration(
      color: context.rc.neutralFill,
      shape: ridgeShape(RidgeRadius.control),
    ),
    child: Column(
      spacing: 6,
      children: [
        for (final (icon, text) in lines)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: inlineIcon(context, 18), color: context.rc.ink2),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: context.type.meta.copyWith(color: context.rc.ink),
                ),
              ),
            ],
          ),
      ],
    ),
  );
}

/// UCT's own reply to the answer, which can include where to find support.
class _Thanks extends StatelessWidget {
  const _Thanks({required this.blocks});

  final List<String> blocks;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: RidgeCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
                duration: RidgeMotion.emphasized,
                curve: RidgeMotion.settle,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: Icon(
                  PhosphorIconsFill.checkCircle,
                  size: 28,
                  color: c.fynbos,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text('Answer sent', style: context.type.lead),
                    ),
                    for (final block in blocks)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(block, style: context.type.body),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
