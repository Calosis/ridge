import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/polls/poll_client.dart';
import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../data/portal/student_models.dart';
import '../../data/services/uct_products.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../student/student_login_page.dart';
import 'service_pages.dart';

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
  String tab = 'Open';
  List<QuickPoll> polls = [];
  String? error;
  bool loading = true;
  int revision = 0;
  late final client = PollClient(widget.store.studentPortal);

  @override
  void initState() {
    super.initState();
    widget.store.studentPortal.addListener(session);
    load();
  }

  int generation = -1;

  void session() {
    if (generation != widget.store.studentPortal.generation) {
      generation = widget.store.studentPortal.generation;
      polls = [];
      load();
    }
  }

  @override
  void dispose() {
    revision++;
    widget.store.studentPortal.removeListener(session);
    super.dispose();
  }

  Map<String, dynamic> get config => object(
    object(widget.store.content.config['productContent'])[widget.productId],
  );

  Future<void> load() async {
    final current = ++revision;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final rows = await client.load(history: tab == 'History');
      if (mounted && current == revision) setState(() => polls = rows);
    } catch (e) {
      if (mounted && current == revision) {
        setState(
          () => error = e is PortalException
              ? e.message
              : 'Your quick polls didn’t load. Please retry.',
        );
      }
    } finally {
      if (mounted && current == revision) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => RidgePage(
    title: 'Quick polls',
    subtitle: 'Your voice on campus',
    actions: [
      IconButton(
        tooltip: 'Refresh polls',
        onPressed: load,
        icon: const Icon(Icons.refresh),
      ),
    ],
    children: [
      RidgeSegment(
        value: tab,
        values: const {
          'Open': 'Open',
          'History': 'History',
          'Information': 'Information',
        },
        onChanged: (v) {
          setState(() => tab = v);
          if (v != 'Information') load();
        },
      ),
      const SizedBox(height: 24),
      if (tab == 'Information') ...[
        for (final block in (config['help'] as List? ?? []))
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              block.toString(),
              style: TextStyle(color: context.rc.ink2, height: 1.6),
            ),
          ),
        ContentStatus(content: widget.store.content),
      ] else ...[
        if (loading) const Center(child: RidgeLoader()),
        if (!widget.store.studentPortal.authenticated)
          RidgeButton(
            label: 'Sign in with UCT',
            onPressed: () async {
              await ridgePush(
                context,
                StudentLoginPage(portal: widget.store.studentPortal),
              );
              if (mounted) load();
            },
          ),
        if (error != null) RidgeNote(error!, action: 'Retry', onAction: load),
        if (!loading && error == null && polls.isEmpty)
          RidgeEmpty(
            title: tab == 'Open'
                ? 'You’re all caught up.'
                : 'No responses yet.',
            message: tab == 'Open'
                ? 'There are no open UCT quick polls right now. Check back for new questions.'
                : 'Your submitted quick polls will appear here.',
          ),
        RidgeGroup(
          children: polls
              .map(
                (p) => RidgeRow(
                  title: p.question,
                  subtitle: p.posted == null
                      ? null
                      : '${tab == 'History' ? 'Responded' : 'Posted'} ${shortDate((tab == 'History' ? p.responded : p.posted) ?? p.posted!)}',
                  icon: PhosphorIconsDuotone.chatCircleDots,
                  color: context.rc.protea,
                  onTap: () async {
                    await ridgePush(
                      context,
                      PollDetailPage(
                        store: widget.store,
                        poll: p,
                        client: client,
                        history: tab == 'History',
                        config: config,
                      ),
                    );
                    if (mounted) load();
                  },
                ),
              )
              .toList(),
        ),
      ],
    ],
  );
}

class PollDetailPage extends StatefulWidget {
  const PollDetailPage({
    super.key,
    required this.store,
    required this.poll,
    required this.client,
    required this.history,
    required this.config,
  });

  final CampusStore store;
  final QuickPoll poll;
  final PollClient client;
  final bool history;
  final Map<String, dynamic> config;

  @override
  State<PollDetailPage> createState() => _PollDetailPageState();
}

class _PollDetailPageState extends State<PollDetailPage> {
  final selected = <String>{};
  final input = TextEditingController();
  bool busy = false;
  bool submitted = false;
  String? error;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.client.respond(
        widget.poll,
        answers: selected,
        text: input.text,
      );
      if (mounted) setState(() => submitted = true);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is PortalException
              ? e.message
              : 'Your response could not be submitted.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.poll, c = context.rc;
    final history = widget.history;
    final answered = scalar(p.raw['selectedAnswer'])
        .replaceAll(' ', '')
        .split(',')
        .toSet();
    return RidgePage(
      title: history ? 'Your response' : 'Have your say',
      children: [
        Text(p.question, style: RidgeType.display(28)),
        const SizedBox(height: 18),
        if (p.wellbeing)
          const RidgeNote('This poll collects wellbeing information.'),
        if (p.anonymous)
          const RidgeNote('UCT has marked this poll as anonymous.'),
        if (error != null) RidgeNote(error!),
        if (submitted) ...[
          const Icon(PhosphorIconsDuotone.checkCircle, size: 48),
          const SizedBox(height: 20),
          for (final block in p.responseMessage(
            selected,
            (widget.config['acknowledgement'] as List? ??
                    ['Thank you for your response.'])
                .map((s) => s.toString())
                .toList(),
          ))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(block.toString()),
            ),
          RidgeButton(
            label: 'Back to polls',
            onPressed: () => Navigator.pop(context),
          ),
        ] else ...[
          if (p.freeText)
            history
                ? RidgeCard(child: Text(plainText(p.raw['freeTextResponse'])))
                : TextField(
                    controller: input,
                    minLines: 4,
                    maxLines: 8,
                    maxLength: p.characterLimit,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Your response',
                    ),
                  )
          else
            RidgeGroup(
              children: p.answers.map((a) {
                final id = scalar(a['answerId']);
                final checked = history
                    ? !p.anonymous && answered.contains(id)
                    : selected.contains(id);
                return RidgePress(
                  onTap: history || busy
                      ? null
                      : () {
                          setState(() {
                            if (!p.multiple) selected.clear();
                            checked ? selected.remove(id) : selected.add(id);
                          });
                        },
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        Icon(
                          checked
                              ? (p.multiple
                                    ? Icons.check_box
                                    : Icons.radio_button_checked)
                              : (p.multiple
                                    ? Icons.check_box_outline_blank
                                    : Icons.radio_button_off),
                          color: checked ? c.atlantic : c.ink3,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            plainText(a['answer']),
                            style: const TextStyle(fontSize: 15),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          const SizedBox(height: 22),
          if (!history)
            RidgeButton(
              label: busy ? 'Submitting…' : 'Submit response',
              onPressed:
                  busy ||
                      (p.freeText
                          ? input.text.trim().isEmpty
                          : selected.isEmpty)
                  ? null
                  : submit,
            ),
          if (history && p.responded != null)
            Text(
              'Responded ${shortDate(p.responded!)}',
              style: TextStyle(color: c.ink2),
            ),
          if (widget.config['results'] == true && !p.freeText)
            TextButton(
              onPressed: () async {
                final data = await widget.client.results(p);
                if (context.mounted) {
                  ridgePush(
                    context,
                    PollResultsPage(data: object(data['data'] ?? data)),
                  );
                }
              },
              child: const Text('View poll results'),
            ),
        ],
      ],
    );
  }
}

class PollResultsPage extends StatelessWidget {
  const PollResultsPage({super.key, required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final raw = data['pollAnswerStats'];
    final rows = raw is Map
        ? raw.values
              .whereType<Map>()
              .map((v) => Map<String, dynamic>.from(v))
              .toList()
        : records(raw);
    return RidgePage(
      title: 'Poll results',
      children: [
        Text(plainText(data['question']), style: RidgeType.display(26)),
        const SizedBox(height: 16),
        Text('${data['totalNumOfResponses'] ?? 0} responses'),
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: RidgeCard(
              child: Text(
                '${plainText(row['answer'])}\n${row['numOfResponses'] ?? row['count'] ?? 0} responses',
              ),
            ),
          ),
      ],
    );
  }
}
