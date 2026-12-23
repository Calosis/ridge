import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/shuttles/shuttle_departures.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'departure_board.dart';
import 'jammie_notes.dart';
import 'next_jammie.dart';
import 'shuttle_components.dart';

/// Every departure from one stop on one day, hour by hour.
class StopDayPage extends StatefulWidget {
  const StopDayPage({
    super.key,
    required this.store,
    required this.stopId,
    required this.day,
    required this.onOpen,
  });

  final CampusStore store;
  final String stopId;
  final DateTime day;
  final void Function(BuildContext context, JammieTrip trip) onOpen;

  @override
  State<StopDayPage> createState() => _StopDayPageState();
}

class _StopDayPageState extends State<StopDayPage> {
  /// Route id. Null shows every route.
  String? only;
  bool earlier = false;

  @override
  Widget build(BuildContext context) => JammieAdviceScope(
    store: widget.store,
    child: ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) => _page(context, ClockScope.now(context)),
    ),
  );

  Widget _page(BuildContext context, DateTime now) {
    final day = widget.day;
    final today = day == shuttleDay(now);
    final holidays = JammieAdviceScope.holidays(context);
    final all = jammieDay(
      widget.store.routes,
      widget.stopId,
      day,
      published: holidays,
    );
    final routes = {
      for (final trip in all)
        for (final route in trip.routes) route.id: route,
    };
    final unlisted = jammieUnlisted(
      widget.store.routes,
      widget.stopId,
      day,
      published: holidays,
    );
    final shown = [
      for (final trip in all)
        if (!routes.containsKey(only) ||
            trip.routes.any((route) => route.id == only))
          trip,
    ];
    bool gone(JammieTrip trip) => today && trip.at.isBefore(shuttleMinute(now));
    final past = shown.where(gone).length;
    final hours = <int, List<JammieTrip>>{};
    for (final trip in earlier ? shown : shown.skip(past)) {
      (hours[trip.at.hour] ??= []).add(trip);
    }
    final gutters = ridgeGutters(context, max: RidgeSpace.maxWide);
    return RidgePage(
      title: shuttleStopName(widget.stopId),
      subtitle:
          '${campusDays[day.weekday - 1]} ${day.day} '
          '${campusMonths[day.month - 1]}'
          '${jammieHoliday(day, holidays) ? ' · Public holiday times' : ''}',
      maxWidth: RidgeSpace.maxWide,
      pinned: routes.length < 2
          ? null
          : RidgeChipBar<String>(
              value: routes.containsKey(only) ? only : '',
              values: {
                '': 'All routes',
                for (final route in routes.values)
                  route.id: '${route.number.replaceAll(' ', '')} ${route.name}',
              },
              onChanged: (id) => setState(() => only = id.isEmpty ? null : id),
            ),
      slivers: [
        if (past > 0)
          SliverPadding(
            padding: gutters,
            sliver: SliverToBoxAdapter(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: JammieLink(
                  earlier ? 'Hide earlier times' : 'Show earlier times',
                  icon: earlier
                      ? PhosphorIconsRegular.caretUp
                      : PhosphorIconsRegular.clockCounterClockwise,
                  onTap: () => setState(() => earlier = !earlier),
                ),
              ),
            ),
          ),
        SliverPadding(
          padding: gutters,
          sliver: SliverToBoxAdapter(
            child: JammieDayNotes(
              day: day,
              holiday: jammieHoliday(day, holidays),
            ),
          ),
        ),
        if (unlisted.isNotEmpty)
          SliverPadding(
            padding: gutters,
            sliver: SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: RidgeSpace.m),
                child: RidgeNote(jammieUnsaid(unlisted)),
              ),
            ),
          ),
        SliverPadding(
          padding: gutters,
          sliver: SliverToBoxAdapter(
            child: JammieLeftOut(
              store: widget.store,
              routes: [
                for (final route in widget.store.routes)
                  if (jammieStopsOn(route).contains(widget.stopId) &&
                      !jammieRunsInPeriod(route, day))
                    route,
              ],
              day: day,
              now: now,
            ),
          ),
        ),
        if (hours.isEmpty)
          SliverPadding(
            padding: gutters,
            sliver: SliverToBoxAdapter(
              child: RidgeEmpty(
                title: all.isEmpty
                    ? 'No times from here on this day'
                    : 'Today’s last bus has gone',
                message: all.isEmpty
                    ? 'Try another day or another stop.'
                    : 'Earlier times are above.',
              ),
            ),
          ),
        SliverPadding(
          padding: gutters,
          sliver: SliverList.builder(
            itemCount: hours.length,
            itemBuilder: (context, index) {
              final hour = hours.keys.elementAt(index);
              return _Hour(
                hour: hour,
                trips: hours[hour]!,
                now: now,
                gone: gone,
                onOpen: (trip) => widget.onOpen(context, trip),
              );
            },
          ),
        ),
        SliverPadding(
          padding: gutters,
          sliver: SliverToBoxAdapter(child: JammieFromPdf(routes.values)),
        ),
      ],
    );
  }
}

class _Hour extends StatelessWidget {
  const _Hour({
    required this.hour,
    required this.trips,
    required this.now,
    required this.gone,
    required this.onOpen,
  });

  final int hour;
  final List<JammieTrip> trips;
  final DateTime now;
  final bool Function(JammieTrip trip) gone;
  final ValueChanged<JammieTrip> onOpen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeSection('${'$hour'.padLeft(2, '0')}:00'),
      const SizedBox(height: 6),
      RidgeCard(
        padding: EdgeInsets.zero,
        child: LayoutBuilder(
          builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final across = box.maxWidth / scale >= 620 ? 2 : 1;
            Widget row(int index) => index >= trips.length
                ? const SizedBox()
                : DepartureRow(
                    trip: trips[index],
                    now: now,
                    gone: gone(trips[index]),
                    onTap: () => onOpen(trips[index]),
                  );
            return Column(
              children: [
                for (var i = 0; i < trips.length; i += across) ...[
                  if (i > 0) const JammieRule(),
                  if (across == 1)
                    row(i)
                  else
                    Row(
                      children: [
                        Expanded(child: row(i)),
                        Expanded(child: row(i + 1)),
                      ],
                    ),
                ],
              ],
            );
          },
        ),
      ),
    ],
  );
}
