import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/campus_info/library_hours.dart';
import '../../data/campus_info/open_libraries.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_refresh.dart';
import '../../ui/ridge_skeleton.dart';
import '../services/service_navigation.dart';
import 'opening_hours.dart';
import 'reading_room.dart';

/// Which library is open, until when, and if none is, which opens next. Each
/// library's weeks are beside it or behind it.
class LibraryHoursPage extends StatelessWidget {
  const LibraryHoursPage({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => RidgeListDetail(
    list: _AllLibraries(store: store),
    // On a tablet the first library's week is there at once.
    placeholder: ListenableBuilder(
      listenable: store.live.libraryHours,
      builder: (context, _) {
        final libraries = store.live.libraryHours.value.valueOrNull?.libraries;
        return libraries == null || libraries.isEmpty
            ? const RidgeEmpty(
                icon: PhosphorIconsDuotone.books,
                title: 'Choose a library',
                message: 'See its hours for the whole week.',
              )
            : LibraryWeekPage(
                store: store,
                id: libraries.first.id,
                name: libraries.first.name,
              );
      },
    ),
  );
}

/// Opens the week of the library that is certainly called [name], for a place
/// on the map or a branch in the catalogue. Opens all libraries when Ridge
/// cannot be sure which one it is.
Future<void> openLibraryHours(
  BuildContext context,
  CampusStore store, {
  String name = '',
}) async {
  final library = store.live.libraryHours.value.valueOrNull?.named(name);
  await ridgePush<void>(
    context,
    library == null
        ? LibraryHoursPage(store: store)
        : LibraryWeekPage(store: store, id: library.id, name: library.name),
  );
}

class _AllLibraries extends StatefulWidget {
  const _AllLibraries({required this.store});

  final CampusStore store;

  @override
  State<_AllLibraries> createState() => _AllLibrariesState();
}

class _AllLibrariesState extends State<_AllLibraries> {
  /// Null follows the clock: today, and once that is over the next day on
  /// which a library opens.
  DateTime? _chosen;

  @override
  Widget build(BuildContext context) {
    final feed = widget.store.live.libraryHours;
    final now = ClockScope.now(context);
    return LiveBuilder(
      feed: feed,
      builder: (context, state) {
        final hours = state.valueOrNull;
        final current = state is LiveCopy<LibraryHours> && state.isCurrent(now);
        final answer = hours != null && current
            ? LibrariesNow.of(hours, now)
            : null;
        final days = hours?.daysFromNow(now) ?? const <LibraryDays>[];
        final chosen = _chosen;
        final shown = chosen == null
            ? null
            : days.where((days) => days.contains(chosen)).firstOrNull;
        final day = shown ?? hours?.dayToShow(days, now);
        return Scaffold(
          body: RidgeRefresh(
            onRefresh: () => refreshLive(context, [feed]),
            child: CustomScrollView(
              key: const PageStorageKey('ridge-page-library-hours'),
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                ReadingRoomHeader(
                  name: answer == null ? '' : 'Library hours',
                  title: answer?.title ?? 'Library hours',
                  detail: answer?.detail ?? dayName(now, now),
                  open: answer?.isOpen ?? false,
                ),
                if (days.length > 1)
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _DayBar(
                      days: days,
                      day: day,
                      now: now,
                      gutters: ridgeGutters(context),
                      canvas: context.rc.canvas,
                      height:
                          60 +
                          (MediaQuery.textScalerOf(context).scale(16) - 16) *
                              1.5,
                      onChanged: (days) => setState(() => _chosen = days.first),
                    ),
                  ),
                SliverPadding(
                  padding: ridgeGutters(context),
                  sliver: SliverList.list(
                    children: ridgeCascade([
                      LiveMissingNote(feed, what: 'Library hours'),
                      if (state is LiveWaiting)
                        const RidgeLoadingCards(count: 3),
                      if (hours != null && day != null)
                        LibrariesOn(
                          key: ValueKey(day.first),
                          store: widget.store,
                          hours: hours,
                          days: day,
                          now: now,
                          current: current,
                        ),
                      const SizedBox(height: RidgeSpace.s),
                      LiveSourceLine(feed),
                    ]),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height:
                        RidgeSpace.xl + MediaQuery.paddingOf(context).bottom,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The days stay in reach while the libraries scroll.
class _DayBar extends SliverPersistentHeaderDelegate {
  const _DayBar({
    required this.days,
    required this.day,
    required this.now,
    required this.gutters,
    required this.canvas,
    required this.height,
    required this.onChanged,
  });

  final List<LibraryDays> days;
  final LibraryDays? day;
  final DateTime now;
  final EdgeInsets gutters;
  final Color canvas;
  final double height;
  final ValueChanged<LibraryDays> onChanged;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) =>
      ColoredBox(
        color: canvas,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          // From edge to edge, so that no day is cut at a margin.
          child: RidgeChipBar<LibraryDays>(
            value: day,
            values: {for (final days in days) days: days.label(now)},
            onChanged: onChanged,
            gutter: gutters.left,
            bleed: false,
          ),
        ),
      );

  @override
  bool shouldRebuild(_DayBar old) => true;
}

/// The libraries on one day, or why there are none.
class LibrariesOn extends StatelessWidget {
  const LibrariesOn({
    super.key,
    required this.store,
    required this.hours,
    required this.days,
    required this.now,
    required this.current,
  });

  final CampusStore store;
  final LibraryHours hours;
  final LibraryDays days;
  final DateTime now;

  /// Whether the hours are recent enough to say what is open now.
  final bool current;

  @override
  Widget build(BuildContext context) {
    if (days.closed) {
      return _Closed(hours.closureFrom(days.first), now: now, alone: true);
    }
    final day = days.first;
    final parts = libraryParts(hours, day, now: current ? now : null);
    final after = hours.closedAfter(day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, part) in parts.indexed) ...[
          if (part.title.isNotEmpty || index == 0)
            RidgeSection(
              part.title.isEmpty ? dayName(day, now) : part.title,
              first: index == 0,
            )
          else
            const SizedBox(height: RidgeSpace.m),
          _part(context, part, day),
        ],
        if (after != null) ...[
          const SizedBox(height: RidgeSpace.m),
          _Closed(after, now: now),
        ],
      ],
    );
  }

  Widget _part(BuildContext context, HoursPart part, DateTime day) {
    final selected = RidgeListDetail.selected(context);
    return HoursGroups([
      for (final group in part.groups)
        HoursGroupLines(
          hours: group.hours,
          quiet: part.quiet,
          names: [
            for (final library in group.places)
              () {
                // A room says which library it is in.
                final parent = library.parent;
                final notes = parent != null
                    ? ['In ${hours.place(parent)?.name}']
                    : roomsOpenLonger(
                        hours,
                        library,
                        day,
                        now: current ? now : null,
                      );
                return HoursName(
                  name: parent != null
                      ? library.name
                      : libraryRowName(library.name),
                  notes: notes,
                  spoken: [
                    library.name,
                    part.spoken(group),
                    ...notes,
                  ].join(', '),
                  selected: selected == library.id,
                  onTap: () => RidgeListDetail.open(
                    context,
                    LibraryWeekPage(
                      store: store,
                      id: library.id,
                      name: library.name,
                    ),
                    id: library.id,
                  ),
                );
              }(),
          ],
        ),
    ]);
  }
}

/// Days on which every library is closed, said once.
class _Closed extends StatelessWidget {
  const _Closed(this.closure, {required this.now, this.alone = false});

  final LibraryClosure closure;
  final DateTime now;

  /// Nothing else is shown.
  final bool alone;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: RidgeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (alone) ...[
            Text('All closed', style: context.type.figure(25)),
            const SizedBox(height: RidgeSpace.xs),
          ],
          Text(
            alone ? closureDays(closure, now) : closedWords(closure, now),
            style: context.type.lead,
          ),
          Text(
            reopeningWords(closure, now, libraries: true),
            style: context.type.meta,
          ),
        ],
      ),
    ),
  );
}

/// One library, or a room inside one: whether it is open, and week after week
/// as far as UCT has published it.
class LibraryWeekPage extends StatelessWidget {
  const LibraryWeekPage({
    super.key,
    required this.store,
    required this.id,
    required this.name,
  });

  final CampusStore store;
  final int id;

  /// Shown while the hours are on their way.
  final String name;

  @override
  Widget build(BuildContext context) {
    final feed = store.live.libraryHours;
    final now = ClockScope.now(context);
    return LiveBuilder(
      feed: feed,
      builder: (context, state) {
        final hours = state.valueOrNull;
        final place = hours?.place(id);
        final parent = place?.parent;
        final current = state is LiveCopy<LibraryHours> && state.isCurrent(now);
        return RidgePage(
          title: place?.name ?? name,
          subtitle: parent == null ? null : 'In ${hours!.place(parent)?.name}',
          scrollKey: 'library-$id',
          onRefresh: () => refreshLive(context, [feed]),
          children: [
            LiveMissingNote(feed, what: 'Library hours'),
            if (state is LiveWaiting) const RidgeLoadingCards(),
            if (hours != null && place == null)
              const RidgeEmpty(
                compact: true,
                title: 'No longer listed',
                message:
                    'UCT Libraries gives no hours for this place any more.',
              ),
            if (hours != null && place != null)
              ..._content(context, hours, place, now, current),
            LiveSourceLine(feed),
          ],
        );
      },
    );
  }

  List<Widget> _content(
    BuildContext context,
    LibraryHours hours,
    LibraryPlace place,
    DateTime now,
    bool current,
  ) {
    final today = DateTime.utc(now.year, now.month, now.day);
    final status = place.at(now);
    final spaces = hours.spacesIn(place).toList();
    final hoursToday = place.on(today);
    final (answer, detail) = switch (status) {
      _ when !current => (
        hoursWords(hoursToday),
        'Today, from the last hours Ridge got',
      ),
      LibraryOpen() => (
        openUntil(status, now),
        // After midnight it is still the night of yesterday.
        hoursToday == null || hoursToday.isAllDay
            ? ''
            : 'Today ${hoursWords(hoursToday)}',
      ),
      LibraryClosed(:final opens?) => (
        'Closed',
        'Opens ${openingWords(opens, now)}',
      ),
      LibraryClosed() => ('Closed', 'UCT hasn’t said when it opens again.'),
      _ when place.unread => (
        'No hours for today',
        'Ridge can’t read this library’s hours. Its own page has them.',
      ),
      LibraryUnknown(:final wording?) => (wording, 'Today, in UCT’s own words'),
      LibraryUnknown() => (
        'No hours for today',
        'UCT hasn’t given any for this library.',
      ),
    };
    final closure = place.closure(today);
    final weeks = libraryWeeks(place, now);
    final every = [for (final week in weeks) ..._lines(week, now)];
    return [
      Semantics(
        liveRegion: true,
        child: RidgeCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(answer, style: context.type.figure(25)),
              if (detail.isNotEmpty) ...[
                const SizedBox(height: RidgeSpace.xs),
                Text(detail, style: context.type.lead),
              ],
              if (closure != null) ...[
                const SizedBox(height: RidgeSpace.s),
                Text(closureWords(closure, now), style: context.type.meta),
              ],
            ],
          ),
        ),
      ),
      for (final week in weeks) ...[
        _weekHeading(context, week.title(now), week.dates(now)),
        RidgeCard(
          padding: const EdgeInsets.symmetric(
            horizontal: RidgeSpace.l,
            vertical: RidgeSpace.xs,
          ),
          child: HoursTable(_lines(week, now), alongside: every),
        ),
      ],
      if (spaces.isNotEmpty) ...[
        const RidgeSection('Rooms inside, today'),
        RidgeGroup(
          inset: RidgeSpace.l,
          children: [
            for (final room in spaces)
              RidgeRow(
                title: room.name,
                subtitle: switch (room.at(now)) {
                  _ when !current => hoursWords(room.on(today)),
                  final LibraryOpen status => openUntil(status, now),
                  final status => statusWords(status, now),
                },
                onTap: () => RidgeListDetail.open(
                  context,
                  LibraryWeekPage(store: store, id: room.id, name: room.name),
                  id: room.id,
                ),
              ),
          ],
        ),
      ],
      if (place.page case final page?) ...[
        const SizedBox(height: RidgeSpace.l),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: RidgeButton(
            label: 'Open the library’s page',
            icon: PhosphorIconsRegular.books,
            variant: RidgeButtonStyle.tonal,
            onPressed: () =>
                openServiceLink(context, store, '$page', title: place.name),
          ),
        ),
      ],
    ];
  }

  /// Large text leaves no room for both side by side.
  Widget _weekHeading(BuildContext context, String title, String dates) {
    if (dates.isEmpty) return RidgeSection(title);
    return MediaQuery.textScalerOf(context).scale(10) > 14
        ? RidgeSection('$title, $dates')
        : RidgeSection(title, trailing: Text(dates, style: context.type.meta));
  }

  List<HoursLine> _lines(HoursWeek week, DateTime now) => [
    for (final row in week.rows)
      HoursLine(
        row.days,
        switch (row.hours) {
          DayHours(:final spans) when spans.length > 1 =>
            spans.map(spanWords).join('\n'),
          final hours => hoursWords(hours),
        },
        words: row.hours?.spans.isEmpty ?? true,
        note:
            daysFrom(now, week.monday) <= 0 &&
                row.from <= now.weekday &&
                row.to >= now.weekday
            ? row.from == row.to
                  ? 'Today'
                  : 'Today is ${campusDays[now.weekday - 1]}'
            : null,
      ),
  ];
}
