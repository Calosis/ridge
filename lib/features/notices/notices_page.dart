import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/freshness.dart';
import '../../data/trouble.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../amathuba/amathuba_page.dart';
import '../amathuba/amathuba_updates_page.dart';
import '../student/alert_notification_settings.dart';
import '../student/service_states.dart';
import '../status/status_notice.dart';
import '../student/student_login_page.dart';
import 'notice_row.dart';
import 'notices_feed.dart';
import 'open_notice.dart';
import 'ridge_notice.dart';

enum _Show {
  all('All'),
  unread('Unread'),
  uct('UCT', NoticeSource.uct),
  amathuba('Amathuba', NoticeSource.amathuba),
  jammie('Jammie', NoticeSource.jammie);

  const _Show(this.label, [this.source]);

  final String label;
  final NoticeSource? source;
}

/// The one inbox: what UCT sends, course announcements and marks, work past its
/// deadline, and what is printed on the Jammie timetables.
class NoticesPage extends StatefulWidget {
  const NoticesPage({super.key, required this.store, this.openId});

  final CampusStore store;

  /// A notice to open at once, by its code at UCT. From a notification.
  final String? openId;

  @override
  State<NoticesPage> createState() => _NoticesPageState();
}

class _NoticesPageState extends State<NoticesPage> {
  /// Inside the list, where [RidgeListDetail] opens things beside it.
  final _list = GlobalKey();
  _Show show = _Show.all;

  /// Unread at some moment of this visit. These keep their place.
  final _fresh = <String>{};
  bool _marking = false;

  /// Asking UCT whether the last session still holds.
  bool _restoring = false;

  NoticesFeed get feed => widget.store.notices;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final portal = widget.store.studentPortal;
    if (!portal.authenticated) {
      _restoring = true;
      await portal.restore();
      if (!mounted) return;
      setState(() => _restoring = false);
    }
    await feed.refresh();
    final id = widget.openId;
    if (!mounted || id == null || !portal.authenticated) return;

    // Unless the student has already gone somewhere from here.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final list = _list.currentContext;
    final notice = feed.find(id);
    if (notice != null && list != null && list.mounted) {
      openNotice(list, widget.store, notice);
    } else if (feed.stateOf(NoticeSource.uct) == NoticeSourceState.ready) {
      showRidgeToast(context, 'That notice is no longer in your UCT inbox.');
    }
  }

  /// For a student who wants to know now. An empty page says itself what is
  /// wrong.
  Future<void> _refresh() async {
    await feed.refresh(force: true);
    if (!mounted || feed.summary.silent.isEmpty || feed.all.isEmpty) return;
    showRidgeTrouble(context, _trouble, who: _silent.label, onRetry: _refresh);
  }

  /// Who did not answer, UCT first.
  NoticeSource get _silent => feed.summary.silent.contains(NoticeSource.uct)
      ? NoticeSource.uct
      : NoticeSource.amathuba;

  Object get _trouble => feed.trouble(_silent) ?? Trouble.noAnswer;

  void _signIn() =>
      unawaited(StudentLoginPage.open(context, widget.store.studentPortal));

  Future<void> _markRead(RidgeNotice notice) async {
    try {
      await feed.markRead(notice);
    } catch (error) {
      if (mounted) {
        showRidgeToast(context, undoneWords('Not marked as read', error));
      }
    }
  }

  Future<void> _markAll(List<RidgeNotice> notices) async {
    setState(() => _marking = true);
    final failed = await feed.markAllRead(notices);
    if (!mounted) return;
    setState(() => _marking = false);
    if (failed > 0) {
      showRidgeToast(
        context,
        failed == 1
            ? 'One notice isn’t marked as read yet.'
            : '$failed notices aren’t marked as read yet.',
        action: 'Try again',
        onAction: () => _markAll([
          for (final notice in feed.all)
            if (notice.unread && notices.any((other) => other.id == notice.id))
              notice,
        ]),
      );
    }
  }

  bool _isFresh(RidgeNotice notice) => _fresh.contains(notice.id);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([feed, widget.store.studentPortal]),
    builder: (context, _) {
      for (final notice in feed.all) {
        if (notice.unread) _fresh.add(notice.id);
      }
      return RidgeListDetail(
        placeholder: const Center(
          child: RidgeEmpty(
            title: 'Nothing open',
            message: 'Choose a notice to read it here.',
          ),
        ),
        list: Builder(key: _list, builder: _page),
      );
    },
  );

  Widget _page(BuildContext context) {
    final all = feed.all;
    final sources = {for (final notice in all) notice.source};
    final unread = all.where((notice) => notice.unread).length;
    // A filter whose notices are gone leaves with them.
    final filter = show.source == null || sources.contains(show.source)
        ? show
        : _Show.all;
    final shown = [
      for (final notice in all)
        if (switch (filter) {
          _Show.all => true,
          _Show.unread => _isFresh(notice),
          _ => notice.source == filter.source,
        })
          notice,
    ];
    final open = shown.where((notice) => notice.unread).toList();
    final loading =
        _restoring ||
        [
          NoticeSource.uct,
          NoticeSource.amathuba,
        ].any((source) => feed.stateOf(source) == NoticeSourceState.loading);
    final counts = feed.summary.bySource;

    return RidgePage(
      title: 'Notices',
      subtitle: unread > 0
          ? '$unread new'
          : loading ||
                all.isEmpty ||
                feed.summary.silent.isNotEmpty ||
                !widget.store.studentPortal.authenticated
          ? null
          : 'All read',
      actions: [
        if (open.isNotEmpty || _marking)
          RidgeRoundButton(
            icon: PhosphorIconsRegular.checks,
            label: filter == _Show.all || filter == _Show.unread
                ? 'Mark all as read'
                : 'Mark all from ${filter.label} as read',
            onTap: _marking ? null : () => _markAll(open),
          ),
        RidgeRoundButton(
          icon: PhosphorIconsRegular.arrowClockwise,
          label: 'Refresh notices',
          onTap: feed.refreshing ? null : _refresh,
        ),
      ],
      onRefresh: _refresh,
      refreshing: feed.refreshing && all.isNotEmpty,
      refreshLabel: 'Checking for notices',
      pinned: sources.length > 1 || filter == _Show.unread
          ? RidgeChipBar<_Show>(
              value: filter,
              values: {
                for (final value in _Show.values)
                  if (value.source == null || sources.contains(value.source))
                    value: value.label,
              },
              counts: {
                _Show.unread: unread,
                for (final value in _Show.values) value: ?counts[value.source],
              },
              onChanged: (value) => setState(() {
                show = value;
                _fresh.clear();
              }),
            )
          : null,
      slivers: [
        ..._notes(context),
        if (shown.isNotEmpty)
          _days(context, shown)
        else if (loading)
          _padded(context, const [DatedRowsSkeleton()])
        else if (_nothing(filter) case final nothing?)
          _padded(context, [nothing], top: RidgeSpace.s),
        if (shown.isNotEmpty && !_never)
          _padded(context, [
            RidgeUpdated(
              _readAt,
              goodFor: GoodFor.days,
              loading: feed.refreshing,
              onRetry: _refresh,
            ),
          ], top: RidgeSpace.m),
        _padded(context, _end(context, shown.isEmpty)),
      ],
    );
  }

  Widget _padded(
    BuildContext context,
    List<Widget> children, {
    double top = 0,
  }) => SliverPadding(
    padding: ridgeGutters(context).copyWith(top: top),
    sliver: SliverList.list(children: children),
  );

  Widget _days(BuildContext context, List<RidgeNotice> notices) {
    final days = noticeDays(notices, ClockScope.now(context), fresh: _isFresh);
    final selected = RidgeListDetail.selected(context);
    return SliverPadding(
      padding: ridgeGutters(context),
      sliver: SliverList.builder(
        itemCount: days.length,
        itemBuilder: (context, index) => RidgeEntrance(
          key: ValueKey(days[index].title),
          order: index,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RidgeSection(days[index].title, first: index == 0),
              RidgeGroup(
                inset: NoticeRow.inset,
                children: [
                  for (final notice in days[index].notices)
                    NoticeRow(
                      notice,
                      key: ValueKey(notice.id),
                      selected: notice.id == selected,
                      onTap: () => openNotice(context, widget.store, notice),
                      onRead: notice.unread ? () => _markRead(notice) : null,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// What is missing from this list, and why. Never a reason to call it empty.
  List<Widget> _notes(BuildContext context) => [
    _padded(context, [StatusNotice(store: widget.store)]),
    if (feed.stateOf(NoticeSource.uct) == NoticeSourceState.ended)
      _padded(context, [
        Padding(
          padding: const EdgeInsets.only(bottom: RidgeSpace.m),
          child: RidgeSignIn.section(
            ended: true,
            message: 'Sign in again to see what UCT sends you.',
            onSignIn: _signIn,
          ),
        ),
      ], top: RidgeSpace.s),
    if (feed.all.isNotEmpty && _never)
      _padded(context, [
        Padding(
          padding: const EdgeInsets.only(bottom: RidgeSpace.m),
          child: RidgeNote(
            '${feed.summary.silentWords}, so some may be missing here.',
            action: 'Try again',
            onAction: feed.refreshing ? null : _refresh,
          ),
        ),
      ], top: RidgeSpace.s),
  ];

  /// Whether nothing has come yet from somebody who did not answer.
  bool get _never =>
      feed.summary.silent.any((source) => feed.checkedAt(source) == null);

  /// When the older half of this list was read.
  DateTime? get _readAt {
    final times = [
      for (final source in const [NoticeSource.uct, NoticeSource.amathuba])
        ?feed.checkedAt(source),
    ];
    return times.isEmpty ? null : times.reduce((a, b) => a.isBefore(b) ? a : b);
  }

  bool get _visitor =>
      !_restoring &&
      feed.stateOf(NoticeSource.uct) == NoticeSourceState.signedOut;

  Widget? _nothing(_Show filter) {
    if (feed.summary.silent.isNotEmpty) {
      return RidgeTrouble(
        _trouble,
        what: 'your notices',
        who: _silent.label,
        onRetry: feed.refreshing ? null : _refresh,
      );
    }
    if (_visitor) {
      return RidgeSignIn(
        title: 'See what UCT sends you',
        scene: DeskScene.notices,
        gives: const [
          RidgeBenefit(
            PhosphorIconsDuotone.megaphoneSimple,
            'Messages from UCT, day by day',
            RidgeHue.atlantic,
          ),
          RidgeBenefit(
            PhosphorIconsDuotone.houseSimple,
            'New ones show on Home too',
            RidgeHue.fynbos,
          ),
        ],
        onSignIn: _signIn,
      );
    }
    if (!widget.store.studentPortal.authenticated) return null;
    return filter == _Show.unread
        ? const RidgeEmpty(
            title: 'You have read everything',
            message: 'Earlier notices are under All.',
          )
        : const RidgeEmpty(
            title: 'No notices',
            message: 'What UCT and your courses send you shows up here.',
          );
  }

  /// After the last notice: what is not in this list, and how to be told about
  /// the next one.
  List<Widget> _end(BuildContext context, bool empty) {
    final amathuba = feed.stateOf(NoticeSource.amathuba);
    return [
      const SizedBox(height: RidgeSpace.xl),
      if (_visitor && !(empty && feed.summary.silent.isEmpty))
        Padding(
          padding: const EdgeInsets.only(bottom: RidgeSpace.m),
          child: RidgeSignIn.section(
            title: 'See what UCT sends you',
            scene: DeskScene.notices,
            onSignIn: _signIn,
          ),
        ),
      if (!_visitor || amathuba != NoticeSourceState.signedOut)
        RidgeGroup(
          children: [
            amathuba == NoticeSourceState.signedOut
                ? RidgeRow(
                    title: 'Announcements and marks',
                    subtitle: 'Sign in to Amathuba to see them here too',
                    icon: PhosphorIconsDuotone.graduationCap,
                    color: context.rc.link,
                    onTap: () =>
                        ridgePush(context, AmathubaPage(store: widget.store)),
                  )
                : RidgeRow(
                    title: 'Everything new in your courses',
                    subtitle: 'New files, quizzes and changes in Amathuba',
                    icon: PhosphorIconsDuotone.graduationCap,
                    color: context.rc.link,
                    onTap: () => ridgePush(
                      context,
                      AmathubaUpdatesPage(client: feed.amathuba),
                    ),
                  ),
          ],
        ),
      if (!_visitor) ...[
        const SizedBox(height: RidgeSpace.m),
        AlertNotificationSettings(
          portal: widget.store.studentPortal,
          watch: feed.watch,
          offerSignIn: false,
        ),
      ],
    ];
  }
}
