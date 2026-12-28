import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/transport/reach.dart';
import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/campus_words.dart' show daysFrom;
import '../../data/live/live.dart' show LiveProblem;
import '../../data/portal/student_models.dart' show clockTime, uctTime;
import '../../data/practical/guide_article.dart';
import '../../data/practical/guide_contacts.dart';
import '../../data/practical/practical_sources.dart';
import '../../data/status/status_alert.dart';
import '../../data/status/status_words.dart';
import '../../data/status/uct_service.dart';
import '../../data/status/uct_status.dart';
import '../../data/trouble.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/landscape/status/status_board.dart';
import '../../ui/landscape/year/year_ground.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_refresh.dart';
import '../campus_info/year_header.dart';
import '../practical/guide_offices.dart';
import '../personal/tasks_page.dart';
import '../practical/practical_topics.dart';
import '../safety/safety_page.dart';
import '../shuttles/shuttles_page.dart';
import 'alert_card.dart';
import 'status_looks.dart';

/// "Is it down?": what UCT has posted about something that doesn't work, and
/// beside it, as a second fact, what Ridge has seen itself.
class StatusPage extends StatefulWidget {
  const StatusPage({super.key, required this.store});

  final CampusStore store;

  @override
  State<StatusPage> createState() => _StatusPageState();
}

class _StatusPageState extends State<StatusPage> {
  late final AppLifecycleListener _app;
  bool _allEarlier = false;

  UctStatus get _status => widget.store.status;

  /// The guides to the Wi-Fi, for a phone that can only open what is saved.
  late final _wifi = [
    for (final part in practicalTopic('wifi')!.parts)
      widget.store.live.feed(part.source),
  ];

  /// Runs while Ridge looks. After it the page says that UCT is [_slow].
  Timer? _patience;
  bool _slow = false;

  void _watch() {
    final looking = _status.view.looking;
    if (looking) {
      _patience ??= Timer(const Duration(seconds: 8), () {
        if (mounted) setState(() => _slow = true);
      });
    } else {
      _patience?.cancel();
      _patience = null;
      _slow = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _status.addListener(_watch);
    _app = AppLifecycleListener(
      onResume: _status.shown,
      onHide: _status.hidden,
    );
    // After the frame: a feed may answer at once, and others listen to it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _status.shown();
      _watch();
      for (final feed in _wifi) {
        feed.restore();
      }
    });
  }

  @override
  void dispose() {
    _status
      ..hidden()
      ..removeListener(_watch);
    _patience?.cancel();
    _app.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await _status.look(now: true);
    if (!mounted) return;
    final view = _status.view;
    // A page that can't be read says so itself. This is for a good older copy.
    if (view.problem case final problem? when view.readAt != null) {
      showRidgeTrouble(context, problem.trouble);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_status, Reach.instance, ..._wifi]),
    builder: (context, _) {
      final now = ClockScope.now(context);
      final view = _status.view;
      final closed = _boardClosed(view);
      final posted = _posted(context, view, now);
      final note = closed && !view.phoneIsOffline;
      final seen = _seen(context, first: posted.isEmpty && !note);
      return Scaffold(
        body: RidgeRefresh(
          onRefresh: _refresh,
          child: CustomScrollView(
            key: const PageStorageKey('ridge-page-status'),
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              _header(context, view, now, closed: closed),
              SliverPadding(
                padding: ridgeGutters(context).copyWith(top: RidgeSpace.l),
                sliver: SliverList.list(
                  children: ridgeCascade([
                    if (note) RidgeResize(child: _trouble(view)),
                    ...posted,
                    ...seen,
                    if (view.phoneIsOffline)
                      ..._saved(context, first: posted.isEmpty),
                    ..._yours(context, view),
                    LiveBuilder(
                      feed: widget.store.live.feed(itServiceDesk),
                      builder: (context, state) => GuideOffices(
                        _offices(state.valueOrNull),
                        store: widget.store,
                      ),
                    ),
                    ..._earlier(context, view, now),
                    const SizedBox(height: RidgeSpace.m),
                    // They lead to the pages that nobody can open now.
                    if (!closed) ...[
                      LiveSourceLine(_status.news),
                      LiveSourceLine(_status.board),
                    ],
                  ]),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: RidgeSpace.xl + MediaQuery.paddingOf(context).bottom,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _header(
    BuildContext context,
    StatusView view,
    DateTime now, {
    required bool closed,
  }) {
    final (words, detail) = statusAnswer(
      view,
      justSilent(view.now),
      slow: _slow,
    );
    final shown = [...view.current, ...view.planned];
    return YearHeader(
      name: 'Is it down?',
      place: (season: CapeSeason.on(now), away: false),
      words: words,
      detail: detail,
      stage: (
        air: 112,
        covers: boardAt,
        build: (light, scale, land) => StatusBoard(
          papers: [
            for (final alert
                in _blank(view) ? const <StatusAlert>[] : shown.take(3))
              (icon: alertLook(alert).icon, hue: alertLook(alert).hue),
          ],
          season: CapeSeason.on(now),
          light: light,
          scale: scale,
          land: land,
          closed: closed,
        ),
      ),
    );
  }

  /// Nothing on the board is known, whether or not Ridge is still looking.
  static bool _blank(StatusView view) =>
      view.phoneIsOffline || view.current.isEmpty && !view.saysNothing;

  /// Whether the shutters were closed the last time. They stay so while Ridge
  /// looks again, and don't swing for every attempt.
  bool _wasClosed = false;

  bool _boardClosed(StatusView view) => _wasClosed =
      _blank(view) && (_wasClosed || view.phoneIsOffline || !view.looking);

  /// Why nobody can read the notices, and what can be done about it.
  Widget _trouble(StatusView view) {
    final website = justSilent(view.now)
        .where((one) => one.service == UctService.website)
        .firstOrNull;
    // The top of the page says that Ridge is looking. The last attempt is old
    // news then, and would say the opposite.
    if (view.looking && website == null) {
      return const SizedBox(width: double.infinity);
    }
    // UCT's page is there, and only Ridge can't read it.
    final changed = view.problem == LiveProblem.changed;
    return Padding(
      padding: const EdgeInsets.only(bottom: RidgeSpace.xs),
      child: RidgeNote(
        switch (website) {
          null => (view.problem?.trouble ?? Trouble.noAnswer).words(),
          (service: _, at: _, errorPage: true) =>
            'UCT’s notices are on the same website, so nobody can read them '
                'right now.',
          _ =>
            'UCT’s notices are on the same website, so Ridge can’t read them '
                'right now.',
        },
        tone: RidgeTone.caution,
        action: changed ? 'Open UCT’s page' : 'Look again',
        onAction: changed
            ? () => openLink(context, '${_status.news.source.official}')
            : view.looking
            ? null
            : _refresh,
      ),
    );
  }

  List<Widget> _posted(BuildContext context, StatusView view, DateTime now) {
    Widget card(StatusAlert alert) => AlertCard(
      alert,
      key: ValueKey((alert.title, alert.posted, alert.from)),
      now: now,
    );
    List<Widget> part(
      String title,
      List<StatusAlert> alerts, {
      bool first = false,
    }) => alerts.isEmpty
        ? const []
        : [
            RidgeSection(title, first: first),
            RidgeColumns(
              maxColumns: 2,
              stretch: false,
              children: [for (final alert in alerts) card(alert)],
            ),
          ];
    final running = view.current;
    // What is a week away needs no more than a line until somebody asks.
    final (near, far) = (
      view.planned.where((alert) => daysFrom(now, alert.from!) < 4).toList(),
      view.planned.where((alert) => daysFrom(now, alert.from!) >= 4).toList(),
    );
    return [
      ...part('Posted by UCT', running, first: true),
      ...part('Coming up', near, first: running.isEmpty),
      if (far.isNotEmpty) ...[
        if (near.isEmpty)
          RidgeSection('Coming up', first: running.isEmpty)
        else
          const SizedBox(height: RidgeSpace.m),
        RidgeFolds(key: ValueKey(far.length), [
          for (final alert in far)
            RidgeFold(
              title: alertTitle(alert),
              summary: alertPeriod(alert, now),
              icon: alertLook(alert).icon,
              color: context.rc.paint(alertLook(alert).hue).tone,
              child: AlertFacts(alert, now: now),
            ),
        ]),
      ],
    ];
  }

  /// The services Ridge asks anyway. What it hasn't asked isn't here.
  static const _asked = [
    (UctService.amathuba, 'Amathuba'),
    (UctService.mail, 'Mail'),
    (UctService.mobile, 'Timetable, results and fees'),
    (UctService.exams, 'Exam timetable'),
    (UctService.library, 'Library search'),
    (UctService.website, 'UCT’s website'),
  ];

  List<Widget> _seen(BuildContext context, {required bool first}) {
    final rows = <Widget>[], silent = <Widget>[];
    for (final (service, name) in _asked) {
      final (:answered, :failed, :errorPage) = Reach.instance.sighting(
        service.answersFrom,
      );
      if (answered == null && failed == null) continue;

      final down =
          failed != null && (answered == null || failed.isAfter(answered));
      final look = serviceLook(service);
      (down ? silent : rows).add(
        RidgeRow(
          icon: look.icon,
          color: context.rc.paint(look.hue).tone,
          title: name,
          subtitle: !down
              ? 'Answered Ridge'
              : errorPage
              ? 'Showed an error page'
              : 'Gave Ridge no answer',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (down) ...[
                Icon(
                  PhosphorIconsFill.warning,
                  size: 16,
                  color: context.rc.amber,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                clockTime(uctTime(down ? failed : answered!)),
                style: context.type.code.copyWith(color: context.rc.ink),
              ),
            ],
          ),
        ),
      );
    }
    return rows.isEmpty && silent.isEmpty
        ? const []
        : [
            RidgeSection('What Ridge has seen', first: first),
            RidgeGroup(children: [...silent, ...rows]),
          ];
  }

  /// What helps although the phone is offline. Nothing that may be missing.
  List<Widget> _saved(BuildContext context, {required bool first}) {
    final store = widget.store;
    return [
      RidgeSection('Works without a connection', first: first),
      RidgeGroup(
        children: [
          if (store.routes.isNotEmpty)
            RidgeRow(
              icon: PhosphorIconsDuotone.bus,
              color: context.rc.paint(RidgeHue.fynbos).tone,
              title: 'Jammie times',
              onTap: () => ridgePush<void>(context, ShuttlesPage(store: store)),
            ),
          RidgeRow(
            icon: PhosphorIconsDuotone.checkCircle,
            color: context.rc.paint(RidgeHue.kelp).tone,
            title: 'Your tasks',
            onTap: () => ridgePush<void>(context, TasksPage(store: store)),
          ),
          RidgeRow(
            icon: PhosphorIconsDuotone.shieldCheck,
            title: 'Emergency numbers',
            onTap: () =>
                ridgePush<void>(context, const SafetyPage(), modal: true),
          ),
        ],
      ),
    ];
  }

  /// What may be wrong on the student's own side, for somebody who can't get in.
  /// Without a connection only a guide that is saved helps, and a new password
  /// doesn't.
  List<Widget> _yours(BuildContext context, StatusView view) {
    final offline = view.phoneIsOffline;
    final guides = [
      if (!offline || _wifi.any((feed) => feed.value.valueOrNull != null))
        ('wifi', UctService.wifi, 'Set up the Wi-Fi again'),
      if (!offline) ('password', UctService.account, 'Reset your UCT password'),
    ];
    if (guides.isEmpty) return const [];
    return [
      const RidgeSection('Maybe it’s only you'),
      RidgeGroup(
        children: [
          for (final (id, service, title) in guides)
            RidgeRow(
              icon: serviceLook(service).icon,
              color: context.rc.paint(serviceLook(service).hue).tone,
              title: title,
              onTap: () => openPracticalGuide(context, widget.store, id),
            ),
        ],
      ),
    ];
  }

  List<Widget> _earlier(BuildContext context, StatusView view, DateTime now) {
    final all = view.earlier;
    if (all.isEmpty) return const [];
    final shown = _allEarlier ? all : all.take(3).toList();
    return [
      RidgeSection(
        'Earlier',
        action: all.length > 3 && !_allEarlier ? 'Show all' : null,
        onAction: () => setState(() => _allEarlier = true),
      ),
      RidgeGroup(
        children: [
          for (final alert in shown)
            AlertRow(alert, key: ValueKey(alert.page), now: now),
        ],
      ),
    ];
  }

  static List<GuideContact> _offices(GuideArticle? article) => mergeOffices([
    for (final office in article?.contacts ?? const <GuideContact>[])
      (office: office, publisher: 'IT service desk'),
  ]);
}
