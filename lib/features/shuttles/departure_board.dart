import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/live/official_pages.dart';
import '../../core/campus_clock.dart' show campusMonths;
import '../../data/shuttles/shuttle_departures.dart';
import '../../data/shuttles/shuttle_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import 'jammie_notes.dart';
import 'next_jammie.dart';
import 'shuttle_components.dart';

/// The student's stop, answered: the next bus in full, then the ones after it.
class DepartureBoard extends StatelessWidget {
  const DepartureBoard({
    super.key,
    required this.store,
    required this.board,
    required this.now,
    required this.onOpen,
    required this.onDay,
    required this.onStop,
    this.beside,
    this.isOpen,
  });

  static const _following = 3;

  final CampusStore store;
  final JammieBoard board;
  final DateTime now;
  final ValueChanged<JammieTrip> onOpen;

  /// Whether a trip is open beside the board.
  final bool Function(JammieTrip trip)? isOpen;

  /// Opens every departure of the board's day.
  final VoidCallback onDay;

  /// See [JammieBoard.beside].
  final JammieTrip? beside;

  /// Changes to another stop.
  final ValueChanged<String> onStop;

  @override
  Widget build(BuildContext context) {
    final notes = JammieDayNotes(day: board.day, holiday: board.holiday);
    if (board.trips.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          notes,
          if (beside case final beside?)
            Padding(
              padding: const EdgeInsets.only(bottom: RidgeSpace.m),
              child: RidgeNote(
                _nextBeside(beside),
                action: 'Change to ${shuttleStopName(beside.stopId)}',
                onAction: () => onStop(beside.stopId),
              ),
            ),
          _NothingPublished(store: store, board: board, now: now),
        ],
      );
    }

    final after = board.trips.skip(1).toList();
    final unsaid = {
      for (final route in [...board.unlistedToday, ...board.unlisted])
        route.id: route,
    }.values.toList();
    final note = [
      if (!board.today)
        '${board.ranToday
                ? board.unlistedToday.isEmpty
                      ? 'Today’s last bus has gone'
                      : 'The last bus that UCT lists for today has gone'
                : board.unlistedToday.isNotEmpty
                ? 'Today is a public holiday'
                : board.servedToday
                ? 'UCT has no times from here today'
                : 'Ridge has no times from here today'}. '
            'This is ${jammieDayName(board.day, now).toLowerCase() == 'tomorrow' ? 'tomorrow' : jammieDayName(board.day, now)}’s first.',
      if (board.holiday) 'Public holiday times.',
      if (unsaid.isNotEmpty) jammieUnsaid(unsaid),
      if (beside case final beside?) _nextBeside(beside),
    ].join(' ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.m),
            child: RidgeNote(
              note,
              action: beside == null
                  ? null
                  : 'Change to ${shuttleStopName(beside!.stopId)}',
              onAction: () => onStop(beside!.stopId),
            ),
          ),
        notes,
        RidgeColumns(
          maxColumns: 2,
          minWidth: jammieColumn,
          gap: RidgeSpace.xl,
          runGap: RidgeSpace.m,
          children: [
            NextBusCover(
              trip: board.trips.first,
              now: now,
              onTap: () => onOpen(board.trips.first),
            ),
            RidgeCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final trip in after.take(_following)) ...[
                    DepartureRow(
                      key: ValueKey((trip.route.id, trip.at, trip.destination)),
                      trip: trip,
                      now: now,
                      selected: isOpen?.call(trip) ?? false,
                      onTap: () => onOpen(trip),
                    ),
                    const JammieRule(),
                  ],
                  RidgePress(
                    onTap: onDay,
                    depth: .985,
                    child: SizedBox(
                      height: 50,
                      child: Center(
                        child: Text(
                          'All times ${_onDay(board.day, now)}',
                          style: context.type.label.copyWith(
                            color: context.rc.link,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        JammieFromPdf(board.trips.expand((trip) => trip.routes)),
        JammieLeftOut(
          store: store,
          routes: board.outOfPeriod,
          day: board.day,
          now: now,
        ),
      ],
    );
  }
}

String _nextBeside(JammieTrip beside) =>
    'From ${shuttleStopName(beside.stopId)} the next one leaves at '
    '${beside.time} today.';

/// "today", "tomorrow" or "on Monday".
String _onDay(DateTime day, DateTime now) => switch (jammieDayName(day, now)) {
  'Today' => 'today',
  'Tomorrow' => 'tomorrow',
  final weekday => 'on $weekday',
};

/// One later departure: when, which route, where to, and how long.
class DepartureRow extends StatelessWidget {
  const DepartureRow({
    super.key,
    required this.trip,
    required this.now,
    required this.onTap,
    this.gone = false,
    this.selected = false,
  });

  final JammieTrip trip;
  final DateTime now;
  final VoidCallback onTap;

  /// Left earlier today.
  final bool gone;

  /// Open beside the board.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        return _row(context, roomy: box.maxWidth / scale >= 290);
      },
    );
  }

  Widget _row(BuildContext context, {required bool roomy}) {
    final scaler = MediaQuery.textScalerOf(context);
    final ink = gone ? context.rc.ink3 : null;
    final wait = gone
        ? 'Gone'
        : shuttleDay(trip.at) == shuttleDay(now)
        ? jammieWait(jammieMinutes(trip.at, now))
        : null;
    final waitText = wait == null
        ? null
        : JammieTicker(
            wait,
            style: context.type.code.copyWith(color: ink ?? context.rc.ink2),
          );
    final time = Text(
      trip.time,
      softWrap: false,
      style: context.type.figure(20, tabular: true).copyWith(color: ink),
    );
    final badge = ShuttleRouteBadge(trip.numbers, size: 30);
    final where = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          jammieHeading(trip),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: context.type.lead.copyWith(color: ink),
        ),
        Text(
          jammieWay(trip),
          maxLines: roomy && trip.goesOnTo.isEmpty && trip.arrivalTimed ? 1 : 3,
          overflow: TextOverflow.ellipsis,
          style: context.type.meta,
        ),
      ],
    );
    return MergeSemantics(
      child: RidgePress(
        onTap: onTap,
        depth: .985,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          color: selected ? context.rc.neutralFill : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: roomy
                ? Row(
                    children: [
                      SizedBox(width: scaler.scale(56), child: time),
                      const SizedBox(width: 6),
                      badge,
                      const SizedBox(width: 12),
                      Expanded(child: where),
                      if (waitText != null) ...[
                        const SizedBox(width: 10),
                        waitText,
                      ],
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          badge,
                          const SizedBox(width: 10),
                          time,
                          const SizedBox(width: 10),
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: waitText,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      where,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _NothingPublished extends StatelessWidget {
  const _NothingPublished({
    required this.store,
    required this.board,
    required this.now,
  });

  final CampusStore store;
  final JammieBoard board;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    // Whatever Ridge could not read may well stop here.
    final newer = jammieUnread(
      store.routes,
      JammieAdviceScope.sheets(context),
      board.day,
    );
    final ended = board.outOfPeriod.isNotEmpty || newer.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeCard(
          child: RidgeEmpty(
            compact: true,
            title: ended
                ? newer.isEmpty
                      ? 'No times for today'
                      : 'Today’s times are in UCT’s '
                            '${newer.length == 1 ? 'PDF' : 'PDFs'}'
                : 'No times from here this week',
            message: ended
                ? newer.isEmpty
                      ? 'Ridge only has times for other dates. Check with '
                            'UCT before you travel.'
                      : 'Ridge can’t show the ones from ${board.stop}. Open '
                            '${newer.length == 1 ? 'the timetable' : 'your route'} '
                            'below.'
                : 'UCT has no times from ${board.stop} for the next seven days. Try another stop.',
            action: ended && newer.isEmpty
                ? RidgeButton(
                    label: 'See UCT’s service updates',
                    variant: RidgeButtonStyle.tonal,
                    small: true,
                    onPressed: () =>
                        openLink(context, OfficialPage.shuttleRoutes.address),
                  )
                : null,
          ),
        ),
        if (newer.isNotEmpty) ...[
          const SizedBox(height: RidgeSpace.m),
          JammieSheetRows(newer, toOpen: true),
        ],
      ],
    );
  }
}

/// A route with the next departure from the stop named under it.
class JammieRouteRow extends StatelessWidget {
  const JammieRouteRow({
    super.key,
    required this.route,
    required this.board,
    required this.now,
    required this.onTap,
    this.yourStop = false,
    this.selected = false,
    this.onLongPress,
    this.action,
  });

  final ShuttleRoute route;

  /// The board is for the stop already named at the top of the page.
  final bool yourStop;

  /// Open beside the list.
  final bool selected;

  /// From the student's stop where the route serves it. See [jammieBoard].
  final JammieBoard board;
  final DateTime now;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// A control after the time, such as a bookmark.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final next = board.trips.firstOrNull;
    final period = jammieSheetDates(route, now);
    final String detail;
    if (next == null && period != null && !jammieRunsInPeriod(route, now)) {
      if (period.contains(shuttleDay(now))) {
        return _row(context, 'Its times are in UCT’s PDF', null);
      }
      final ahead = period.start.isAfter(shuttleDay(now));
      final date = ahead ? period.start : period.end;
      detail =
          '${ahead ? 'Starts' : 'Ended'} '
          '${date.day} ${campusMonths[date.month - 1]}';
    } else {
      detail = yourStop ? 'From this stop' : 'From ${board.stop}';
    }
    return _row(context, detail, next);
  }

  Widget _row(BuildContext context, String detail, JammieTrip? next) {
    return RidgeRow(
      leading: ShuttleRouteBadge(route.number),
      title: route.name,
      titleLines: 3,
      subtitle: detail,
      selected: selected,
      onTap: onTap,
      onLongPress: onLongPress,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (next != null)
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(next.time, style: context.type.figure(18, tabular: true)),
                const SizedBox(height: 3),
                JammieTicker(
                  board.today
                      ? jammieWait(jammieMinutes(next.at, now))
                      : jammieDayName(next.at, now),
                  style: context.type.micro,
                ),
              ],
            )
          else
            Icon(
              PhosphorIconsRegular.caretRight,
              size: 16,
              color: context.rc.ink3,
            ),
          ?action,
        ],
      ),
    );
  }
}
