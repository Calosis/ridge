import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals, setEquals;
import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/shuttles/shuttle_departures.dart';
import '../../data/shuttles/shuttle_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_refresh.dart';
import 'shuttle_components.dart';
import 'shuttle_live.dart';
import 'shuttle_route_list_header.dart';
import 'timetables/timetable_page.dart';

export 'timetables/full_table_page.dart';
export 'timetables/timetable_page.dart';

class ShuttlesPage extends StatefulWidget {
  const ShuttlesPage({super.key, required this.store});

  final CampusStore store;

  @override
  State<ShuttlesPage> createState() => _ShuttlesPageState();
}

class _ShuttlesPageState extends State<ShuttlesPage> with ShuttleLive {
  final search = TextEditingController();
  final _stops = Expando<List<String>>();
  List<ShuttleRoute> _routes = [];
  Set<String> _favorites = {};
  Map<String, String?> _boarding = {};
  String? _storeError;
  String query = '';
  bool savedOnly = false;

  List<String> stopsFor(ShuttleRoute route) =>
      _stops[route] ??= shuttleBoardingStops(route)
          .map(shuttleStopName)
          .toSet()
          .toList();

  @override
  void initState() {
    super.initState();
    _readStore();
    widget.store.addListener(_storeChanged);
  }

  @override
  void didUpdateWidget(covariant ShuttlesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store == widget.store) return;

    oldWidget.store.removeListener(_storeChanged);
    _readStore();
    widget.store.addListener(_storeChanged);
  }

  bool _readStore({bool keepRoutes = false}) {
    final store = widget.store;
    final routes = keepRoutes ? _routes : store.routes;
    final favorites = store.favorites;
    final boarding = {
      for (final route in routes) route.id: store.boardingStop(route.id),
    };
    final error = keepRoutes ? _storeError : store.shuttleError;
    if (identical(routes, _routes) &&
        setEquals(favorites, _favorites) &&
        mapEquals(boarding, _boarding) &&
        error == _storeError) {
      return false;
    }

    _routes = routes;
    _favorites = favorites;
    _boarding = boarding;
    _storeError = error;
    return true;
  }

  void _storeChanged() {
    if (_readStore(keepRoutes: refreshing)) setState(() {});
  }

  @override
  Future<void> updateTimetables({bool force = false}) async {
    try {
      await widget.store.syncShuttles(force: force);
    } finally {
      if (mounted) _readStore();
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_storeChanged);
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final now = ClockScope.now(context);
    final term = query.trim().toLowerCase();
    final saved = <ShuttleRoute>[];
    final unsaved = <ShuttleRoute>[];
    DateTime? checkedAt;
    for (final route in _routes) {
      final checked = route.checkedAt;
      if (checked != null &&
          (checkedAt == null || checked.isBefore(checkedAt))) {
        checkedAt = checked;
      }
      if (term.isNotEmpty &&
          !'${route.number} ${route.number.replaceAll(' ', '')} ${route.name} ${stopsFor(route).join(' ')}'
              .toLowerCase()
              .contains(term)) {
        continue;
      }
      if (_favorites.contains(route.favoriteId)) {
        saved.add(route);
      } else if (!savedOnly) {
        unsaved.add(route);
      }
    }
    final routes = [...saved, ...unsaved];
    final routeIndices = {
      for (final (index, route) in routes.indexed) route.id: index + 1,
    };

    return RidgeRefresh(
      onRefresh: () => refresh(force: true),
      refreshing: refreshing,
      refreshLabel: 'Refreshing Jammie',
      inlineFeedback: true,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView.builder(
          key: const PageStorageKey('jammie-routes'),
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding:
              EdgeInsets.symmetric(
                horizontal: math.max(20.0, (constraints.maxWidth - 720) / 2),
              ).copyWith(
                top: 12,
                bottom: 36 + MediaQuery.paddingOf(context).bottom,
              ),
          itemCount: routes.length + 2,
          findChildIndexCallback: (key) =>
              key is ValueKey<String> ? routeIndices[key.value] : null,
          itemBuilder: (context, index) {
            if (index == 0) {
              return ShuttleRouteListHeader(
                store: store,
                search: search,
                query: query,
                savedOnly: savedOnly,
                count: routes.length,
                now: now,
                freshness: _routes.isEmpty
                    ? 'Timetables unavailable'
                    : checkedAt == null
                    ? 'Offline timetable'
                    : shuttleFreshness(checkedAt, now),
                refreshing: refreshing,
                error: refreshing ? null : refreshError ?? _storeError,
                onRefresh: () => refresh(force: true),
                onSearch: (value) => setState(() => query = value),
                onFilter: (value) => setState(() => savedOnly = value),
              );
            }
            if (index == routes.length + 1) {
              return Column(
                children: [
                  if (_routes.isEmpty && !refreshing)
                    const EmptyState(
                      title: 'No timetables loaded',
                      message: 'Refresh or check the published UCT timetables below.',
                    )
                  else if (routes.isEmpty && !refreshing)
                    EmptyState(
                      title: savedOnly && term.isEmpty
                          ? 'No saved routes yet'
                          : 'No routes found',
                      message: savedOnly && term.isEmpty
                          ? 'Tap a bookmark to keep a route here.'
                          : 'Try a stop name, residence or route number.',
                    ),
                  const SizedBox(height: 20),
                  ShuttleTravelNote(),
                  TextButton.icon(
                    onPressed: () => openLink(context, shuttleWebsite),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('UCT route maps & service updates'),
                  ),
                  Text(
                    'All departure times are scheduled and shown in SAST.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: context.rc.ink2),
                  ),
                ],
              );
            }

            final route = routes[index - 1];
            return _ShuttleRouteRow(
              key: ValueKey(route.id),
              route: route,
              store: store,
              now: now,
              stops: stopsFor(route),
              term: term,
              saved: _favorites.contains(route.favoriteId),
              preferred: _boarding[route.id],
            );
          },
        ),
      ),
    );
  }
}

class _ShuttleRouteRow extends StatelessWidget {
  const _ShuttleRouteRow({
    super.key,
    required this.route,
    required this.store,
    required this.now,
    required this.stops,
    required this.term,
    required this.saved,
    required this.preferred,
  });

  final ShuttleRoute route;
  final CampusStore store;
  final DateTime now;
  final List<String> stops;
  final String term;
  final bool saved;
  final String? preferred;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final primaryStop = preferred == null ? null : shuttleStopName(preferred!);
    final boarding = stops.contains(primaryStop) ? primaryStop : null;
    final next = boarding == null
        ? null
        : _nextAtBoardingStop(route, preferred, now);
    final match = term.isEmpty
        ? null
        : stops.where((stop) => stop.toLowerCase().contains(term)).firstOrNull;
    final preview = {?match, ?boarding, ...stops}.take(2).toList();
    final more = stops.length - preview.length;

    final stopLines = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: [
        for (final name in preview)
          _RouteStopLine(
            name: name,
            boarding: name == boarding,
            emphasized: name == match,
          ),
        if (next != null)
          _RouteStopLine(
            name: 'Next at ${next.time}',
            semanticsLabel: 'Next scheduled departure at ${next.time}',
            icon: Icons.schedule_rounded,
            emphasized: true,
          ),
      ],
    );
    final details = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (more > 0)
          DecoratedBox(
            decoration: ShapeDecoration(
              color: c.fynbos.withValues(alpha: .10),
              shape: const StadiumBorder(),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                '+$more\u00a0${more == 1 ? 'stop' : 'stops'}',
                semanticsLabel: '$more more stops',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: c.fynbos,
                ),
              ),
            ),
          ),
        Icon(Icons.chevron_right_rounded, color: c.ink2, size: 17),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: c.surface,
        shape: ridgeShape(18, side: BorderSide(color: c.line)),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            InkWell(
              onTap: () => _openTimetable(context, route, store),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 42),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 38),
                        child: ShuttleRouteHeading(
                          number: route.number,
                          child: Text(
                            route.name,
                            style: TextStyle(
                              color: c.ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (preview.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Divider(height: 1, color: c.line),
                      const SizedBox(height: 8),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final scaledText = MediaQuery.textScalerOf(context)
                              .scale(12.5);
                          if (more > 0 &&
                              constraints.maxWidth < scaledText * 16) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                stopLines,
                                const SizedBox(height: 6),
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: details,
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: stopLines),
                              const SizedBox(width: 8),
                              details,
                            ],
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
            PositionedDirectional(
              top: 5,
              end: 3,
              child: IconButton(
                tooltip: saved ? 'Remove from saved' : 'Save',
                color: saved ? c.fynbos : c.ink2,
                onPressed: () => store.toggleFavorite(route.favoriteId),
                icon: AnimatedSwitcher(
                  duration: context.reduceMotion
                      ? Duration.zero
                      : RidgeMotion.quick,
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: Icon(
                    saved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    key: ValueKey(saved),
                    size: 20,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteStopLine extends StatelessWidget {
  const _RouteStopLine({
    required this.name,
    this.boarding = false,
    this.emphasized = false,
    this.semanticsLabel,
    this.icon,
  });

  final String name;
  final bool boarding;
  final bool emphasized;
  final String? semanticsLabel;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            icon ??
                (boarding ? Icons.place_rounded : Icons.trip_origin_rounded),
            color: boarding || emphasized ? c.fynbos : c.ink2,
            size: 13,
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            boarding ? 'Board at $name' : name,
            style: TextStyle(
              color: boarding || emphasized ? c.ink : c.ink2,
              fontSize: 12.5,
              height: 1.35,
              fontWeight: emphasized || boarding
                  ? FontWeight.w600
                  : FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }
}

void _openTimetable(
  BuildContext context,
  ShuttleRoute route,
  CampusStore store,
) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) => TimetablePage(route: route, store: store),
  ),
);

ShuttleDeparture? _nextAtBoardingStop(
  ShuttleRoute route,
  String? stop,
  DateTime now,
) {
  if (stop == null ||
      ShuttleServicePeriod.parse(route.notice)?.contains(now) == false) {
    return null;
  }

  final minute = shuttleMinute(now);
  return shuttleDepartures(
    route: route,
    stop: stop,
    day: now,
  ).where((departure) => !departure.at.isBefore(minute)).firstOrNull;
}

class RouteTile extends StatelessWidget {
  const RouteTile({super.key, required this.route, required this.store});

  final ShuttleRoute route;
  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final savedStop = store.boardingStop(route.id);
    final next = _nextAtBoardingStop(route, savedStop, now);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ShuttleCard(
        padding: EdgeInsets.zero,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          leading: ShuttleRouteBadge(route.number),
          title: Text(
            route.name,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              next != null
                  ? '${next.time} from ${shuttleStopName(savedStop!)} · scheduled'
                  : savedStop != null
                  ? 'From ${shuttleStopName(savedStop)}'
                  : route.stops.split(' · ').map(shuttleStopName).join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: next != null ? context.rc.fynbos : context.rc.ink2,
              ),
            ),
          ),
          trailing: FavoriteButton(store: store, id: route.favoriteId),
          onTap: () => _openTimetable(context, route, store),
        ),
      ),
    );
  }
}
