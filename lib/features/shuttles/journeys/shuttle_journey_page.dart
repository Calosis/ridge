import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../api/shuttles/place_search.dart';
import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../data/shuttles/shuttle_departures.dart';
import '../../../data/shuttles/shuttle_journeys.dart';
import '../../../data/shuttles/shuttle_places.dart';
import '../../../data/shuttles/shuttle_timetable.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_landscape.dart';
import '../../../ui/common.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_date_picker.dart';
import '../../../ui/ridge_refresh.dart';
import '../../../ui/ridge_time_picker.dart';
import 'journey_directions.dart';
import 'journey_place_picker.dart';
import 'journey_planner_components.dart';
import 'shuttle_journey_card.dart';

export 'journey_directions.dart';

class ShuttleJourneyPage extends StatefulWidget {
  const ShuttleJourneyPage({
    super.key,
    required this.store,
    this.initialDestination,
    this.mappedStops,
    this.placeSearch,
  });

  final CampusStore store;
  final JourneyPlace? initialDestination;
  final List<JourneyStop>? mappedStops;
  final ShuttlePlaceSearch? placeSearch;

  @override
  State<ShuttleJourneyPage> createState() => _ShuttleJourneyPageState();
}

class _ShuttleJourneyPageState extends State<ShuttleJourneyPage> {
  late final search = widget.placeSearch ?? ShuttlePlaceSearch();
  late JourneyPlace? destination = widget.initialDestination;
  JourneyPlace? origin;
  List<JourneyStop> mapped = [];
  DateTime? requestedAt;
  bool? holidayOverride;
  bool refreshing = false;
  bool loadingStops = true;
  String? error;
  String? mapError;
  Timer? ticker;
  Timer? poller;
  AppLifecycleListener? lifecycle;
  Object? planKey;
  List<ShuttleJourney> planned = [];
  List<UntimedShuttleOption> coverage = [];
  Map<String, double> nearbyOrigins = {};
  Map<String, double> nearbyDestinations = {};
  bool outsidePeriod = false;
  (List<ShuttleRoute>, List<JourneyStop>)? _stopSources;
  List<JourneyStop> _stops = [];

  bool get visible =>
      mounted &&
      ModalRoute.of(context)?.isCurrent != false &&
      (WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);

  List<JourneyStop> get stops {
    final sources = (widget.store.routes, mapped);
    if (sources != _stopSources) {
      _stops = journeyStops(sources.$1, mapped: sources.$2);
      _stopSources = sources;
    }
    return _stops;
  }

  @override
  void initState() {
    super.initState();
    loadStops();
    ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (visible) setState(() {});
    });
    poller = Timer.periodic(const Duration(minutes: 5), (_) {
      if (visible) refresh();
    });
    lifecycle = AppLifecycleListener(
      onResume: () {
        if (visible) refresh();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) refresh();
    });
  }

  Future<void> loadStops() async {
    try {
      final values =
          widget.mappedStops ??
          parseJourneyStops(
            await rootBundle.loadString(
              'assets/data/shuttle_stops.json',
              cache: false,
            ),
          );
      if (!mounted) return;
      final saved = widget.store.preferences.getString('journeyOriginStop');
      setState(() {
        mapped = values;
        loadingStops = false;
        final stop = stops.where((s) => s.id == saved).firstOrNull;
        if (stop != null) {
          origin = JourneyPlace(
            id: 'stop:${stop.id}',
            name: stop.name,
            detail: 'Jammie boarding stop',
            stopId: stop.id,
            point: stop.point,
          );
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loadingStops = false;
          mapError = 'The stop map couldn’t load. Choose shuttle stops by name to plan a trip.';
        });
      }
    }
  }

  Future<void> refresh({bool force = false}) async {
    if (refreshing) return;

    setState(() {
      refreshing = true;
      error = null;
    });
    try {
      await widget.store.syncShuttles(force: force);
    } catch (_) {
      if (mounted) {
        error = 'Couldn’t update timetables. Planning with saved schedules.';
      }
    } finally {
      if (mounted) setState(() => refreshing = false);
    }
  }

  @override
  void dispose() {
    ticker?.cancel();
    poller?.cancel();
    lifecycle?.dispose();
    if (widget.placeSearch == null) search.dispose();
    super.dispose();
  }

  Future<void> pickPlace({required bool starting}) async {
    final value = await showModalBottomSheet<JourneyPlace>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => JourneyPlacePicker(
        store: widget.store,
        stops: stops,
        search: search,
        starting: starting,
      ),
    );
    if (value == null || !mounted) return;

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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.store, widget.store.content]),
    builder: (context, _) {
      final now = ClockScope.now(context);
      final at = requestedAt ?? now;
      final holiday = holidayOverride ?? isShuttleHoliday(at);
      final selected = origin != null && destination != null;
      final minute = shuttleMinute(at);
      final inPast = minute.isBefore(shuttleMinute(now));
      final routes = widget.store.routes;
      final key = (
        routes,
        mapped,
        origin,
        destination,
        minute,
        holiday,
        inPast,
      );
      if (key != planKey) {
        final allStops = stops;
        nearbyOrigins = origin == null
            ? {}
            : nearbyJourneyStops(origin!, allStops);
        nearbyDestinations = destination == null
            ? {}
            : nearbyJourneyStops(destination!, allStops);
        final origins = nearbyOrigins.keys.toSet();
        final destinations = nearbyDestinations.keys.toSet();

        planned = !selected || inPast
            ? []
            : planShuttleJourneys(
                routes: routes,
                origins: origins,
                destinations: destinations,
                after: at,
                holiday: holiday,
              );
        coverage = selected && planned.isEmpty && !inPast
            ? untimedShuttleCoverage(
                routes: routes,
                origins: origins,
                destinations: destinations,
                after: at,
                holiday: holiday,
              )
            : [];
        outsidePeriod =
            routes.isNotEmpty &&
            routes.every((route) {
              final period = ShuttleServicePeriod.parse(route.notice);
              return period != null && !period.contains(at);
            });
        planKey = key;
      }
      final results = planned;
      final from = nearbyOrigins;
      final to = nearbyDestinations;
      final sameArea = selected && from.keys.any(to.containsKey);
      return Scaffold(
        appBar: AppBar(
          title: const Text('Jammie trip planner'),
          actions: [
            IconButton(
              tooltip: 'Refresh journey timetables',
              onPressed: refreshing ? null : () => refresh(force: true),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: RidgeRefresh(
          refreshing: refreshing,
          refreshLabel: 'Refreshing Jammie',
          onRefresh: () => refresh(force: true),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Where to?',
                        style: RidgeType.display(34, color: context.rc.ink),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Find a Jammie to a campus place, a stop or somewhere in Cape Town.',
                        style: TextStyle(color: context.rc.ink2, height: 1.5),
                      ),
                      const SizedBox(height: 20),
                      RidgeCard(
                        padding: EdgeInsets.zero,
                        child: Material(
                          type: MaterialType.transparency,
                          child: Column(
                            children: [
                              JourneyPlaceField(
                                key: const ValueKey('journey-origin'),
                                label: 'From',
                                place: origin,
                                hint: 'Choose a place or boarding stop',
                                icon: Icons.trip_origin_rounded,
                                onTap: () => pickPlace(starting: true),
                              ),
                              Row(
                                children: [
                                  Expanded(
                                    child: Divider(
                                      height: 1,
                                      indent: 18,
                                      color: context.rc.line,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Swap start and destination',
                                    onPressed: !selected
                                        ? null
                                        : () => setState(() {
                                            final previous = origin;
                                            origin = destination;
                                            destination = previous;
                                          }),
                                    icon: const Icon(
                                      Icons.swap_vert_rounded,
                                      size: 20,
                                    ),
                                  ),
                                  Expanded(
                                    child: Divider(
                                      height: 1,
                                      endIndent: 18,
                                      color: context.rc.line,
                                    ),
                                  ),
                                ],
                              ),
                              JourneyPlaceField(
                                key: const ValueKey('journey-destination'),
                                label: 'To',
                                place: destination,
                                hint: 'Where would you like to go?',
                                icon: Icons.place_outlined,
                                onTap: () => pickPlace(starting: false),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ActionChip(
                            avatar: const Icon(
                              Icons.calendar_today_outlined,
                              size: 16,
                            ),
                            label: Text(
                              shuttleDay(at) == shuttleDay(now)
                                  ? 'Today'
                                  : shortDate(at),
                            ),
                            onPressed: () => pickDay(at),
                          ),
                          ActionChip(
                            avatar: const Icon(
                              Icons.schedule_rounded,
                              size: 16,
                            ),
                            label: Text('Board after ${shuttleTime(at)}'),
                            onPressed: () => pickTime(at),
                          ),
                          if (requestedAt != null)
                            ActionChip(
                              label: const Text('Now'),
                              onPressed: () => setState(() {
                                requestedAt = null;
                                holidayOverride = null;
                              }),
                            ),
                          FilterChip(
                            label: const Text('Public holiday'),
                            selected: holiday,
                            onSelected: (value) =>
                                setState(() => holidayOverride = value),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Scheduled times in SAST. Allow time to reach your boarding stop.',
                        style: TextStyle(
                          color: context.rc.ink2,
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                      if (error ?? widget.store.shuttleError
                          case final message?)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: RidgeNote(message),
                        ),
                      if (mapError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: RidgeNote(mapError!),
                        ),
                      const SizedBox(height: 22),
                      if (loadingStops)
                        const Center(child: RidgeLoader())
                      else if (!selected)
                        JourneyPlannerMessage(
                          icon: Icons.alt_route_rounded,
                          title: 'Let’s work out the journey',
                          message: destination == null
                              ? 'Choose a destination above. Campus buildings and shuttle stops work offline; use online search for other places.'
                              : 'Choose where you’re starting to see boarding stops and connections.',
                        ),
                      if (selected && !loadingStops) ...[
                        if (inPast)
                          const JourneyPlannerMessage(
                            icon: Icons.schedule_rounded,
                            title: 'Choose a future boarding time',
                            message: 'Tap the date or time above, or choose Now for the next published departures.',
                          )
                        else if (from.isEmpty || to.isEmpty)
                          JourneyPlannerMessage(
                            icon: Icons.location_off_outlined,
                            title: 'No mapped shuttle stop nearby',
                            message:
                                'We couldn’t match ${from.isEmpty ? origin!.name : destination!.name} to a stop within 1 km. Some boarding points aren’t mapped. Try choosing a shuttle stop by name.',
                          ),
                        if (!inPast && from.isNotEmpty && to.isNotEmpty) ...[
                          if (origin!.stopId == null)
                            JourneyNearbyNote(
                              label: 'Board near',
                              candidates: from,
                              stops: stops,
                            ),
                          if (destination!.stopId == null)
                            JourneyNearbyNote(
                              label: 'Get off near',
                              candidates: to,
                              stops: stops,
                            ),
                          if (sameArea)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: JourneyPlannerMessage(
                                icon: Icons.directions_walk_rounded,
                                title: origin!.id == destination!.id
                                    ? 'You’ve selected the same place'
                                    : 'Walking may be simpler',
                                message: 'Your start and destination share a nearby shuttle stop. Check the walking route before choosing a bus.',
                                action:
                                    origin!.point != null &&
                                        destination!.point != null
                                    ? TextButton.icon(
                                        onPressed: () => openWalking(
                                          origin!.point!,
                                          destination!.point!,
                                        ),
                                        icon: const Icon(
                                          Icons.directions_walk_rounded,
                                          size: 17,
                                        ),
                                        label: const Text(
                                          'Check walking directions',
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                          if (results.isEmpty && !sameArea)
                            JourneyPlannerMessage(
                              icon: Icons.alt_route_rounded,
                              title: outsidePeriod
                                  ? 'No timetable for this travel date'
                                  : 'No timed connection found',
                              message: outsidePeriod
                                  ? 'This date is outside the published service period. Refresh or check UCT’s current timetable.'
                                  : 'No direct trip or one-change connection was found after ${shuttleTime(at)}. Try an earlier time, another boarding stop or another day. Some return trips aren’t timed in the published tables.',
                            ),
                          if (coverage.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text(
                              'Routes serving both stops',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'A through trip in this direction isn’t confirmed by the table. Check the route map before boarding.',
                              style: TextStyle(
                                color: context.rc.ink2,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                            for (final option in coverage)
                              TextButton.icon(
                                onPressed: () =>
                                    openLink(context, option.route.sourceUrl),
                                icon: const Icon(
                                  Icons.open_in_new_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  'Route ${option.route.number} · ${shuttleStopName(option.origin)} → ${shuttleStopName(option.destination)}',
                                ),
                              ),
                          ],
                          if (results.isNotEmpty) ...[
                            Text(
                              '${results.length} journey ${results.length == 1 ? 'option' : 'options'}',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Earliest arrival at the alighting stop first · up to one change',
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.5,
                                color: context.rc.ink2,
                              ),
                            ),
                            const SizedBox(height: 12),
                            for (final result in results)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: ShuttleJourneyCard(
                                  journey: result,
                                  stops: stops,
                                  origin: origin!,
                                  destination: destination!,
                                  now: now,
                                ),
                              ),
                          ],
                        ],
                        if (results.isEmpty && destination!.point != null)
                          TextButton.icon(
                            onPressed: () => openLink(
                              context,
                              Uri.https('www.google.com', '/maps/search/', {
                                'api': '1',
                                'query': destination!.point!.coordinates,
                              }).toString(),
                            ),
                            icon: const Icon(Icons.map_outlined, size: 17),
                            label: const Text('See destination in Maps'),
                          ),
                      ],
                      const SizedBox(height: 22),
                      const RidgeNote(
                        'Bring your UCT student or staff card. Connections use published trip times with at least 10 minutes to change buses. Check the walking route and allow 10 minutes at your boarding stop.',
                      ),
                      TextButton.icon(
                        onPressed: () => openLink(context, shuttleWebsite),
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: const Text('UCT route maps & service updates'),
                      ),
                      TextButton(
                        onPressed: () => openLink(
                          context,
                          'https://www.openstreetmap.org/copyright',
                        ),
                        child: const Text(
                          'Stop maps © OpenStreetMap contributors · UCT directory',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Future<void> openWalking(ShuttlePoint from, ShuttlePoint to) =>
      openLink(context, walkingUrl(from, to));
}
