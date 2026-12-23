import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/campus_events.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/live/live.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_skeleton.dart';
import 'event_line.dart';

/// What is on, from UCT's events calendar and from UCT Libraries.
class CampusEventsPage extends StatelessWidget {
  const CampusEventsPage({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => RidgeListDetail(
    list: _Programme(store: store),
    placeholder: const RidgeEmpty(
      icon: PhosphorIconsDuotone.ticket,
      title: 'Choose an event',
      message: 'See when and where it is, and how to join.',
    ),
  );
}

/// The filters that are not one of UCT's own kinds.
const _all = 0, _libraries = -1;

class _Programme extends StatefulWidget {
  const _Programme({required this.store});

  final CampusStore store;

  @override
  State<_Programme> createState() => _ProgrammeState();
}

class _ProgrammeState extends State<_Programme> {
  static const _fewRunning = 3;

  int _shown = _all;
  bool _allRunning = false;

  /// What the chosen filter is made of. Each has a source line of its own.
  List<LiveFeed<EventList>> _feeds(List<EventKind> kinds) {
    final live = widget.store.live;
    final kind = kinds.where((kind) => kind.id == _shown).firstOrNull;
    return switch (_shown) {
      _libraries => [live.libraryEvents],
      _ when kind != null => [live.feed(eventsOfKind(kind))],
      _ => [live.events, live.libraryEvents],
    };
  }

  @override
  Widget build(BuildContext context) => LiveBuilder(
    feed: widget.store.live.events,
    builder: (context, state) {
      final kinds = state.valueOrNull?.kinds ?? const <EventKind>[];
      final feeds = _feeds(kinds);
      Widget build(BuildContext context, List<LiveState<EventList>> states) =>
          _page(context, kinds, feeds, states);
      return LiveBuilder(
        key: ValueKey(feeds.first.source.id),
        feed: feeds.first,
        builder: (context, first) => feeds.length == 1
            ? build(context, [first])
            : LiveBuilder(
                feed: feeds.last,
                builder: (context, second) => build(context, [first, second]),
              ),
      );
    },
  );

  Widget _page(
    BuildContext context,
    List<EventKind> kinds,
    List<LiveFeed<EventList>> feeds,
    List<LiveState<EventList>> states,
  ) {
    final now = ClockScope.now(context);
    final lists = [for (final state in states) ?state.valueOrNull];
    final events =
        [
          for (final list in lists)
            for (final event in list.events)
              if (!event.isOver(now)) event,
        ]..sort((a, b) {
          final day = a.first.compareTo(b.first);
          return day != 0
              ? day
              : (a.start ?? a.first).compareTo(b.start ?? b.first);
        });
    final today = DateTime.utc(now.year, now.month, now.day);
    final running =
        events.where((event) => event.first.isBefore(today)).toList()
          ..sort((a, b) => a.last.compareTo(b.last));
    final folds = !_allRunning && running.length > _fewRunning + 1;
    final months = <DateTime, List<CampusEvent>>{};
    for (final event in events) {
      if (event.first.isBefore(today)) continue;
      (months[DateTime.utc(event.first.year, event.first.month)] ??= []).add(
        event,
      );
    }
    final waiting = states.any((state) => state is LiveWaiting);
    return RidgePage(
      title: 'Events',
      onRefresh: () => refreshLive(context, feeds),
      pinned: RidgeChipBar<int>(
        value: _shown,
        values: {
          _all: 'All',
          _libraries: 'Libraries',
          for (final kind in kinds) kind.id: kind.name,
        },
        onChanged: (shown) => setState(() {
          _shown = shown;
          _allRunning = false;
        }),
      ),
      children: [
        for (final MapEntry(key: month, value: events) in months.entries) ...[
          RidgeSection(
            '${campusMonths[month.month - 1]}'
            '${month.year == now.year ? '' : ' ${month.year}'}',
            first: month == months.keys.first,
          ),
          EventLines(store: widget.store, events: events, now: now),
        ],
        if (running.isNotEmpty) ...[
          RidgeSection('Already on', first: months.isEmpty),
          EventLines(
            store: widget.store,
            events: folds ? running.take(_fewRunning) : running,
            now: now,
            running: true,
          ),
          if (folds)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RidgeButton(
                label: 'Show all ${running.length}',
                variant: RidgeButtonStyle.quiet,
                small: true,
                onPressed: () => setState(() => _allRunning = true),
              ),
            ),
        ],
        if (events.isEmpty && waiting) const RidgeLoadingCards(count: 3),
        if (events.isEmpty && !waiting && lists.isNotEmpty)
          const RidgeEmpty(
            title: 'Nothing coming up',
            message: 'UCT has nothing like this in its calendar right now.',
          ),
        for (final (index, feed) in feeds.indexed) ...[
          LiveMissingNote(
            feed,
            what: index == 0 && _shown != _libraries
                ? 'Events'
                : 'Library events',
          ),
          LiveSourceLine(feed),
        ],
        if (lists.any((list) => list.hasMore))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RidgeButton(
              label: 'Later events on UCT’s calendar',
              icon: linkLeaves(feeds.first.source.official)
                  ? PhosphorIconsRegular.arrowUpRight
                  : PhosphorIconsRegular.globeSimple,
              variant: RidgeButtonStyle.tonal,
              onPressed: () =>
                  openLink(context, '${feeds.first.source.official}'),
            ),
          ),
      ],
    );
  }
}
