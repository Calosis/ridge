import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart' show StudentSession;
import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/live/public_holidays.dart';
import '../../data/shuttles/shuttle_departures.dart';
import '../../data/shuttles/shuttle_editions.dart';
import '../../data/shuttles/shuttle_journeys.dart' show shuttleStopId;
import '../../data/shuttles/shuttle_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import '../student/student_login_page.dart';
import 'departure_board.dart';
import 'journeys/shuttle_journey_page.dart';
import 'jammie_maps_page.dart';
import 'jammie_notes.dart';
import 'next_jammie.dart';
import 'shuttle_components.dart';
import 'shuttle_live.dart';
import 'shuttle_route_list_header.dart';
import 'stop_day_page.dart';
import 'stop_picker.dart';
import 'timetables/timetable_page.dart';

export 'shuttle_components.dart' show ShuttleRouteBadge;
export 'timetables/full_table_page.dart';
export 'timetables/timetable_page.dart';

/// What is open beside the board: a route, and the departure that was tapped.
typedef _Open = ({String route, String? stop, DateTime? at});

_Open _openId(String route, [JammieTrip? trip]) =>
    (route: route, stop: trip?.stopId, at: trip?.at);

/// Opens a route's departures, beside the board where there is room. Search and
/// Saved use this too. Pass [trip] to open at a departure the student has just
/// tapped, or [stopId] and [at] to board somewhere other than their own stop,
/// or at another time.
void openRoute(
  BuildContext context,
  ShuttleRoute route,
  CampusStore store, {
  JammieTrip? trip,
  String? stopId,
  DateTime? at,
}) => unawaited(
  RidgeListDetail.open(
    context,
    TimetablePage(
      route: route,
      store: store,
      trip: trip,
      stopId: stopId,
      at: at,
    ),
    id: _openId(route.id, trip),
  ),
);

/// Jammie. The board of the student's stop, with a route beside it where there
/// is room.
class ShuttlesPage extends StatelessWidget {
  const ShuttlesPage({super.key, required this.store, this.initialStop});

  final CampusStore store;

  /// A stop to show first, by [shuttleStopId], such as the one on a home-screen
  /// widget. The student's own stop stays as it is until they choose another.
  /// A stop that no timetable serves is ignored.
  final String? initialStop;

  @override
  Widget build(BuildContext context) => JammieAdviceScope(
    store: store,
    child: RidgeListDetail(
      placeholder: _NextRoute(store: store, visiting: initialStop),
      list: _StopPage(store: store, visiting: initialStop),
    ),
  );
}

/// Whether there is any timetable. A visitor can have routes of which Ridge
/// knows no more than that UCT has a PDF.
bool _hasTimes(List<ShuttleRoute> routes) =>
    routes.any((route) => jammieStopsOn(route).isNotEmpty);

/// The stops to show: [visiting] first where a timetable serves it, then the
/// student's own.
List<String> _stopsFor(CampusStore store, String? visiting) {
  final id = visiting == null ? null : shuttleStopId(visiting);
  final served =
      id != null &&
      store.routes.any((route) => jammieStopsOn(route).contains(id));
  return {if (served) id, ...recentJammieStops(store)}.toList();
}

/// Titled with the student's stop, and opens on the next bus from it.
class _StopPage extends StatefulWidget {
  const _StopPage({required this.store, required this.visiting});

  final CampusStore store;
  final String? visiting;

  @override
  State<_StopPage> createState() => _StopPageState();
}

class _StopPageState extends State<_StopPage> with ShuttleLive {
  final search = TextEditingController();

  /// Shown until the student chooses a stop here.
  late String? visiting = widget.visiting;
  List<ShuttleRoute> _routes = [];
  Set<String> _favorites = {};

  /// The student's stops, most recent first.
  List<String> _stops = [];
  String? _storeError;
  String query = '';
  bool searching = false;

  /// Nothing was saved yet, or nothing for today, so routes appear as they
  /// arrive.
  bool _firstLoad = false;

  (List<ShuttleRoute>, String?, DateTime, PublicHolidays?)? _boardsFor;
  final _boards = <(String?, String), JammieBoard>{};

  @override
  void initState() {
    super.initState();
    _readStore();
    _firstLoad = _routes.isEmpty;
    widget.store.addListener(_storeChanged);
    widget.store.content.addListener(_accountChanged);
  }

  @override
  void didUpdateWidget(covariant _StopPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visiting != widget.visiting) {
      visiting = widget.visiting;
      _readStore();
    }
    if (oldWidget.store == widget.store) return;

    oldWidget.store.removeListener(_storeChanged);
    oldWidget.store.content.removeListener(_accountChanged);
    _readStore();
    widget.store.addListener(_storeChanged);
    widget.store.content.addListener(_accountChanged);
  }

  bool _readStore({bool keepRoutes = false}) {
    final store = widget.store;
    final routes = keepRoutes ? _routes : store.routes;
    final favorites = store.favorites;
    final stops = keepRoutes && store.routes.isEmpty
        ? _stops
        : _stopsFor(store, visiting);
    final error = keepRoutes ? _storeError : store.shuttleError;
    if (identical(routes, _routes) &&
        setEquals(favorites, _favorites) &&
        listEquals(stops, _stops) &&
        error == _storeError) {
      return false;
    }

    _routes = routes;
    _favorites = favorites;
    _stops = stops;
    _storeError = error;
    return true;
  }

  // Rows must not move under a finger while timetables arrive one by one.
  void _storeChanged() {
    final today = shuttleDay(ClockScope.now(context));
    _firstLoad |= !_routes.any((route) => route.covers(today));
    if (_readStore(keepRoutes: refreshing && !_firstLoad)) setState(() {});
  }

  /// Without timetables the page depends on whether UCT gives any.
  void _accountChanged() {
    if (_routes.isEmpty) setState(() {});
  }

  @override
  Future<void> updateTimetables({bool force = false}) async {
    try {
      await widget.store.syncShuttles(force: force);
    } finally {
      if (mounted) {
        _readStore();
        _firstLoad = _routes.isEmpty;
      }
    }
  }

  /// With no times at all the page says so itself.
  @override
  Object? get updateTrouble =>
      _hasTimes(_routes) ? widget.store.shuttleTrouble : null;

  @override
  void dispose() {
    widget.store.removeListener(_storeChanged);
    widget.store.content.removeListener(_accountChanged);
    search.dispose();
    super.dispose();
  }

  /// Boards are worked out once per minute, stop and set of timetables.
  JammieBoard _board(DateTime now, String stop, {ShuttleRoute? route}) {
    final holidays = jammieHolidays(widget.store);
    final source = (_routes, _stops.firstOrNull, shuttleMinute(now), holidays);
    if (source != _boardsFor) {
      _boards.clear();
      _boardsFor = source;
    }
    return _boards[(route?.id, stop)] ??= jammieBoard(
      route == null ? _routes : [route],
      stop,
      now,
      published: holidays,
    );
  }

  JammieBoard _routeBoard(DateTime now, ShuttleRoute route) =>
      _board(now, _stopOn(route), route: route);

  /// The stop in the title where the route serves it.
  String _stopOn(ShuttleRoute route) {
    final served = jammieStopsOn(route);
    final stop = _stops.firstOrNull;
    return served.contains(stop)
        ? stop!
        : jammieStopOn(widget.store, route) ?? served.firstOrNull ?? '';
  }

  Future<void> chooseStop() async {
    final stop = await showJammieStopPicker(
      context,
      stops: jammieStopChoices(_routes),
      selected: _stops.firstOrNull,
      recent: _stops,
    );
    if (stop != null && mounted) await useStop(stop);
  }

  Future<void> useStop(String stop) async {
    visiting = null;
    await setJammieStop(widget.store, stop);
    if (mounted) setState(_readStore);
  }

  Future<void> toggleSaved(ShuttleRoute route) async {
    final saved = _favorites.contains(route.favoriteId);
    await widget.store.toggleFavorite(route.favoriteId);
    if (mounted) {
      showRidgeToast(
        context,
        saved
            ? '${route.name} removed from saved'
            : '${route.name} saved to the top of your routes',
      );
    }
  }

  void toggleSearch() => setState(() {
    searching = !searching;
    search.clear();
    query = '';
  });

  void _openDay(JammieBoard board) => unawaited(
    RidgeListDetail.open(
      context,
      StopDayPage(
        store: widget.store,
        stopId: board.stopId,
        day: board.day,
        onOpen: (context, trip) =>
            openRoute(context, trip.route, widget.store, trip: trip),
      ),
      id: (board.stopId, board.day),
    ),
  );

  bool _matches(ShuttleRoute route, String term) => [
    route.number,
    route.number.replaceAll(' ', ''),
    route.name,
    for (final stop in jammieStopsOn(route)) shuttleStopName(stop),
  ].join(' ').toLowerCase().contains(term);

  @override
  Widget build(BuildContext context) {
    // The boards go by it, so build again when government's list arrives.
    JammieAdviceScope.holidays(context);
    final now = ClockScope.now(context);
    final stop = _stops.firstOrNull;
    final loaded = _hasTimes(_routes);
    final error = refreshing ? null : _storeError;
    // Only of the timetables that count today, where any do.
    final today = shuttleDay(now);
    final counting = [
      for (final route in _routes)
        if (route.covers(today)) route.on(today),
    ];
    final read = counting.isEmpty ? _routes : counting;
    final oldest = read.any((route) => route.checkedAt == null)
        ? null
        : read
              .map((route) => route.checkedAt!)
              .fold<DateTime?>(
                null,
                (a, b) => a == null || b.isBefore(a) ? b : a,
              );

    return RidgePage(
      title: stop == null ? 'Jammie' : shuttleStopName(stop),
      onTitleTap: stop == null ? null : chooseStop,
      titleTapLabel: stop == null
          ? null
          : 'Boarding at ${shuttleStopName(stop)}. Change stop',
      subtitle: !loaded
          ? null
          : refreshing
          ? 'UCT’s timetable · Checking for changes'
          : 'UCT’s timetable · ${shuttleFreshness(oldest, now)}',
      actions: [
        RidgeRoundButton(
          icon: PhosphorIconsRegular.arrowsClockwise,
          label: 'Refresh timetable',
          onTap: () => refresh(force: true),
        ),
      ],
      maxWidth: RidgeSpace.maxWide,
      onRefresh: () => refresh(force: true),
      refreshing: refreshing && refreshAsked && loaded,
      refreshLabel: 'Refreshing Jammie',
      children: loaded
          ? _content(context, now, stop, error)
          : widget.store.content.needsAccount
          ? [_Visitor(store: widget.store), _AboutTimes(store: widget.store)]
          : [
              if (refreshing)
                _FirstLoad(store: widget.store)
              else
                RidgeEmpty(
                  title: 'Couldn’t load the Jammie timetables',
                  message: 'Try again in a minute, or open them on UCT’s site.',
                  action: RidgeButton(
                    label: 'Try again',
                    onPressed: () => refresh(force: true),
                  ),
                ),
              if (!refreshing) _AboutTimes(store: widget.store, times: false),
            ],
    );
  }

  List<Widget> _content(
    BuildContext context,
    DateTime now,
    String? stop,
    String? error,
  ) {
    final term = query.trim().toLowerCase();
    final saved = searching
        ? const <ShuttleRoute>[]
        : _routes
              .where((route) => _favorites.contains(route.favoriteId))
              .toList();
    final others = _routes
        .where((route) => !saved.contains(route) && _matches(route, term))
        .toList();
    final open = RidgeListDetail.selected(context);
    Widget group(List<ShuttleRoute> routes) => RidgeGroup(
      inset: 72,
      children: [
        for (final route in routes)
          JammieRouteRow(
            key: ValueKey(route.id),
            selected: open is _Open && open.route == route.id,
            route: route,
            board: _routeBoard(now, route),
            yourStop: _routeBoard(now, route).stopId == _stops.firstOrNull,
            now: now,
            onTap: () =>
                openRoute(context, route, widget.store, stopId: _stopOn(route)),
            onLongPress: () => toggleSaved(route),
          ),
      ],
    );

    return [
      if (stop == null)
        _ChooseStop(
          stops: jammieStopChoices(_routes),
          onChoose: useStop,
          onAll: chooseStop,
        )
      else
        DepartureBoard(
          key: ValueKey(stop),
          store: widget.store,
          board: _board(now, stop),
          now: now,
          onOpen: (trip) =>
              openRoute(context, trip.route, widget.store, trip: trip),
          isOpen: (trip) => open == _openId(trip.route.id, trip),
          onDay: () => _openDay(_board(now, stop)),
          beside: _board(now, stop).beside((id) => _board(now, id)),
          onStop: useStop,
        ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.m),
          child: RidgeNote(
            error,
            action: 'Try again',
            onAction: () => refresh(force: true),
          ),
        ),
      RidgeColumns(
        flow: true,
        maxColumns: 2,
        minWidth: jammieColumn,
        gap: RidgeSpace.xl,
        runGap: 0,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const RidgeSection('Plan a trip'),
              const SizedBox(height: 6),
              RidgeSearchField(
                hint: 'Where do you want to go?',
                icon: PhosphorIconsRegular.path,
                trailing: Icon(
                  PhosphorIconsRegular.arrowRight,
                  size: 18,
                  color: context.rc.ink3,
                ),
                onTap: () => ridgePush<void>(
                  context,
                  ShuttleJourneyPage(
                    store: widget.store,
                    initialOriginStop: stop,
                    askDestination: true,
                  ),
                ),
              ),
              if (saved.isNotEmpty) ...[
                const RidgeSection('Saved routes'),
                const SizedBox(height: 6),
                group(saved),
              ],
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ShuttleRouteListHeader(
                title: saved.isEmpty ? 'All routes' : 'Other routes',
                search: search,
                searching: searching,
                onSearch: (value) => setState(() => query = value),
                onToggle: toggleSearch,
              ),
              if (others.isNotEmpty)
                group(others)
              else if (searching)
                const RidgeEmpty(
                  compact: true,
                  icon: PhosphorIconsRegular.magnifyingGlass,
                  title: 'No routes found',
                  message: 'Try a stop name, residence or route number.',
                )
              else
                Text('Every route is saved above.', style: context.type.meta),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              JammieNotes(store: widget.store),
              _AboutTimes(store: widget.store),
            ],
          ),
        ],
      ),
    ];
  }
}

/// Beside the board until something is opened: the route of the next bus.
///
/// It stays on that route while the student reads it, and moves only when they
/// change their stop.
class _NextRoute extends StatefulWidget {
  const _NextRoute({required this.store, required this.visiting});

  final CampusStore store;
  final String? visiting;

  @override
  State<_NextRoute> createState() => _NextRouteState();
}

class _NextRouteState extends State<_NextRoute> {
  ({String stop, ShuttleRoute route})? shown;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.store, widget.store.content]),
    builder: (context, _) {
      final visitor =
          !_hasTimes(widget.store.routes) && widget.store.content.needsAccount;
      final stop = _stopsFor(widget.store, widget.visiting).firstOrNull;
      if (stop != shown?.stop) shown = null;
      if (shown == null && stop != null) {
        final next = jammieBoard(
          widget.store.routes,
          stop,
          ClockScope.now(context),
          published: JammieAdviceScope.holidays(context),
        ).trips.firstOrNull;
        if (next != null) shown = (stop: stop, route: next.route);
      }
      return switch (shown) {
        (:final stop, :final route) => TimetablePage(
          key: ValueKey((stop, route.id)),
          route: route,
          store: widget.store,
          stopId: stop,
        ),
        null => ColoredBox(
          color: context.rc.canvas,
          child: Center(
            child: SingleChildScrollView(
              child: RidgeEmpty(
                title: visitor ? 'No times to show here' : 'No route open',
                message: visitor
                    ? 'Pick one of UCT’s timetables. It opens on its own page.'
                    : stop == null
                    ? 'Choose your stop or a route to see its times here.'
                    : 'Choose a route to see its times here.',
              ),
            ),
          ),
        ),
      };
    },
  );
}

/// The first visit: one question, answered with one tap.
class _ChooseStop extends StatelessWidget {
  const _ChooseStop({
    required this.stops,
    required this.onChoose,
    required this.onAll,
  });

  final List<JammieStopChoice> stops;
  final ValueChanged<String> onChoose;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) {
    final busiest = [...stops]
      ..sort((a, b) => b.routes.length.compareTo(a.routes.length));
    final shown = busiest.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Where do you catch it?', style: context.type.heading),
        const SizedBox(height: 4),
        Text(
          'Choose your stop to see its next bus here.',
          style: context.type.meta,
        ),
        const SizedBox(height: RidgeSpace.m),
        RidgeCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final stop in shown) ...[
                JammieStopRow(
                  stop: stop,
                  gutter: RidgeSpace.l,
                  onTap: () => onChoose(stop.id),
                ),
                Divider(
                  indent: RidgeSpace.l,
                  endIndent: RidgeSpace.l,
                  color: context.rc.line.withValues(alpha: .7),
                ),
              ],
              RidgePress(
                onTap: onAll,
                depth: .985,
                child: SizedBox(
                  height: 52,
                  child: Center(
                    child: Text(
                      'See all ${stops.length} stops',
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
    );
  }
}

/// What UCT publishes for everybody: its timetables and its notes. It gives its
/// stops, and the links that Ridge reads times from, to accounts only.
class _Visitor extends StatelessWidget {
  const _Visitor({required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final sheets = JammieAdviceScope.sheets(context);
    final portal = store.studentPortal;
    final ended = portal.session == StudentSession.ended;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: RidgeSpace.s),
        RidgeSignIn.section(
          title: 'See the next bus from your stop',
          message: ended
              ? 'Sign in again to see the next bus from your stop.'
              : 'And plan a trip with the Jammie.',
          scene: DeskScene.map,
          ended: ended,
          onSignIn: () => StudentLoginPage.open(context, portal),
        ),
        if (sheets.isNotEmpty) ...[
          const RidgeSection('UCT’s timetables'),
          JammieSheetRows(sheets),
        ],
        JammieNotes(store: store, sheets: false),
      ],
    );
  }
}

/// What the times are, once, at the end of the page.
class _AboutTimes extends StatelessWidget {
  const _AboutTimes({required this.store, this.times = true});

  final CampusStore store;

  /// Whether there are any times on the page.
  final bool times;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: RidgeSpace.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (times)
          Text(
            'These are UCT’s timetable times. Buses can run late.',
            style: context.type.meta,
          ),
        RidgeButton(
          label: 'Route maps',
          icon: PhosphorIconsRegular.mapTrifold,
          variant: RidgeButtonStyle.quiet,
          small: true,
          onPressed: () => JammieMapsPage.open(context, store),
        ),
      ],
    ),
  );
}

class _FirstLoad extends StatelessWidget {
  const _FirstLoad({required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ValueListenableBuilder(
        valueListenable: store.shuttleProgress,
        builder: (context, progress, _) => Semantics(
          liveRegion: true,
          child: Text(
            progress.total == 0
                ? 'Getting UCT’s timetables'
                : 'Getting UCT’s timetables, ${progress.completed} of ${progress.total}',
            style: context.type.meta,
          ),
        ),
      ),
      const SizedBox(height: RidgeSpace.m),
      const RidgeSkeleton(
        child: Column(
          children: [
            SkeletonBlock(
              width: double.infinity,
              height: 236,
              radius: RidgeRadius.card,
            ),
            SizedBox(height: RidgeSpace.m),
            SkeletonBlock(
              width: double.infinity,
              height: 248,
              radius: RidgeRadius.card,
            ),
          ],
        ),
      ),
    ],
  );
}
