import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/campus_events.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/campus_info/library_hours.dart';
import '../../data/campus_info/open_libraries.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import 'academic_dates_page.dart';
import 'campus_event_page.dart';
import 'campus_events_page.dart';
import 'computer_labs_page.dart';
import 'event_line.dart';
import 'library_hours_page.dart';
import 'wellness_page.dart';
import 'year_chapter_card.dart';

/// "What's on": the libraries today, the next events, and where the academic
/// year is. Each part opens a page with all of it.
class CampusInfoPage extends StatelessWidget {
  const CampusInfoPage({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final live = store.live;
    final now = ClockScope.now(context);
    return RidgePage(
      title: 'What’s on',
      subtitle: dayName(now, now),
      maxWidth: RidgeSpace.maxWide,
      onRefresh: () => refreshLive(context, [
        live.libraryHours,
        live.events,
        live.terms,
        live.academicDays,
      ]),
      children: [
        RidgeColumns(
          flow: true,
          minWidth: 340,
          maxColumns: 2,
          gap: RidgeSpace.xl,
          // Instead of the space above each heading, so that columns start level.
          runGap: 20,
          children: [
            _Libraries(store: store),
            _Events(store: store),
            _Dates(store: store),
            _Rooms(store: store),
          ],
        ),
      ],
    );
  }
}

class _Libraries extends StatelessWidget {
  const _Libraries({required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final feed = store.live.libraryHours;
    final now = ClockScope.now(context);
    return LiveBuilder(
      feed: feed,
      builder: (context, state) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RidgeSection(
            'Libraries',
            first: true,
            action: 'All hours',
            onAction: () => ridgePush(context, LibraryHoursPage(store: store)),
          ),
          if (state is LiveWaiting) const RidgeLoadingCards(count: 2),
          if (state case final LiveCopy<LibraryHours> copy)
            _answer(context, copy, now),
          LiveMissingNote(feed, what: 'Library hours'),
          LiveSourceLine(feed),
        ],
      ),
    );
  }

  /// Whether one is open, and until when. The rest is a tap away.
  Widget _answer(
    BuildContext context,
    LiveCopy<LibraryHours> copy,
    DateTime now,
  ) {
    final current = copy.isCurrent(now);
    final answer = LibrariesNow.of(copy.value, now);
    return RidgeCard(
      onTap: () => ridgePush(context, LibraryHoursPage(store: store)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            current ? answer.title : 'Opening hours',
            style: context.type.figure(25),
          ),
          const SizedBox(height: RidgeSpace.xs),
          Text(
            current ? answer.detail : 'The last hours UCT gave',
            style: context.type.meta,
          ),
        ],
      ),
    );
  }
}

class _Events extends StatelessWidget {
  const _Events({required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final feed = store.live.events;
    final now = ClockScope.now(context);
    final today = DateTime.utc(now.year, now.month, now.day);
    return LiveBuilder(
      feed: feed,
      builder: (context, state) {
        final ahead = [
          for (final event
              in state.valueOrNull?.events ?? const <CampusEvent>[])
            if (!event.first.isBefore(today)) event,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RidgeSection(
              'Coming up',
              first: true,
              action: 'All events',
              onAction: () =>
                  ridgePush(context, CampusEventsPage(store: store)),
            ),
            if (state is LiveWaiting) const RidgeLoadingCards(count: 2),
            if (ahead.isNotEmpty) ...[
              _NextEvent(store: store, event: ahead.first, now: now),
              EventLines(
                store: store,
                events: ahead.skip(1).take(3),
                now: now,
                month: true,
              ),
            ] else if (state is LiveCopy)
              const RidgeCard(child: Text('Nothing new in UCT’s calendar.')),
            LiveMissingNote(feed, what: 'Events'),
            LiveSourceLine(feed),
          ],
        );
      },
    );
  }
}

/// The first event ahead, as its own poster.
class _NextEvent extends StatelessWidget {
  const _NextEvent({
    required this.store,
    required this.event,
    required this.now,
  });

  final CampusStore store;
  final CampusEvent event;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final paint = context.rc.paint(RidgeHue.protea);
    final when = switch (eventWhen(event, now)) {
      '' => eventDay(event.first, now),
      final words => words,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: RidgeSpace.m),
      child: RidgeCover(
        paint: paint,
        seed: event.title,
        semanticLabel: [
          event.title,
          dayName(event.first, now),
          when,
        ].join(', '),
        onTap: () =>
            ridgePush(context, CampusEventPage(store: store, event: event)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EventDate(event.first),
            const SizedBox(height: RidgeSpace.xl),
            Text(
              event.title,
              style: context.type.heading.copyWith(color: paint.onSolid),
            ),
            const SizedBox(height: RidgeSpace.xs),
            Text(
              when,
              style: context.type.meta.copyWith(color: paint.onSolid2),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dates extends StatelessWidget {
  const _Dates({required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final live = store.live;
    final now = ClockScope.now(context);
    void open() => ridgePush(context, AcademicDatesPage(store: store));
    return LiveBuilder(
      feed: live.terms,
      builder: (context, terms) => LiveBuilder(
        feed: live.academicDays,
        builder: (context, days) {
          final year = live.academicYear;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RidgeSection(
                'The academic year',
                first: true,
                action: 'All dates',
                onAction: open,
              ),
              if (year == null && (terms is LiveWaiting || days is LiveWaiting))
                const RidgeLoadingCards(),
              if (year != null) YearNowCard(year: year, now: now, onTap: open),
              if (year == null) LiveMissingNote(live.terms, what: 'Term dates'),
              LiveSourceLine(live.terms),
              if (terms is! LiveCopy) LiveSourceLine(live.academicDays),
            ],
          );
        },
      ),
    );
  }
}

class _Rooms extends StatelessWidget {
  const _Rooms({required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const RidgeSection('Rooms and services', first: true),
      RidgeGroup(
        children: [
          RidgeRow(
            icon: PhosphorIconsDuotone.desktop,
            color: context.rc.erica,
            title: 'Computer labs',
            onTap: () => ridgePush(context, ComputerLabsPage(store: store)),
          ),
          RidgeRow(
            icon: PhosphorIconsDuotone.heartbeat,
            color: context.rc.fynbos,
            title: 'Wellness and gym',
            onTap: () => ridgePush(context, WellnessPage(store: store)),
          ),
        ],
      ),
    ],
  );
}
