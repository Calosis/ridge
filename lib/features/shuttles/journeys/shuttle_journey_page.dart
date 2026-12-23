import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/shuttles/place_search.dart';
import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../data/campus/uct_content_models.dart';
import '../../../data/live/official_pages.dart';
import '../../../data/portal/student_models.dart' show clockTime;
import '../../../data/shuttles/shuttle_departures.dart';
import '../../../data/shuttles/shuttle_journeys.dart';
import '../../../data/shuttles/shuttle_places.dart';
import '../../../data/shuttles/shuttle_timetable.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/common.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_date_picker.dart';
import '../../../ui/ridge_time_picker.dart';
import '../jammie_maps_page.dart';
import '../jammie_notes.dart';
import '../next_jammie.dart';
import '../shuttle_components.dart';
import '../shuttle_live.dart';
import '../shuttles_page.dart' show openRoute;
import 'journey_directions.dart';
import 'journey_place_picker.dart';
import 'journey_planner_components.dart';
import 'published_stops.dart';
import 'shuttle_journey_card.dart';

export 'journey_directions.dart';

/// From here to there by Jammie, with at most one change.
class ShuttleJourneyPage extends StatefulWidget {
  const ShuttleJourneyPage({
    super.key,
    required this.store,
    this.initialDestination,
    this.mappedStops,
    this.placeSearch,
    this.askDestination = false,
    this.initialOriginStop,
  });

  final CampusStore store;
  final JourneyPlace? initialDestination;
  final List<JourneyStop>? mappedStops;
  final ShuttlePlaceSearch? placeSearch;

  /// Opens the destination search straight away, for a field that promised it.
  final bool askDestination;

  /// Where to start from. Defaults to the student's own stop.
  final String? initialOriginStop;

  @override
  State<ShuttleJourneyPage> createState() => _ShuttleJourneyPageState();
}

/// Another stop at the same place, for the [start] or the end of a trip, and
/// what leaves next with it. There is no [journey] without a destination.
typedef _Beside = ({
  String stopId,
  bool start,
  DateTime departure,
  ShuttleJourney? journey,
});

/// Everything the timetables say about one question.
class _Plan {
  const _Plan({
    this.origins = const {},
    this.destinations = const {},
    this.journeys = const [],
    this.coverage = const [],
    this.reach = const [],
    this.beside,
    this.unsaid = const [],
    this.outsidePeriod = false,
    this.gone = false,
  });

  /// Nearby stops and their straight-line distance.
  final Map<String, double> origins;
  final Map<String, double> destinations;
  final List<ShuttleJourney> journeys;
  final List<UntimedShuttleOption> coverage;

  /// Where buses from the start go, until a destination is set.
  final List<JammieReach> reach;

  /// Only looked for when there is nothing else to say.
  final _Beside? beside;

  /// The routes from the start that may or may not run, see [jammieUnlisted].
  final List<ShuttleRoute> unsaid;
  final bool outsidePeriod;

  /// UCT's timetable has trips on this day, and the last one has left. False
  /// when anything about the day is unknown.
  final bool gone;
}

class _ShuttleJourneyPageState extends State<ShuttleJourneyPage>
    with ShuttleLive {
  late final search = widget.placeSearch ?? ShuttlePlaceSearch();
  late JourneyPlace? destination = widget.initialDestination;
  JourneyPlace? origin;
  DateTime? requestedAt;
  bool? holidayOverride;
  Object? _planKey;
  _Plan _plan = const _Plan();
  (List<ShuttleRoute>, List<UctMap>, Map<String, CampusPosition>)? _stopSources;
  List<JourneyStop> _stops = [];

  /// Every stop in the timetables, with its place where UCT's map has it.
  List<JourneyStop> get stops {
    final store = widget.store;
    final sources = (store.routes, store.content.maps, store.content.positions);
    if (sources != _stopSources) {
      _stops = journeyStops(
        store.routes,
        mapped:
            widget.mappedStops ??
            publishedStops(store.content, routes: store.routes),
      );
      _stopSources = sources;
    }
    return _stops;
  }

  /// Without the place of a single stop nothing can be near one, so the
  /// planner goes from stop to stop, by name.
  bool get located => stops.any((stop) => stop.point != null);

  @override
  void initState() {
    super.initState();
    origin = _usualStart();
    if (widget.askDestination && destination == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) pickPlace(starting: false);
      });
    }
  }

  @override
  Future<void> updateTimetables({bool force = false}) =>
      widget.store.syncShuttles(force: force);

  @override
  Object? get updateTrouble => widget.store.shuttleTrouble;

  /// The stop the Jammie page is on, or the last one planned from.
  JourneyPlace? _usualStart() {
    for (final id in [
      widget.initialOriginStop,
      jammieStop(widget.store),
      widget.store.preferences.getString('journeyOriginStop'),
    ]) {
      if (id != null &&
          id != destination?.stopId &&
          stops.any((stop) => stop.id == id)) {
        return journeyStopPlace(id, stops);
      }
    }
    return null;
  }

  @override
  void dispose() {
    if (widget.placeSearch == null) search.dispose();
    super.dispose();
  }

  Future<void> pickPlace({required bool starting}) async {
    final value = await showJourneyPlacePicker(
      context,
      store: widget.store,
      stops: stops,
      search: search,
      starting: starting,
      reach: starting ? const [] : _plan.reach,
    );
    if (value == null || !mounted) return;

    await _use(value, starting: starting);
  }

  Future<void> _use(JourneyPlace value, {required bool starting}) async {
    setState(() {
      if (starting) {
        origin = value;
      } else {
        destination = value;
      }
    });
    if (starting && value.stopId != null) {
      await widget.store.preferences.setString(
        'journeyOriginStop',
        value.stopId!,
      );
    }
  }

  Future<void> pickDay(DateTime at) async {
    final now = ClockScope.now(context);
    final value = await showScheduleDatePicker(
      context: context,
      initialDate: shuttleDay(at).isBefore(shuttleDay(now))
          ? shuttleDay(now)
          : shuttleDay(at),
      today: now,
      confirmLabel: 'Set date',
      firstDate: shuttleDay(now),
      lastDate: shuttleDay(now).add(const Duration(days: 60)),
    );
    if (value != null && mounted) {
      setState(() {
        requestedAt = shuttleDay(value)
            .add(Duration(hours: at.hour, minutes: at.minute));
        holidayOverride = null;
      });
    }
  }

  Future<void> pickTime(DateTime at) async {
    final value = await showRidgeTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: at.hour, minute: at.minute),
    );
    if (value != null && mounted) {
      setState(
        () =>
            requestedAt = shuttleDay(at)
                .add(Duration(hours: value.hour, minutes: value.minute)),
      );
    }
  }

  _Plan _work(DateTime at, DateTime now, bool holiday) {
    final routes = widget.store.routes;
    final minute = shuttleMinute(at);
    final inPast = minute.isBefore(shuttleMinute(now));
    final key = (routes, stops, origin, destination, minute, holiday, inPast);
    if (key == _planKey) return _plan;

    _planKey = key;
    Map<String, double> near(JourneyPlace? place) =>
        place == null ? const {} : nearbyJourneyStops(place, stops);
    final origins = near(origin);
    final destinations = near(destination);
    final from = origins.keys.toSet();
    final to = destinations.keys.toSet();
    final planning = origin != null && destination != null && !inPast;
    final journeys = planning
        ? planShuttleJourneys(
            routes: routes,
            origins: from,
            destinations: to,
            after: at,
            holiday: holiday,
          )
        : const <ShuttleJourney>[];
    final reach = destination == null && !inPast && origins.isNotEmpty
        ? jammieReach(
            routes,
            origins.entries.reduce((a, b) => a.value <= b.value ? a : b).key,
            minute,
            holiday: holiday,
          )
        : const <JammieReach>[];
    final unsaid = {
      for (final stop in from)
        ...jammieUnlisted(routes, stop, shuttleDay(at), holiday: holiday),
    }.toList();
    final coverage = planning && journeys.isEmpty
        ? untimedShuttleCoverage(
            routes: routes,
            origins: from,
            destinations: to,
            after: at,
            holiday: holiday,
          )
        : const <UntimedShuttleOption>[];
    return _plan = _Plan(
      origins: origins,
      destinations: destinations,
      journeys: journeys,
      beside: journeys.isEmpty && reach.isEmpty && !inPast
          ? _besideThese(from, to, at, holiday)
          : null,
      coverage: coverage,
      reach: reach,
      unsaid: unsaid,
      outsidePeriod:
          routes.isNotEmpty &&
          routes.every((route) => !jammieRunsInPeriod(route, at)),
      gone:
          planning &&
          journeys.isEmpty &&
          coverage.isEmpty &&
          unsaid.isEmpty &&
          routes.every((route) => jammieRunsInPeriod(route, at)) &&
          planShuttleJourneys(
            routes: routes,
            origins: from,
            destinations: to,
            after: shuttleDay(at),
            holiday: holiday,
            limit: 1,
          ).isNotEmpty,
    );
  }

  /// What there is with the other stop at the same place instead, at one end of
  /// the trip: whatever arrives first.
  _Beside? _besideThese(
    Set<String> from,
    Set<String> to,
    DateTime at,
    bool holiday,
  ) {
    final routes = widget.store.routes;
    if (destination == null) {
      for (final id in shuttleStopsBeside(origin?.stopId)) {
        final leaving = [
          for (final stop in jammieReach(
            routes,
            id,
            shuttleMinute(at),
            holiday: holiday,
          ))
            stop.trip.at,
        ];
        if (leaving.isEmpty) continue;
        return (
          stopId: id,
          start: true,
          departure: leaving.reduce((a, b) => a.isBefore(b) ? a : b),
          journey: null,
        );
      }
      return null;
    }
    // From one end of Upper Campus to the other, nobody needs a bus.
    if (from.any(to.contains) ||
        from.any((id) => shuttleStopsBeside(id).any(to.contains))) {
      return null;
    }

    _Beside? best;
    for (final (start, place) in [(true, origin), (false, destination)]) {
      for (final id in shuttleStopsBeside(place?.stopId)) {
        final journey = planShuttleJourneys(
          routes: routes,
          origins: start ? {id} : from,
          destinations: start ? to : {id},
          after: at,
          holiday: holiday,
        ).firstOrNull;
        if (journey == null ||
            best != null && !_isSooner(journey, best.journey!)) {
          continue;
        }
        best = (
          stopId: id,
          start: start,
          departure: journey.departure,
          journey: journey,
        );
      }
    }
    return best;
  }

  /// By when they arrive, or when they leave if UCT does not time both.
  static bool _isSooner(ShuttleJourney a, ShuttleJourney b) =>
      a.arrival == null || b.arrival == null
      ? a.departure.isBefore(b.departure)
      : a.arrival!.isBefore(b.arrival!);

  /// Offers the other stop with one tap.
  Widget _besideCard(_Beside beside, DateTime at) {
    final name = shuttleStopName(beside.stopId);
    final instead = beside.start ? origin! : destination!;
    final time = clockTime(beside.departure);
    final journey = beside.journey;
    final routes = {
      for (final leg in journey?.legs ?? const <JourneyLeg>[])
        for (final route in leg.run.routes) route.id: route,
    }.values.toList();
    return JourneyPlannerMessage(
      title: beside.start ? 'From $name at $time' : 'To $name at $time',
      message: [
        if (journey != null)
          switch (journey.arrival) {
            final arrival? =>
              '${jammieRouteNames(routes)}, at ${journey.legs.last.to} by '
                  '${clockTime(arrival)}.',
            null =>
              '${jammieRouteNames(routes)} to ${journey.legs.last.to}. No '
                  'arrival time from UCT.',
          },
        'Ridge found no bus ${beside.start ? 'from' : 'to'} ${instead.name} '
            'after ${clockTime(at)}.',
      ].join(' '),
      action: RidgeButton(
        label: 'Change to $name',
        small: true,
        onPressed: () => _use(
          journeyStopPlace(beside.stopId, stops),
          starting: beside.start,
        ),
      ),
    );
  }

  /// Moves to the first of the next seven days with a timed connection.
  void findNextDay(DateTime at) {
    for (var ahead = 1; ahead <= 7; ahead++) {
      final day = shuttleDay(at).add(Duration(days: ahead));
      final found = planShuttleJourneys(
        routes: widget.store.routes,
        origins: _plan.origins.keys.toSet(),
        destinations: _plan.destinations.keys.toSet(),
        after: day,
        holiday: jammieHoliday(day, jammieHolidays(widget.store)),
      );
      if (found.isEmpty) continue;

      setState(() {
        requestedAt = day;
        holidayOverride = null;
      });
      return;
    }
    showRidgeToast(context, 'No bus found in the next seven days.');
  }

  @override
  Widget build(BuildContext context) => JammieAdviceScope(
    store: widget.store,
    child: ListenableBuilder(
      listenable: Listenable.merge([
        widget.store,
        widget.store.content,
        widget.store.live.feed(jammieAdvice),
      ]),
      builder: (context, _) {
        final now = ClockScope.now(context);
        final at = requestedAt ?? now;
        final holiday =
            holidayOverride ??
            jammieHoliday(at, JammieAdviceScope.holidays(context));
        final plan = _work(at, now, holiday);
        final error = refreshing ? null : widget.store.shuttleError;
        return RidgePage(
          title: 'Plan a trip',
          subtitle: refreshing
              ? 'UCT’s timetable · Checking for changes'
              : 'UCT’s timetable',
          maxWidth: RidgeSpace.maxWide,
          actions: [
            RidgeRoundButton(
              icon: PhosphorIconsRegular.arrowsClockwise,
              label: 'Refresh timetable',
              onTap: () => refresh(force: true),
            ),
          ],
          onRefresh: () => refresh(force: true),
          refreshing: refreshing && refreshAsked,
          refreshLabel: 'Refreshing Jammie',
          children: [
            RidgeColumns(
              flow: true,
              maxColumns: 2,
              minWidth: jammieColumn,
              gap: RidgeSpace.xl,
              runGap: RidgeSpace.xl,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    JourneyEnds(
                      origin: origin,
                      destination: destination,
                      onOrigin: () => pickPlace(starting: true),
                      onDestination: () => pickPlace(starting: false),
                      onSwap: origin == null || destination == null
                          ? null
                          : () => setState(() {
                              final previous = origin;
                              origin = destination;
                              destination = previous;
                            }),
                    ),
                    const SizedBox(height: RidgeSpace.m),
                    _when(at, now, holiday),
                    if (error case final message?)
                      Padding(
                        padding: const EdgeInsets.only(top: RidgeSpace.m),
                        child: RidgeNote(message),
                      ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _answer(plan, at, now),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.xl),
              child: Text(
                'Allows 10 minutes to change buses.',
                style: context.type.meta,
              ),
            ),
            JammieLink(
              'Route maps',
              icon: PhosphorIconsRegular.mapTrifold,
              onTap: () => JammieMapsPage.open(context, widget.store),
            ),
          ],
        );
      },
    ),
  );

  Widget _when(DateTime at, DateTime now, bool holiday) => Wrap(
    spacing: RidgeSpace.s,
    runSpacing: RidgeSpace.s,
    children: [
      RidgeChip(
        'Now',
        selected: requestedAt == null,
        onSelected: () => setState(() {
          requestedAt = null;
          holidayOverride = null;
        }),
      ),
      RidgeChip(
        'After ${clockTime(at)}',
        icon: PhosphorIconsRegular.clock,
        selected: false,
        onSelected: () => pickTime(at),
      ),
      RidgeChip(
        shuttleDay(at) == shuttleDay(now) ? 'Today' : shortDate(at),
        icon: PhosphorIconsRegular.calendarBlank,
        selected: false,
        onSelected: () => pickDay(at),
      ),
      RidgeChip(
        'Public holiday',
        selected: holiday,
        onSelected: () => setState(() => holidayOverride = !holiday),
      ),
    ],
  );

  List<Widget> _answer(_Plan plan, DateTime at, DateTime now) {
    final origin = this.origin;
    final destination = this.destination;
    if (shuttleMinute(at).isBefore(shuttleMinute(now))) {
      return const [
        JourneyPlannerMessage(
          icon: PhosphorIconsRegular.clock,
          title: 'That time has passed',
          message: 'Pick a later time, or tap Now.',
        ),
      ];
    }
    if (destination == null) {
      return plan.reach.isEmpty
          ? [
              if (plan.beside case final beside?)
                _besideCard(beside, at)
              else
                JourneyPlannerMessage(
                  title: 'Where do you want to go?',
                  message: origin == null
                      ? located
                            ? 'Choose a start and a destination above.'
                            : 'Choose where you get on and where you get off.'
                      : 'Ridge found no more buses from ${origin.name} on '
                            'this day. You can still choose where to go.',
                ),
            ]
          : _reachable(plan.reach);
    }
    if (origin == null) {
      return const [
        JourneyPlannerMessage(
          title: 'Where do you start?',
          message: 'Choose a place or a stop above.',
        ),
      ];
    }

    final from = plan.origins;
    final to = plan.destinations;
    final sameArea = from.keys.any(to.containsKey);
    final results = plan.journeys;
    final onMap = results.isEmpty && destination.point != null
        ? JammieLink(
            'Open the destination in Maps',
            onTap: () => openLink(
              context,
              Uri.https('www.google.com', '/maps/search/', {
                'api': '1',
                'query': destination.point!.coordinates,
              }).toString(),
            ),
          )
        : null;
    if (!located && (from.isEmpty || to.isEmpty)) {
      final unknown = from.isEmpty ? origin : destination;
      return [
        JourneyPlannerMessage(
          icon: PhosphorIconsRegular.mapPin,
          title: 'Which stop do you want?',
          message:
              'Ridge can’t tell which stop is closest to ${unknown.name}. '
              'Choose one by name.',
          action: RidgeButton(
            label: 'Choose a stop',
            variant: RidgeButtonStyle.tonal,
            small: true,
            onPressed: () => pickPlace(starting: from.isEmpty),
          ),
        ),
        ?onMap,
      ];
    }
    if (from.isEmpty || to.isEmpty) {
      return [
        JourneyPlannerMessage(
          icon: PhosphorIconsRegular.mapPin,
          title: 'No Jammie stop nearby',
          message:
              'Ridge found no stop within 1 km of '
              '${from.isEmpty ? origin.name : destination.name}. Some stops '
              'aren’t on the map, so try choosing one by name.',
        ),
        ?onMap,
      ];
    }

    final sheets = [
      if (plan.outsidePeriod)
        ...jammieUnread(
          widget.store.routes,
          widget.store.live.feed(jammieAdvice).value.valueOrNull?.sheets ??
              const [],
          shuttleDay(at),
        ),
    ];
    return [
      if (origin.stopId == null)
        JourneyNearbyNote(label: 'Board near', candidates: from, stops: stops),
      if (destination.stopId == null)
        JourneyNearbyNote(label: 'Get off near', candidates: to, stops: stops),
      if (sameArea)
        Padding(
          padding: const EdgeInsets.only(bottom: RidgeSpace.m),
          child: JourneyPlannerMessage(
            icon: PhosphorIconsRegular.personSimpleWalk,
            title: origin.id == destination.id
                ? 'You chose the same place twice'
                : 'Walking may be easier',
            message:
                'Both places are near the same Jammie stop. Look at the walk '
                'before you wait for a bus.',
            action: origin.point != null && destination.point != null
                ? RidgeButton(
                    label: 'Walking directions',
                    variant: RidgeButtonStyle.tonal,
                    small: true,
                    onPressed: () => openLink(
                      context,
                      walkingUrl(origin.point!, destination.point!),
                    ),
                  )
                : null,
          ),
        ),
      if (plan.beside case final beside?)
        _besideCard(beside, at)
      else if (results.isEmpty && !sameArea)
        JourneyPlannerMessage(
          title: plan.outsidePeriod
              ? 'No times for this date'
              : !plan.gone
              ? 'No bus found after ${clockTime(at)}'
              : shuttleDay(at) != shuttleDay(now)
              ? 'No more buses on this day'
              : at.hour < 17
              ? 'No more buses today'
              : 'No more buses tonight',
          message: plan.outsidePeriod
              ? sheets.isEmpty
                    ? 'Ridge only has times for other dates. Check with UCT '
                          'before you travel.'
                    : 'Ridge can’t show the times for this date. Open UCT’s '
                          'PDF below.'
              : 'Ridge looked for direct buses and for trips with one change.',
          action: plan.outsidePeriod
              ? sheets.isNotEmpty
                    ? null
                    : RidgeButton(
                        label: 'See UCT’s service updates',
                        variant: RidgeButtonStyle.tonal,
                        small: true,
                        onPressed: () => openLink(
                          context,
                          OfficialPage.shuttleRoutes.address,
                        ),
                      )
              : RidgeButton(
                  label: 'Find the next bus',
                  variant: RidgeButtonStyle.tonal,
                  small: true,
                  onPressed: () => findNextDay(at),
                ),
        ),
      if (results.isEmpty && !sameArea && sheets.isNotEmpty) ...[
        const SizedBox(height: RidgeSpace.m),
        JammieSheetRows(sheets, toOpen: true),
      ],
      if (plan.coverage.isNotEmpty) ...[
        const RidgeSection('Routes that stop at both'),
        const Padding(
          padding: EdgeInsets.only(bottom: RidgeSpace.m),
          child: RidgeNote(
            'They may not go in this direction. Check the route map before you '
            'board.',
            tone: RidgeTone.caution,
          ),
        ),
        RidgeGroup(
          inset: 72,
          children: [
            for (final option in plan.coverage)
              RidgeRow(
                leading: ShuttleRouteBadge(option.route.number),
                title:
                    '${shuttleStopName(option.origin)} to '
                    '${shuttleStopName(option.destination)}',
                subtitle: option.route.name,
                onTap: () => openRoute(
                  context,
                  option.route,
                  widget.store,
                  stopId: shuttleStopId(option.origin),
                ),
              ),
          ],
        ),
      ],
      if (results.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          // Or it is read with the fields far above.
          child: Semantics(
            container: true,
            child: Text(
              results.length == 1
                  ? '1 way there'
                  : results.any((journey) => journey.arrival == null)
                  ? '${results.length} ways there, the next one first'
                  : '${results.length} ways there, earliest arrival first',
              style: context.type.meta,
            ),
          ),
        ),
      for (final (index, result) in results.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: RidgeSpace.m),
          child: ShuttleJourneyCard(
            key: ValueKey(result.signature),
            journey: result,
            onRoute: (leg) => openRoute(
              context,
              leg.run.route,
              widget.store,
              stopId: shuttleStopId(leg.board.stop),
              at: leg.board.at,
            ),
            stops: stops,
            origin: origin,
            destination: destination,
            now: now,
            first: index == 0,
          ),
        ),
      JammieFromPdf([
        for (final journey in results)
          for (final leg in journey.legs) ...leg.run.routes,
      ]),
      if (plan.unsaid.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.m),
          child: RidgeNote(jammieUnsaid(plan.unsaid)),
        ),
      if (!plan.outsidePeriod)
        Builder(
          builder: (context) => JammieLeftOut(
            store: widget.store,
            routes: const [],
            day: shuttleDay(at),
            now: now,
          ),
        ),
      ?onMap,
    ];
  }

  List<Widget> _reachable(List<JammieReach> reach) => [
    RidgeSection(
      'Direct from ${shuttleStopName(reach.first.trip.stopId)}',
      first: true,
    ),
    const SizedBox(height: 6),
    RidgeGroup(
      inset: 72,
      children: [
        for (final stop in reach)
          RidgeRow(
            leading: ShuttleRouteBadge(stop.trip.numbers),
            title: stop.name,
            subtitle: jammieReachTimes(stop),
            onTap: () => setState(
              () => destination = journeyStopPlace(stop.stopId, stops),
            ),
          ),
      ],
    ),
    JammieFromPdf(reach.expand((stop) => stop.trip.routes)),
  ];
}
