import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus/building.dart';
import '../../data/campus/building_source.dart';
import '../../data/campus/uct_content.dart';
import '../../data/live/live.dart';
import '../../data/trouble.dart';
import '../../data/shuttles/shuttle_journeys.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import '../services/content_status.dart' show contentAge;
import '../student/student_login_page.dart';
import 'campus_explorer.dart';
import 'campus_kind.dart';
import 'campus_sheet.dart';
import 'places_page.dart';

enum PlaceCollection { all, saved, recent, nearby }

/// Why the student's location is not known, in terms of what they can do.
enum LocationProblem {
  off('Location is switched off on this phone.'),
  denied('Ridge isn’t allowed to use your location.'),
  blocked('Location is blocked for Ridge in your phone’s settings.'),
  unavailable('Ridge couldn’t find you. Try again outside.');

  const LocationProblem(this.message);

  final String message;

  /// Asking again does nothing for these two; the phone's settings do.
  Future<bool> Function()? get openSettings => switch (this) {
    off => Geolocator.openLocationSettings,
    blocked => Geolocator.openAppSettings,
    _ => null,
  };
}

String placeDistance(CampusStore store, LatLng origin, CampusPosition place) =>
    distanceLabel(store, origin, LatLng(place.latitude!, place.longitude!));

String distanceLabel(CampusStore store, LatLng origin, LatLng point) {
  final meters = _metres(origin, point);
  if (store.miles) return '${(meters / 1609.344).toStringAsFixed(2)} mi away';

  return meters < 1000
      ? '${meters.round()} m away'
      : '${(meters / 1000).toStringAsFixed(1)} km away';
}

double _metres(LatLng a, LatLng b) => Geolocator.distanceBetween(
  a.latitude,
  a.longitude,
  b.latitude,
  b.longitude,
);

/// The directory in the campus sheet: how many places the map is showing, four
/// ways to look at them, and the list itself.
class CampusPlaceBrowser extends StatefulWidget {
  const CampusPlaceBrowser({
    super.key,
    required this.store,
    required this.onSelect,
    required this.onLocate,
    required this.location,
    this.locationProblem,
    this.campus,
    this.category,
    this.everywhere,
    this.onEverywhere,
    this.collection = PlaceCollection.all,
    this.onCollection,
    this.only,
    this.stops,
    this.onStop,
    this.query = '',
    this.onClearQuery,
    this.onOpen,
    this.onMeasured,
    this.availabilityFailed = false,
    this.onRetryAvailability,
    this.bottomPadding = RidgeSpace.xl,
  });

  final CampusStore store;
  final ValueChanged<CampusPosition> onSelect;
  final Future<LatLng?> Function() onLocate;
  final LatLng? location;
  final LocationProblem? locationProblem;
  final String? campus;
  final String? category;

  /// Whether the list reaches across UCT. Null lets [reachesAcross] decide.
  final bool? everywhere;
  final ValueChanged<bool>? onEverywhere;
  final PlaceCollection collection;
  final ValueChanged<PlaceCollection>? onCollection;

  /// The members of a cluster that cannot be pulled apart by zooming.
  final Set<String>? only;

  /// Set while the map shows Jammie stops instead of places.
  final List<JourneyStop>? stops;
  final ValueChanged<JourneyStop>? onStop;
  final String query;
  final VoidCallback? onClearQuery;

  /// Raises the sheet far enough to read the list.
  final VoidCallback? onOpen;
  final void Function(double title, double header)? onMeasured;
  final bool availabilityFailed;
  final VoidCallback? onRetryAvailability;
  final double bottomPadding;

  /// Search, Saved and Recent reach across UCT. Browsing follows the map until
  /// the student asks for more.
  static bool reachesAcross(
    PlaceCollection collection, {
    required bool query,
  }) =>
      query ||
      collection == PlaceCollection.saved ||
      collection == PlaceCollection.recent;

  @override
  State<CampusPlaceBrowser> createState() => _CampusPlaceBrowserState();
}

class _CampusPlaceBrowserState extends State<CampusPlaceBrowser> {
  bool locating = false;
  bool refreshing = false;
  LatLng? found;

  LatLng? get location => widget.location ?? found;

  bool get searching => widget.query.trim().isNotEmpty;

  bool get allCampuses =>
      widget.everywhere ??
      CampusPlaceBrowser.reachesAcross(widget.collection, query: searching);

  Future<void> locate() async {
    setState(() => locating = true);
    final value = await widget.onLocate();
    if (!mounted) return;

    setState(() {
      locating = false;
      found = value;
    });
  }

  Future<void> refresh() async {
    setState(() => refreshing = true);
    await widget.store.content.refresh(force: true);
    if (!mounted) return;

    setState(() => refreshing = false);
    if (widget.store.content.trouble case final trouble?) {
      showRidgeTrouble(context, trouble, onRetry: refresh);
    } else {
      showRidgeToast(context, 'Places updated.');
    }
  }

  List<CampusPosition> places(CampusExplorer directory) {
    final recent =
        widget.store.preferences.getStringList('campusRecentPlaces') ?? [];
    final saved = widget.store.favorites;
    final places = directory
        .search(
          query: widget.query,
          campus: allCampuses ? null : widget.campus,
          category: searching ? null : widget.category,
          only: widget.only,
        )
        .where(
          (p) => switch (widget.collection) {
            PlaceCollection.all => true,
            PlaceCollection.saved => saved.contains('position:${p.id}'),
            PlaceCollection.recent => recent.contains(p.id),
            PlaceCollection.nearby => p.mapped && location != null,
          },
        )
        .toList();
    if (widget.collection == PlaceCollection.recent) {
      places.sort(
        (a, b) => recent.indexOf(a.id).compareTo(recent.indexOf(b.id)),
      );
    } else if (widget.collection == PlaceCollection.nearby &&
        location != null) {
      final distances = {
        for (final p in places)
          p.id: _metres(location!, LatLng(p.latitude!, p.longitude!)),
      };
      places.sort((a, b) => distances[a.id]!.compareTo(distances[b.id]!));
    }
    return places;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.store, widget.store.content]),
    builder: (context, _) {
      final directory = CampusExplorer(widget.store.content);
      final map = widget.store.content.maps
          .where((m) => m.id == widget.campus)
          .firstOrNull;
      final unloaded = widget.store.content.positions.isEmpty;
      // UCT's own places are for accounts; its list of buildings is not.
      final visitor = unloaded && widget.store.content.needsAccount;
      final list = widget.stops == null ? places(directory) : const [];
      return CampusSheetLayout(
        opensAt: SheetRest.half,
        contents: [
          widget.query.trim(),
          if (!allCampuses) widget.campus,
          widget.category,
          widget.collection.name,
          ...?widget.only,
          if (widget.stops != null) 'stops',
        ].join('/'),
        header: CampusSheetHeader(
          key: const ValueKey('campus-explore-peek'),
          brief: true,
          onMeasured: widget.onMeasured ?? (_, _) {},
          title: _title(
            context,
            visitor
                ? _buildingCount()
                : unloaded
                ? 'Couldn’t load campus places'
                : _headline(list.length, map),
          ),
          child: visitor
              ? _visitor(context)
              : unloaded
              ? _unloaded(context)
              : widget.stops == null
              ? _views()
              : const SizedBox(height: RidgeSpace.m),
        ),
        slivers: visitor
            ? [_buildings(), _end()]
            : unloaded
            ? const []
            : widget.stops == null
            ? _placeSlivers(context, directory, map, list.cast())
            : [_stopList(context), _end()],
      );
    },
  );

  String _headline(int count, UctMap? map) {
    String counted(String one, [String? many]) =>
        '$count ${count == 1 ? one : many ?? '${one}s'}';

    if (widget.stops case final stops?) {
      return '${stops.length} Jammie ${stops.length == 1 ? 'stop' : 'stops'}';
    }
    if (searching) {
      return count == 0 ? 'No matches' : counted('match', 'matches');
    }
    if (widget.only != null) return '${counted('place')} here';

    switch (widget.collection) {
      case PlaceCollection.saved:
        return count == 0 ? 'Saved places' : counted('saved place');
      case PlaceCollection.recent:
        return 'Places you opened';
      case PlaceCollection.nearby:
        return location == null ? 'Places near you' : 'Closest to you';
      case PlaceCollection.all:
        final name = shortCampusName(map?.name ?? 'UCT');
        final place = allCampuses
            ? 'across UCT'
            : '${name.contains('Campus') ? 'on' : 'at'} $name';
        final category = map?.categories
            .where((c) => c.id == widget.category)
            .firstOrNull;
        if (category == null) return '${counted('place')} $place';

        final kind = CampusKind.of(category.name);
        return '${switch (kind) {
          CampusKind.parking => counted('parking area'),
          CampusKind.medical => counted('medical facility', 'medical facilities'),
          CampusKind.other when count == 1 => counted('place'),
          _ => counted(kind.label.toLowerCase(), shortCategoryName(category.name).toLowerCase()),
        }} $place';
    }
  }

  Widget _title(BuildContext context, String text) => RidgePress(
    label: widget.onOpen == null ? text : '$text. Show the list',
    onTap: widget.onOpen,
    depth: .99,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: RidgeSpace.gutter),
      child: AnimatedSwitcher(
        duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topLeft,
          children: [
            for (final child in previous)
              Positioned(left: 0, right: 0, child: child),
            ?current,
          ],
        ),
        child: SizedBox(
          key: ValueKey(text),
          width: double.infinity,
          child: Text(text, style: context.type.heading),
        ),
      ),
    ),
  );

  Widget _views() => Padding(
    padding: const EdgeInsets.fromLTRB(
      RidgeSpace.gutter,
      RidgeSpace.m,
      RidgeSpace.gutter,
      RidgeSpace.m,
    ),
    child: RidgeSegment<PlaceCollection>(
      value: widget.collection,
      values: const {
        PlaceCollection.all: 'All',
        PlaceCollection.saved: 'Saved',
        PlaceCollection.recent: 'Recent',
        PlaceCollection.nearby: 'Nearby',
      },
      onChanged: (value) => widget.onCollection?.call(value),
    ),
  );

  List<Building> _found() => [
    for (final building in widget.store.buildings)
      if (building.matches(widget.query.trim())) building,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  String _buildingCount() {
    if (widget.store.buildings.isEmpty) return 'UCT’s buildings and offices';

    final count = _found().length;
    if (!searching) return '$count buildings and offices';
    return switch (count) {
      0 => 'No matches',
      1 => '1 match',
      _ => '$count matches',
    };
  }

  Widget _visitor(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      RidgeSpace.gutter,
      RidgeSpace.xs,
      RidgeSpace.gutter,
      RidgeSpace.m,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Sign in to see UCT’s places and Jammie stops on the map.',
          style: context.type.meta,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: RidgeButton(
            label: RidgeAccount.uct.action,
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: () =>
                StudentLoginPage.open(context, widget.store.studentPortal),
          ),
        ),
      ],
    ),
  );

  /// Loading, not loaded and nothing found are three different things here too.
  Widget _buildings() {
    final feed = widget.store.live.feed(buildingDirectory);
    return LiveBuilder(
      feed: feed,
      builder: (context, state) {
        if (widget.store.buildings.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: RidgeSpace.gutter,
              ),
              child: state is LiveWaiting
                  ? const RidgeSkeleton(
                      child: SkeletonBlock(width: double.infinity, height: 180),
                    )
                  : LiveMissingNote(feed, what: 'Buildings'),
            ),
          );
        }
        final found = _found();
        if (found.isEmpty) {
          return SliverToBoxAdapter(
            child: RidgeEmpty(
              compact: true,
              title: 'No building by that name',
              message: 'Try a shorter name, or only part of it.',
              action: widget.onClearQuery == null
                  ? null
                  : RidgeButton(
                      label: 'Clear search',
                      variant: RidgeButtonStyle.tonal,
                      onPressed: widget.onClearQuery,
                    ),
            ),
          );
        }
        return SliverMainAxisGroup(
          slivers: [
            SliverList.separated(
              itemCount: found.length,
              separatorBuilder: _divider,
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: BuildingTile(
                  building: found[index],
                  store: widget.store,
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                RidgeSpace.gutter,
                RidgeSpace.m,
                RidgeSpace.gutter,
                0,
              ),
              sliver: SliverToBoxAdapter(child: LiveSourceLine(feed)),
            ),
          ],
        );
      },
    );
  }

  Widget _unloaded(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      RidgeSpace.gutter,
      RidgeSpace.xs,
      RidgeSpace.gutter,
      RidgeSpace.m,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(switch (widget.store.content.trouble) {
          final trouble? => troubleWords(trouble),
          null => 'Check your connection and try again.',
        }, style: context.type.meta),
        const SizedBox(height: RidgeSpace.m),
        RidgeColumns(
          minWidth: 130,
          maxColumns: 2,
          gap: RidgeSpace.s,
          children: [
            RidgeButton(
              label: 'Try again',
              loading: refreshing || widget.store.content.loading,
              onPressed: refresh,
            ),
            RidgeButton(
              label: 'Building list',
              variant: RidgeButtonStyle.tonal,
              onPressed: () =>
                  ridgePush<void>(context, PlacesPage(store: widget.store)),
            ),
          ],
        ),
      ],
    ),
  );

  List<Widget> _placeSlivers(
    BuildContext context,
    CampusExplorer directory,
    UctMap? map,
    List<CampusPosition> places,
  ) {
    final nearby = widget.collection == PlaceCollection.nearby;
    if (nearby && location == null) {
      final problem = widget.locationProblem;
      final settings = problem?.openSettings;
      return [
        SliverToBoxAdapter(
          child: RidgeEmpty(
            compact: true,
            icon: problem == null
                ? PhosphorIconsDuotone.navigationArrow
                : PhosphorIconsDuotone.gpsSlash,
            title: problem == null
                ? 'What is close to you?'
                : 'Ridge doesn’t know where you are',
            message: problem == null
                ? 'Ridge uses your location once, to sort this list.'
                : '${problem.message} You can still search.',
            action: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (settings != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: RidgeSpace.xs),
                    child: RidgeButton(
                      label: 'Open settings',
                      onPressed: () => settings(),
                    ),
                  ),
                RidgeButton(
                  label: problem == null ? 'Use my location' : 'Try again',
                  variant: settings == null
                      ? RidgeButtonStyle.primary
                      : RidgeButtonStyle.quiet,
                  loading: locating,
                  onPressed: locate,
                ),
              ],
            ),
          ),
        ),
        _end(),
      ];
    }
    return [
      SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.availabilityFailed)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  RidgeSpace.gutter,
                  0,
                  RidgeSpace.gutter,
                  RidgeSpace.s,
                ),
                child: RidgeNote(
                  'Ridge can’t see which are free right now. The list shows '
                  'all of them.',
                  action: 'Try again',
                  onAction: widget.onRetryAvailability,
                ),
              ),
            if (nearby)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: RidgeSpace.gutter,
                ),
                child: Text(
                  'Distances are in a straight line. Walking is further.',
                  style: context.type.meta,
                ),
              ),
            // Nothing to widen once every campus came up empty.
            if (map != null &&
                widget.only == null &&
                widget.onEverywhere != null &&
                (places.isNotEmpty || !allCampuses))
              _scope(map),
          ],
        ),
      ),
      if (places.isEmpty)
        SliverToBoxAdapter(child: _empty())
      else
        SliverList.separated(
          itemCount: places.length,
          separatorBuilder: _divider,
          itemBuilder: (context, index) =>
              _row(context, directory, places[index]),
        ),
      if (!searching && widget.collection == PlaceCollection.all)
        SliverToBoxAdapter(child: _source(context)),
      _end(),
    ];
  }

  Widget _divider(BuildContext context, int _) => Divider(
    indent: 68,
    endIndent: RidgeSpace.gutter,
    color: context.rc.line.withValues(alpha: .7),
  );

  Widget _scope(UctMap map) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: RidgeSpace.gutter),
    child: RidgeButton(
      label: allCampuses
          ? 'Show only ${shortCampusName(map.name)}'
          : 'Show all campuses',
      icon: allCampuses
          ? PhosphorIconsRegular.mapPinLine
          : PhosphorIconsRegular.globe,
      variant: RidgeButtonStyle.quiet,
      small: true,
      onPressed: () => widget.onEverywhere!(!allCampuses),
    ),
  );

  Widget _row(
    BuildContext context,
    CampusExplorer directory,
    CampusPosition place,
  ) {
    final kind = directory.kindOf(place);
    // Under "4 parking areas", every row would say "Parking".
    final filter = searching
        ? null
        : widget.store.content.maps
              .expand((map) => map.categories)
              .where((c) => c.id == widget.category)
              .firstOrNull;
    final said = filter != null && CampusKind.of(filter.name) == kind;
    return Padding(
      key: ValueKey(place.id),
      padding: const EdgeInsets.only(left: 4),
      child: RidgeRow(
        leading: KindMark(kind),
        title: place.name,
        titleLines: 4,
        subtitle: [
          if (!said) kind.label,
          if (allCampuses) shortCampusName(directory.campusName(place)),
          if (!place.mapped)
            'Not on the map'
          else if (location != null)
            placeDistance(widget.store, location!, place),
        ].join(' · '),
        trailing: FavoriteButton(
          store: widget.store,
          id: 'position:${place.id}',
        ),
        onTap: () => widget.onSelect(place),
      ),
    );
  }

  Widget _stopList(BuildContext context) {
    final stops = widget.stops!;
    return SliverList.separated(
      itemCount: stops.length,
      separatorBuilder: _divider,
      itemBuilder: (context, index) {
        final stop = stops[index];
        final point = stop.point;
        return Padding(
          padding: const EdgeInsets.only(left: 4, right: 4),
          child: RidgeRow(
            leading: KindMark(CampusKind.stop, hollow: stop.landmark),
            title: stop.name,
            titleLines: 4,
            subtitle: [
              if (stop.landmark) 'Exact spot not known' else 'Jammie stop',
              if (point != null && location != null)
                distanceLabel(
                  widget.store,
                  location!,
                  LatLng(point.latitude, point.longitude),
                ),
            ].join(' · '),
            onTap: () => widget.onStop?.call(stop),
          ),
        );
      },
    );
  }

  Widget _empty() {
    final (title, message) = searching
        ? ('No place called that', 'Try a shorter name, or what it is for.')
        : switch (widget.collection) {
            PlaceCollection.saved => (
              'Keep places here',
              'Tap the bookmark on a place you go to often.',
            ),
            PlaceCollection.recent => (
              'Nothing opened yet',
              'The places you open show up here.',
            ),
            _ => ('No places here', 'Try another filter or all campuses.'),
          };
    return RidgeEmpty(
      compact: true,
      title: title,
      message: message,
      action: searching && widget.onClearQuery != null
          ? RidgeButton(
              label: 'Clear search',
              variant: RidgeButtonStyle.tonal,
              onPressed: widget.onClearQuery,
            )
          : null,
    );
  }

  Widget _source(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        RidgeSpace.gutter,
        RidgeSpace.l,
        RidgeSpace.gutter,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.store.content.updatedAt == null
                ? 'This list may be old. Ridge hasn’t checked it with UCT yet.'
                : 'From UCT’s campus directory. ${contentAge(widget.store.content)}.',
            style: context.type.meta,
          ),
          if (!widget.store.content.needsAccount)
            RidgeButton(
              label: 'Check for changes',
              variant: RidgeButtonStyle.quiet,
              small: true,
              loading: refreshing,
              onPressed: refresh,
            ),
        ],
      ),
    );
  }

  Widget _end() =>
      SliverToBoxAdapter(child: SizedBox(height: widget.bottomPadding));
}
