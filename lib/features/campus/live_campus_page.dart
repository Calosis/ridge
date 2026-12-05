import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../api/maps/tile_source.dart';
import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../data/shuttles/shuttle_journeys.dart';
import '../../data/shuttles/shuttle_places.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../shuttles/journeys/shuttle_journey_page.dart';
import 'campus_explorer.dart';
import 'campus_map_toolbar.dart';
import 'campus_marker_clusters.dart';
import 'campus_marker_layer.dart';
import 'campus_place_browser.dart';
import 'campus_place_details.dart';
import 'map_overlay_morph.dart';

class LiveCampusPage extends StatefulWidget {
  const LiveCampusPage({
    super.key,
    required this.store,
    this.initialPosition,
    this.initialSearch,
    this.onMapPointerDown,
  });

  final CampusStore store;
  final String? initialPosition;
  final String? initialSearch;
  final ValueChanged<int>? onMapPointerDown;

  @override
  State<LiveCampusPage> createState() => _LiveCampusPageState();
}

class _LiveCampusPageState extends State<LiveCampusPage> {
  final controller = MapController();
  final markerClusters = CampusMarkerClusters();
  String? campus;
  String? category;
  String? selection;
  bool ready = false;
  bool locating = false;
  bool tilesUnavailable = false;
  int tileRevision = 0;
  bool overlaysCompact = false;
  List<JourneyStop> shuttlePins = [];
  LatLng? me;
  final live = <String, Map<String, dynamic>>{};

  CampusExplorer get directory => CampusExplorer(widget.store.content);

  UctMap? get activeMap =>
      widget.store.content.maps.where((m) => m.id == campus).firstOrNull ??
      widget.store.content.maps.firstOrNull;

  List<CampusPosition> get places =>
      directory.search(campus: activeMap?.id, category: category);

  @override
  void initState() {
    super.initState();
    rootBundle
        .loadString('assets/data/shuttle_stops.json', cache: false)
        .then((source) {
          if (mounted) setState(() => shuttlePins = parseJourneyStops(source));
        })
        .catchError((_) {});
    selection = widget.initialPosition;
    campus = widget.store.content.maps
        .where((m) => m.positionIds.contains(selection))
        .firstOrNull
        ?.id;
    if (widget.initialSearch case final query?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) browse(search: true, query: query);
      });
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void message(String text) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void setOverlaysCompact(bool value) {
    if (overlaysCompact == value) return;

    setState(() => overlaysCompact = value);
    RidgeMapExplorationNotification(exploring: value).dispatch(context);
  }

  void onMapEvent(MapEvent event) {
    // Camera fitting, selecting a pin and locating are deliberate UI actions.
    // Only direct exploration should tuck the controls away.
    if (MediaQuery.accessibleNavigationOf(context)) return;
    if (event is! MapEventWithMove) return;

    switch (event.source) {
      case MapEventSource.onDrag:
      case MapEventSource.onMultiFinger:
      case MapEventSource.scrollWheel:
      case MapEventSource.doubleTapZoomAnimationController:
      case MapEventSource.doubleTapHold:
      case MapEventSource.cursorKeyboardRotation:
      case MapEventSource.keyboard:
        setOverlaysCompact(true);
      default:
        break;
    }
  }

  void select(CampusPosition place) {
    setOverlaysCompact(false);
    final map = directory.campusOf(place);
    setState(() {
      campus = map?.id ?? campus;
      category = null;
      selection = place.id;
    });
    final recent =
        widget.store.preferences.getStringList('campusRecentPlaces') ?? [];
    widget.store.preferences.setStringList(
      'campusRecentPlaces',
      [place.id, ...recent.where((id) => id != place.id)].take(12).toList(),
    );
    if (ready && place.mapped) focus([place], maxZoom: 17.5);
  }

  void focus(List<CampusPosition> list, {double maxZoom = 17}) {
    final points = list
        .where((p) => p.mapped)
        .map((p) => LatLng(p.latitude!, p.longitude!))
        .toList();
    if (!ready || points.isEmpty) return;

    final size = context.size ?? MediaQuery.sizeOf(context);
    // Fit into the actual clear map area, above the peek and below the toolbar.
    final short = size.height < 500;
    controller.fitCamera(
      CameraFit.coordinates(
        coordinates: points,
        maxZoom: maxZoom,
        padding: EdgeInsets.fromLTRB(
          48,
          short ? 125 : 180,
          48,
          short
              ? 125
              : selection == null
              ? 240
              : 320,
        ),
      ),
    );
  }

  Future<LatLng?> locate() async {
    if (locating) return me;

    setState(() => locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const FormatException(
          'Turn on location services, then try again.',
        );
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const FormatException(
          'Location permission is off. You can still search every campus place.',
        );
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return null;
      setState(() => me = LatLng(position.latitude, position.longitude));
      return me;
    } catch (e) {
      message(
        e is FormatException
            ? e.message
            : 'Your location isn’t available. Try again outdoors.',
      );
      return null;
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Future<void> availability(CampusCategory cat) async {
    try {
      final data = await widget.store.studentPortal.livePositions(cat.service);
      if (!mounted) return;
      final rows = records(data['positions']);
      setState(() {
        for (final row in rows) {
          live[(row['locRef'] ?? row['locationRef'] ?? '').toString()] = row;
        }
      });
      if (rows.isEmpty) {
        message(
          'No live availability was returned. You can still browse the labs.',
        );
      }
    } catch (_) {
      message(
        'Live availability didn’t load. Choose the category again to retry.',
      );
    }
  }

  void browse({
    PlaceCollection collection = PlaceCollection.all,
    bool search = false,
    String query = '',
    Set<String>? only,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => CampusPlaceBrowser(
        store: widget.store,
        // Search, Saved and Recent start across all campuses. Browsing follows
        // the map's filters, with an explicit option to broaden the scope.
        campus: activeMap?.id,
        category: search || collection != PlaceCollection.all ? null : category,
        collection: collection,
        autofocus: search && query.isEmpty,
        initialQuery: query,
        location: me,
        onLocate: locate,
        onSelect: select,
        only: only,
        allCampuses: search || collection != PlaceCollection.all,
      ),
    );
  }

  void shuttleDetails(JourneyStop stop) {
    final routes = widget.store.routes
        .where(
          (r) => r.tabs.any(
            (t) => t.sections.any(
              (s) => s.headers.any((h) => shuttleStopId(h) == stop.id),
            ),
          ),
        )
        .toList();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(stop.name, style: RidgeType.display(28)),
              const SizedBox(height: 10),
              Text(
                stop.landmark
                    ? 'Nearby landmark · actual boarding point unconfirmed'
                    : 'Jammie pickup / drop-off point',
                style: TextStyle(
                  color: context.rc.fynbos,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                stop.locationNote ??
                    'Check the signs for your route and boarding bay.',
              ),
              const SizedBox(height: 18),
              const Text(
                'Routes serving this stop',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              for (final route in routes)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.directions_bus_outlined),
                  title: Text('Route ${route.number} · ${route.name}'),
                  onTap: () => openLink(sheet, route.sourceUrl),
                  trailing: const Icon(Icons.open_in_new, size: 16),
                ),
              const SizedBox(height: 12),
              RidgeButton(
                label: 'Plan a trip here',
                icon: Icons.alt_route,
                onPressed: () {
                  Navigator.pop(sheet);
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ShuttleJourneyPage(
                        store: widget.store,
                        initialDestination: JourneyPlace(
                          id: 'stop:${stop.id}',
                          name: stop.name,
                          detail: 'Jammie stop',
                          stopId: stop.id,
                          point: stop.point,
                        ),
                      ),
                    ),
                  );
                },
              ),
              TextButton(
                onPressed: () =>
                    openLink(sheet, stop.sourceUrl ?? shuttleWebsite),
                child: const Text('View location source'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void chooseCampus() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Choose a campus',
                        style: RidgeType.display(24),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh campus data',
                      onPressed: () async {
                        Navigator.pop(sheet);
                        await widget.store.content.refresh(force: true);
                        if (mounted) {
                          message(
                            widget.store.content.error ??
                                'Campus directory updated.',
                          );
                        }
                      },
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
              ),
              for (final map in widget.store.content.maps)
                ListTile(
                  leading: const Icon(Icons.map_outlined),
                  title: Text(map.name),
                  subtitle: Text('${map.positionIds.length} places'),
                  trailing: map.id == activeMap?.id
                      ? Icon(Icons.check_circle, color: context.rc.primary)
                      : null,
                  onTap: () {
                    Navigator.pop(sheet);
                    setState(() {
                      campus = map.id;
                      category = null;
                      selection = null;
                    });
                    focus(places);
                  },
                ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  void chooseCategory() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'What are you looking for?',
                    style: RidgeType.display(24),
                  ),
                ),
              ),
              for (final cat in <CampusCategory?>[
                null,
                ...?activeMap?.categories,
              ])
                ListTile(
                  leading: Icon(campusCategoryIcon(cat?.name)),
                  title: Text(cat?.name ?? 'All places'),
                  subtitle: Text(
                    '${cat?.positionIds.length ?? activeMap?.positionIds.length ?? 0} places',
                  ),
                  trailing: category == cat?.id
                      ? Icon(Icons.check_circle, color: context.rc.primary)
                      : null,
                  onTap: () {
                    Navigator.pop(sheet);
                    setState(() {
                      category = cat?.id;
                      selection = null;
                    });
                    focus(places);
                    if (cat?.live == true) availability(cat!);
                  },
                ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> directions(CampusPosition place) => openLink(
    context,
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': place.mapped
          ? '${place.latitude},${place.longitude}'
          : '${place.name}, University of Cape Town',
      if (me != null) 'origin': '${me!.latitude},${me!.longitude}',
      'travelmode': 'walking',
    }).toString(),
  );

  void details(CampusPosition place) => showCampusPlaceDetails(
    context,
    store: widget.store,
    place: place,
    onDirections: () => directions(place),
    location: me,
    availability: live[place.reference],
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.store.content, widget.store]),
    builder: (context, _) {
      final map = activeMap;
      final list = places;
      final selected = widget.store.content.positions[selection];
      final cat = map?.categories.where((c) => c.id == category).firstOrNull;
      return LayoutBuilder(
        builder: (context, box) {
          final short = box.maxHeight < 500;
          final bottom =
              MediaQuery.paddingOf(context).bottom +
              (overlaysCompact ? 72.0 : (short ? 82.0 : 96.0)) +
              ridgeMapAttributionHeight(context);
          return Stack(
            children: [
              _mapBody(context, list, selected),
              AnimatedPositioned(
                duration: context.reduceMotion
                    ? Duration.zero
                    : RidgeMotion.emphasized,
                curve: RidgeMotion.enter,
                top: MediaQuery.paddingOf(context).top + 10,
                left: 12,
                right: 12,
                bottom: bottom,
                child: Column(
                  children: [
                    CampusMapToolbar(
                      map: map,
                      category: cat,
                      compact: overlaysCompact,
                      tilesUnavailable: tilesUnavailable,
                      onSearch: () => browse(search: true),
                      onChooseCampus: chooseCampus,
                      onChooseCategory: chooseCategory,
                      onCompactChanged: setOverlaysCompact,
                      onRetry: () => setState(() {
                        tilesUnavailable = false;
                        tileRevision++;
                      }),
                    ),
                    const SizedBox(height: 8),
                    if (map == null)
                      RidgeNote(
                        'Campus places haven’t loaded yet.',
                        action: 'UCT maps',
                        onAction: () => openLink(context, mapsWebsite),
                      ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: SingleChildScrollView(
                          primary: false,
                          child: _placeOverlay(
                            context,
                            selected,
                            list.length,
                            short: short,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _mapAttribution(context),
            ],
          );
        },
      );
    },
  );

  Widget _mapBody(
    BuildContext context,
    List<CampusPosition> list,
    CampusPosition? selected,
  ) {
    final c = context.rc;
    return Positioned.fill(
      child: FlutterMap(
        mapController: controller,
        options: MapOptions(
          onPointerDown: widget.onMapPointerDown == null
              ? null
              : (event, _) => widget.onMapPointerDown!(event.pointer),
          initialCenter: selected?.mapped == true
              ? LatLng(selected!.latitude!, selected.longitude!)
              : const LatLng(-33.9576, 18.4607),
          initialZoom: 16,
          minZoom: 5,
          maxZoom: 19,
          onMapReady: () {
            ready = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                focus(
                  selected == null ? places : [selected],
                  maxZoom: selected == null ? 17 : 17.5,
                );
              }
            });
          },
          onMapEvent: onMapEvent,
          onTap: (_, _) => setOverlaysCompact(!overlaysCompact),
          backgroundColor: c.sunk,
        ),
        children: [
          TileLayer(
            key: ValueKey(tileRevision),
            urlTemplate: campusTileUrlTemplate,
            userAgentPackageName: 'za.uct.fa_uct_mobile',
            errorTileCallback: (_, _, _) {
              if (!tilesUnavailable) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && !tilesUnavailable) {
                    setState(() => tilesUnavailable = true);
                  }
                });
              }
            },
          ),
          if (shuttlePins.isNotEmpty)
            MarkerLayer(
              markers: [
                for (final stop in shuttlePins.where((s) => s.point != null))
                  Marker(
                    point: LatLng(stop.point!.latitude, stop.point!.longitude),
                    width: 40,
                    height: 40,
                    child: Tooltip(
                      message:
                          '${stop.name} · ${stop.landmark ? 'Approximate stop area' : 'Jammie pickup / drop-off'}',
                      child: GestureDetector(
                        onTap: () => shuttleDetails(stop),
                        child: Container(
                          decoration: BoxDecoration(
                            color: stop.landmark ? c.surface : c.fynbos,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: stop.landmark ? c.amber : c.surface,
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            stop.landmark
                                ? Icons.location_searching
                                : Icons.directions_bus,
                            color: stop.landmark ? c.amber : Colors.white,
                            size: 23,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          CampusMarkerLayer(
            directory: directory,
            clusters: markerClusters,
            places: list,
            selected: selection,
            location: me,
            onSelect: select,
            onCluster: (group) {
              if (controller.camera.zoom >= 18 ||
                  group.every(
                    (p) =>
                        p.latitude == group.first.latitude &&
                        p.longitude == group.first.longitude,
                  )) {
                browse(only: group.map((p) => p.id).toSet());
              } else {
                focus(
                  group,
                  maxZoom: (controller.camera.zoom + 2).clamp(5, 19),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _placeOverlay(
    BuildContext context,
    CampusPosition? selected,
    int placeCount, {
    required bool short,
  }) {
    final c = context.rc;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 540),
      child: MapOverlayMorph(
        alignment: Alignment.bottomCenter,
        child: overlaysCompact
            ? _compactPeek(selected, placeCount)
            : Column(
                key: const ValueKey('campus-expanded-overlays'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!short)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          _mapButton('Fit campus', Icons.fullscreen, () {
                            setState(() => selection = null);
                            focus(places);
                          }),
                          const SizedBox(width: 8),
                          _mapButton(
                            'Places near me',
                            Icons.near_me_outlined,
                            () => browse(collection: PlaceCollection.nearby),
                          ),
                          const SizedBox(width: 8),
                          _mapButton(
                            locating ? 'Finding your location' : 'Locate me',
                            locating ? Icons.more_horiz : Icons.my_location,
                            () async {
                              final point = await locate();
                              if (point != null && ready && mounted) {
                                controller.move(point, 17);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  if (selected != null)
                    _preview(selected, short: short)
                  else
                    Material(
                      key: const ValueKey('campus-explore-peek'),
                      color: c.surface,
                      elevation: 4,
                      shadowColor: Colors.black26,
                      borderRadius: BorderRadius.circular(22),
                      clipBehavior: Clip.antiAlias,
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => browse(),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  children: [
                                    RidgeGlyph(
                                      Icons.format_list_bulleted,
                                      color: c.primary,
                                      size: 40,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Explore campus',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '$placeCount places · browse the list',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: c.ink2,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Saved places',
                            onPressed: () =>
                                browse(collection: PlaceCollection.saved),
                            icon: const Icon(Icons.bookmark_outline),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _mapAttribution(BuildContext context) {
    final c = context.rc;
    return Positioned(
      left: MediaQuery.paddingOf(context).left,
      bottom: MediaQuery.paddingOf(context).bottom,
      child: Material(
        key: const ValueKey('campus-map-attribution'),
        color: c.surface.withValues(alpha: .92),
        borderRadius: const BorderRadius.only(topRight: Radius.circular(6)),
        child: InkWell(
          onTap: () =>
              openLink(context, 'https://www.openstreetmap.org/copyright'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            child: Text(
              '© OpenStreetMap contributors',
              style: TextStyle(fontSize: 10, color: c.ink2),
            ),
          ),
        ),
      ),
    );
  }

  Widget _compactPeek(CampusPosition? place, int count) => ConstrainedBox(
    key: const ValueKey('campus-compact-peek'),
    constraints: const BoxConstraints(maxWidth: 420),
    child: Tooltip(
      message: place == null ? 'Expand campus browser' : 'Expand place preview',
      child: Material(
        color: context.rc.surface,
        elevation: 3,
        shadowColor: Colors.black26,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setOverlaysCompact(false),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
            child: Row(
              children: [
                Icon(
                  place == null
                      ? Icons.format_list_bulleted
                      : Icons.place_outlined,
                  size: 20,
                  color: context.rc.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    place?.name ?? 'Explore $count places',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.keyboard_arrow_up, size: 20),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _mapButton(String label, IconData icon, VoidCallback onTap) =>
      Material(
        color: context.rc.surface,
        elevation: 2,
        shadowColor: Colors.black26,
        borderRadius: BorderRadius.circular(15),
        child: IconButton(
          tooltip: label,
          onPressed: onTap,
          icon: Icon(icon, size: 21),
          constraints: const BoxConstraints(minWidth: 46, minHeight: 46),
        ),
      );

  Widget _preview(CampusPosition place, {required bool short}) => Material(
    key: const ValueKey('campus-place-peek'),
    color: context.rc.surface,
    elevation: 4,
    shadowColor: Colors.black26,
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => details(place),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      place.name,
                      maxLines: short ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                  ),
                ),
              ),
              FavoriteButton(store: widget.store, id: 'position:${place.id}'),
              IconButton(
                tooltip: 'Dismiss place',
                onPressed: () => setState(() => selection = null),
                icon: const Icon(Icons.close, size: 19),
              ),
            ],
          ),
          if (!short)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                me != null && place.mapped
                    ? '${placeDistance(widget.store, me!, place)} · straight line'
                    : directory.campusName(place),
                style: TextStyle(fontSize: 12, color: context.rc.ink2),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: () => details(place),
                  icon: const Icon(Icons.info_outline, size: 18),
                  label: const Text('Details'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: RidgeButton(
                  label: 'Directions',
                  icon: Icons.directions_walk,
                  onPressed: () => directions(place),
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Size, fade and a small rise share the same timing in both overlay groups.
/// Outgoing controls are inert immediately, even when animations are interrupted.
