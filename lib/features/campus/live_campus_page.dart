import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/maps/map_service.dart';
import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../data/shuttles/shuttle_journeys.dart';
import '../../data/shuttles/shuttle_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../shuttles/journeys/published_stops.dart';
import '../shuttles/shuttles_page.dart';
import 'campus_camera.dart';
import 'campus_explorer.dart';
import 'campus_kind.dart';
import 'campus_map_toolbar.dart';
import 'campus_marker_clusters.dart';
import 'campus_marker_layer.dart';
import 'campus_place_browser.dart';
import 'campus_place_details.dart';
import 'campus_sheet.dart';
import 'campus_tiles.dart';

/// Where is it, and how do I get there?
///
/// The map is the page. One field searches it, one strip filters it, and one
/// sheet holds the answer: a list, a place or a Jammie stop. The sheet and the
/// pins always show the same set of places. Where there is room, the sheet
/// stands beside the map as a panel instead of over it.
///
/// In the dock it leaves room for navigation. Pushed on its own it brings its
/// own back button, so callers need no wrapper.
class LiveCampusPage extends StatefulWidget {
  const LiveCampusPage({
    super.key,
    required this.store,
    this.initialPosition,
    this.initialSearch,
    this.initialKind,
    this.onMapPointerDown,
    this.tileProvider,
  });

  final CampusStore store;

  /// Opens with this place selected.
  final String? initialPosition;

  /// Opens with these search results.
  final String? initialSearch;

  /// Opens with only this kind of place on the map, such as parking.
  final CampusKind? initialKind;
  final ValueChanged<int>? onMapPointerDown;

  /// Replaces the map service in tests.
  final TileProvider? tileProvider;

  @override
  State<LiveCampusPage> createState() => _LiveCampusPageState();
}

class _LiveCampusPageState extends State<LiveCampusPage>
    with TickerProviderStateMixin {
  static const _fieldHeight = 52.0;

  late final camera = CampusCamera(vsync: this);
  late final sheet = CampusSheetController(vsync: this, onRest: _rested);
  final markerClusters = CampusMarkerClusters();
  final search = TextEditingController();
  final searchFocus = FocusNode();
  final live = <String, Map<String, dynamic>>{};

  String? campus;
  String? category;
  bool stopsOnly = false;
  PlaceCollection collection = PlaceCollection.all;

  /// The kind of place this page was opened for, until the directory is there.
  CampusKind? _wanted;

  /// Whether the list reaches past the chosen campus. Null until asked.
  bool? everywhere;

  /// A cluster whose places share one spot.
  Set<String>? only;
  String? selection;
  JourneyStop? stop;
  List<JourneyStop> shuttlePins = [];
  (List<UctMap>, Map<String, CampusPosition>, List<ShuttleRoute>)? _stopSource;
  LatLng? me;
  bool locating = false;
  LocationProblem? locationProblem;
  bool availabilityFailed = false;
  bool tilesUnavailable = false;
  int tileRevision = 0;
  late final _mapFeed = widget.store.live.feed(mapService);

  SubjectHeights browseHeights = (title: 0, header: 0, body: 0);
  SubjectHeights subjectHeights = (title: 0, header: 0, body: 0);
  _Space? _space;

  /// Set while the camera waits for the sheet to say how much it covers. True
  /// to travel there, false to be there.
  bool? _arriving = false;

  /// The part of the map that was in view when the window changed shape.
  ({Size size, Rect view})? _before;
  Rect _view = Rect.zero;

  _Space get space => _space!;

  bool get beside => _space?.beside ?? false;

  CampusExplorer get directory => CampusExplorer(widget.store.content);

  UctMap? get activeMap =>
      widget.store.content.maps.where((m) => m.id == campus).firstOrNull ??
      widget.store.content.maps.firstOrNull;

  CampusCategory? get activeCategory =>
      activeMap?.categories.where((c) => c.id == category).firstOrNull;

  CampusPosition? get selected => widget.store.content.positions[selection];

  bool get searching => search.text.trim().isNotEmpty;

  /// The map is being moved, so everything over it steps back.
  bool get exploring => sheet.rest == SheetRest.tucked;

  bool get searchOpen => searching || searchFocus.hasFocus;

  /// In the dock the shell owns the page; anywhere else it stands alone.
  bool get docked =>
      context.findAncestorWidgetOfExactType<RidgeDockLayout>() != null;

  bool get pushed => !docked && (ModalRoute.of(context)?.canPop ?? false);

  /// What the map shows: always the places the sheet is listing.
  List<CampusPosition> get places {
    if (stopsOnly) return const [];

    final chosen = switch (collection) {
      PlaceCollection.saved => {
        for (final id in widget.store.favorites)
          if (id.startsWith('position:')) id.substring('position:'.length),
      },
      PlaceCollection.recent => {
        ...?widget.store.preferences.getStringList('campusRecentPlaces'),
      },
      _ => null,
    };
    final across =
        everywhere ??
        CampusPlaceBrowser.reachesAcross(collection, query: searching);
    final list = directory.search(
      query: search.text,
      campus: across ? null : activeMap?.id,
      category: searching ? null : category,
      only: chosen,
    );
    // An empty collection is no reason to empty the map.
    return list.isEmpty && chosen != null && !searching
        ? directory.search(campus: activeMap?.id, category: category)
        : list;
  }

  @override
  void initState() {
    super.initState();
    searchFocus.addListener(_searchFocused);
    unawaited(_mapFeed.open());
    selection = widget.initialPosition;
    if (widget.initialSearch case final query?) {
      search.text = query;
      sheet.moveTo(SheetRest.full);
    }
    _wanted = widget.initialKind;
    _directoryChanged();
    widget.store.content.addListener(_directoryChanged);
    widget.store.addListener(_directoryChanged);
  }

  /// The directory may load after the page does, and be read again under it.
  void _directoryChanged() {
    final content = widget.store.content;
    final source = (content.maps, content.positions, widget.store.routes);
    if (source != _stopSource) {
      _stopSource = source;
      shuttlePins = publishedStops(content, routes: source.$3);
      if (shuttlePins.isEmpty) stopsOnly = false;
      // Opened for a stop, by its entry in the directory.
      if (selected case final place?) {
        if (_stopAt(place) case final match?) {
          selection = null;
          stop = match;
        }
      }
    }
    _showWanted();
  }

  /// The Jammie stop that [place] of the directory is. Null for other places.
  JourneyStop? _stopAt(CampusPosition place) => shuttlePins
      .where(
        (stop) =>
            stop.name == place.name &&
            stop.point?.latitude == place.latitude &&
            stop.point?.longitude == place.longitude,
      )
      .firstOrNull;

  /// Finds the campus of what this page was opened for: a place, or a kind of
  /// place and with it the filter.
  void _showWanted() {
    final maps = widget.store.content.maps;
    campus ??= maps
        .where((m) => m.positionIds.contains(selection))
        .firstOrNull
        ?.id;
    final kind = _wanted;
    if (kind == null || maps.isEmpty) return;

    _wanted = null;
    // The student started a search of their own while it was loading.
    if (searchOpen) return;

    for (final map in maps) {
      if (map.categoryOf(kind) case final match?) {
        campus = map.id;
        category = match.id;
        if (match.live) _loadAvailability(match);
        return;
      }
    }
    // UCT files nothing under it now. Its name may still find something.
    search.text = kind.label;
    sheet.moveTo(SheetRest.full);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sheet.reduceMotion = context.reduceMotion;
  }

  @override
  void dispose() {
    widget.store.content.removeListener(_directoryChanged);
    widget.store.removeListener(_directoryChanged);
    camera.dispose();
    sheet.dispose();
    search.dispose();
    searchFocus.dispose();
    super.dispose();
  }

  // Search.

  void _searchFocused() {
    if (searchFocus.hasFocus) {
      if (selection != null || stop != null || stopsOnly || only != null) {
        selection = null;
        stop = null;
        stopsOnly = false;
        only = null;
      }
      sheet.moveTo(SheetRest.full);
    }
    setState(() {});
  }

  void _searchChanged(String _) => setState(() => everywhere = null);

  /// The keyboard's search key: one match is the answer, more go on the map.
  void _searchSubmitted(String _) {
    searchFocus.unfocus();
    final matches = places;
    if (!searching || matches.isEmpty) return;
    if (matches.length == 1) return select(matches.first);

    sheet.moveTo(SheetRest.half);
    _frame(matches, home: false);
  }

  void _endSearch() {
    search.clear();
    searchFocus.unfocus();
    setState(() {
      collection = PlaceCollection.all;
      everywhere = null;
    });
    sheet.moveTo(SheetRest.peek);
    _frame(places);
  }

  // The sheet.

  void _rested(SheetRest rest) {
    // Opening with a search picks a rest before there is anything to move.
    if (!mounted || _space == null) return;

    if (rest != SheetRest.full && searchFocus.hasFocus) searchFocus.unfocus();
    // The pin stays above a sheet that grows, unless the view is the student's.
    if (_subjectPoint != null &&
        _arriving == null &&
        !camera.moved.value &&
        !beside &&
        rest != SheetRest.tucked) {
      _frameAnswer();
    }
    setState(() {});
    RidgeMapExplorationNotification(exploring: rest == SheetRest.tucked)
        .dispatch(context);
  }

  /// Down to the bottom of the search field and the gap under it.
  double get _topBar =>
      space.top +
      RidgeSpace.s +
      math.max(_fieldHeight, space.textScaler.scale(22) + 30) +
      RidgeSpace.s;

  /// What is kept free at the bottom for the dock and system inset.
  double _clearance({required bool compact}) {
    final inset = space.bottom;
    if (!docked) return math.max(inset, RidgeSpace.s);
    return compact
        ? 48 + math.max(inset, 8) + 8
        : 56 + math.max(inset, 12) + RidgeSpace.s;
  }

  bool get _hasSubject => selected != null || stop != null;

  void _layoutSheet({bool animate = true}) {
    if (!mounted || _space == null || beside) return;

    final heights = _hasSubject ? subjectHeights : browseHeights;
    if (heights.header == 0) return;

    final height = space.size.height;
    final max = height - _topBar;
    final peek = math.min(
      _clearance(compact: false) +
          (space.short && !_hasSubject ? heights.title + 14 : heights.header),
      max,
    );
    final full = _hasSubject
        ? math.min(
            max,
            peek + (heights.body == 0 ? 0 : heights.body + RidgeSpace.m),
          )
        : max;
    final half = math.max(height * .54, peek + 140);
    sheet.layout({
      SheetRest.tucked: math.min(
        heights.title + 14 + _clearance(compact: true),
        peek,
      ),
      SheetRest.peek: peek,
      if (!_hasSubject && half < max - 80) SheetRest.half: half,
      if (full > peek) SheetRest.full: full,
    }, animate: animate);
  }

  /// Keeps the map on what it was showing after the device turned, unfolded or
  /// shared its screen. A chosen place never ends up under the panel.
  void _resettle(({Size size, Rect view}) before) {
    if (!camera.ready) return;

    if (!camera.moved.value) return _frameAnswer(animate: false);

    final centre = space.size.center(Offset.zero);
    final point = _subjectPoint;
    final was = point == null
        ? null
        : camera.fromCentre(point) + before.size.center(Offset.zero);
    camera.shift(
      before.view.center - before.size.center(Offset.zero),
      _view.center - centre,
    );
    if (point != null &&
        before.view.contains(was!) &&
        !_view.contains(camera.fromCentre(point) + centre)) {
      _framePoints([point], maxZoom: 17.5, animate: false);
    }
  }

  /// Takes the camera to what was chosen, once the sheet has its new height.
  void _arrive() {
    if (_arriving case final animate? when camera.ready) {
      if (!_hasSubject && places.isEmpty) return;

      _arriving = null;
      _frameAnswer(animate: animate);
    }
  }

  LatLng? get _subjectPoint {
    if (selected case final place? when place.mapped) {
      return LatLng(place.latitude!, place.longitude!);
    }
    if (stop?.point case final point?) {
      return LatLng(point.latitude, point.longitude);
    }
    return null;
  }

  void _openList() => sheet.moveTo(switch (sheet.rest) {
    SheetRest.tucked => SheetRest.peek,
    SheetRest.peek when sheet.has(SheetRest.half) => SheetRest.half,
    SheetRest.full => SheetRest.peek,
    _ => SheetRest.full,
  });

  void _showList() {
    if (sheet.rest.index < SheetRest.half.index) {
      sheet.moveTo(sheet.has(SheetRest.half) ? SheetRest.half : SheetRest.full);
    }
  }

  // The camera.

  void _onMapEvent(MapEvent event) {
    if (event is! MapEventWithMove && event is! MapEventRotate) return;

    // Camera fitting, selecting a pin and locating are deliberate UI actions.
    // Only direct exploration should tuck the controls away.
    switch (event.source) {
      case MapEventSource.onDrag:
      case MapEventSource.onMultiFinger:
      case MapEventSource.scrollWheel:
      case MapEventSource.doubleTapZoomAnimationController:
      case MapEventSource.doubleTapHold:
      case MapEventSource.cursorKeyboardRotation:
      case MapEventSource.keyboard:
        camera.stop();
        camera.moved.value = true;
        if (!MediaQuery.accessibleNavigationOf(context)) {
          sheet.moveTo(SheetRest.tucked);
        }
      default:
        break;
    }
  }

  static List<LatLng> _points(Iterable<CampusPosition> places) => [
    for (final place in places)
      if (place.mapped) LatLng(place.latitude!, place.longitude!),
  ];

  void _frame(
    Iterable<CampusPosition> places, {
    double maxZoom = 17,
    bool animate = true,
    bool home = true,
  }) => _framePoints(
    _points(places),
    maxZoom: maxZoom,
    animate: animate,
    home: home,
  );

  /// The part of the map that nothing covers.
  Rect _uncovered() {
    final size = space.size;
    if (beside) {
      return Rect.fromLTRB(
        space.mapLeft,
        space.top + RidgeSpace.s + space.strip,
        size.width - space.edge.right - 48,
        size.height - _clearance(compact: false) - 30,
      );
    }
    var covered = sheet.heightOf(sheet.rest);
    if (covered == 0) covered = 220;
    return Rect.fromLTRB(
      0,
      math.min(_topBar + space.strip, size.height * .3),
      size.width,
      size.height - math.min(covered + 34, size.height * .62),
    );
  }

  /// Frames into the map that is actually in view.
  void _framePoints(
    List<LatLng> points, {
    double maxZoom = 17,
    bool animate = true,
    bool home = true,
  }) {
    if (_space == null) return;

    final size = space.size;
    final view = _uncovered();
    final side = beside ? 26.0 : 40.0;
    // Several pins also keep clear of the buttons at the edge.
    final buttons = beside || points.length < 2 ? 0.0 : 44.0;
    // A pin stands on its point, so it needs more room above than below.
    final above = math.min(points.length == 1 ? 46.0 : 26.0, view.height * .4);
    final below = math.min(18.0, view.height * .2);
    camera.frame(
      points,
      padding: EdgeInsets.fromLTRB(
        view.left + side,
        view.top + above,
        size.width - view.right + side + buttons,
        size.height - view.bottom + below,
      ),
      maxZoom: maxZoom,
      animate: animate && !context.reduceMotion,
      home: home,
    );
  }

  /// Back to the chosen place or stop, or else to everything listed.
  void _frameAnswer({bool animate = true}) {
    if (_subjectPoint case final point?) {
      _framePoints([point], maxZoom: 17.5, animate: animate);
    } else {
      _frameList(animate: animate);
    }
  }

  void _recentre() {
    _frameAnswer();
    if (exploring) sheet.moveTo(SheetRest.peek);
  }

  void _zoom(double steps) => camera.zoomBy(
    steps,
    anchor: _uncovered().center - space.size.center(Offset.zero),
    animate: !context.reduceMotion,
  );

  void _frameList({bool animate = true}) => stopsOnly
      ? _framePoints([
          for (final stop in shuttlePins)
            if (stop.point case final point?)
              LatLng(point.latitude, point.longitude),
        ], animate: animate)
      : _frame(places, animate: animate);

  // Choosing.

  void select(CampusPosition place) {
    if (_stopAt(place) case final stop?) return _selectStop(stop);

    HapticFeedback.selectionClick();
    searchFocus.unfocus();
    final map = directory.campusOf(place);
    final again = selection == place.id;
    setState(() {
      campus = map?.id ?? campus;
      // Keep the filter the place was found with; drop one that would hide it.
      if (activeCategory?.positionIds.contains(place.id) != true) {
        category = null;
      }
      search.clear();
      stopsOnly = false;
      only = null;
      stop = null;
      selection = place.id;
    });
    final recent =
        widget.store.preferences.getStringList('campusRecentPlaces') ?? [];
    widget.store.preferences.setStringList(
      'campusRecentPlaces',
      [place.id, ...recent.where((id) => id != place.id)].take(12).toList(),
    );
    sheet.moveTo(SheetRest.peek);
    if (place.mapped) _open(again: again);
  }

  /// Something new is measured first; what is already open is framed at once.
  void _open({required bool again}) {
    _arriving = true;
    if (again) _arrive();
  }

  void _selectStop(JourneyStop value) {
    HapticFeedback.selectionClick();
    searchFocus.unfocus();
    final again = stop?.id == value.id;
    setState(() {
      search.clear();
      only = null;
      selection = null;
      stop = value;
    });
    sheet.moveTo(SheetRest.peek);
    if (value.point != null) _open(again: again);
  }

  void _dismiss() {
    setState(() {
      selection = null;
      stop = null;
    });
    sheet.moveTo(SheetRest.peek);
  }

  void _openCluster(List<CampusPosition> group) {
    final together = group.every(
      (p) =>
          p.latitude == group.first.latitude &&
          p.longitude == group.first.longitude,
    );
    if (camera.map.camera.zoom >= 18 || together) {
      setState(() {
        selection = null;
        stop = null;
        collection = PlaceCollection.all;
        only = group.map((p) => p.id).toSet();
      });
      _showList();
    } else {
      HapticFeedback.selectionClick();
      _frame(
        group,
        maxZoom: (camera.map.camera.zoom + 2).clamp(5, 19),
        home: false,
      );
    }
  }

  void _chooseCategory(CampusCategory? value) {
    setState(() {
      category = value?.id;
      stopsOnly = false;
      only = null;
      selection = null;
      stop = null;
      collection = PlaceCollection.all;
      everywhere = null;
      availabilityFailed = false;
    });
    sheet.moveTo(SheetRest.peek);
    _frame(places);
    if (value?.live == true) _loadAvailability(value!);
  }

  void _chooseStops(bool value) {
    setState(() {
      stopsOnly = value;
      category = null;
      only = null;
      selection = null;
      stop = null;
      collection = PlaceCollection.all;
      everywhere = null;
      availabilityFailed = false;
    });
    sheet.moveTo(SheetRest.peek);
    _frameList();
  }

  void _chooseCollection(PlaceCollection value) {
    setState(() {
      collection = value;
      everywhere = null;
      only = null;
      stopsOnly = false;
    });
    _showList();
    if (value == PlaceCollection.nearby) {
      _frameMe();
    } else {
      _frameList();
    }
  }

  Future<void> _chooseCampus() => showRidgeSheet<void>(
    context,
    title: 'Choose a campus',
    builder: (sheet) => Column(
      children: [
        for (final map in widget.store.content.maps)
          MergeSemantics(
            child: Semantics(
              selected: map.id == activeMap?.id,
              child: RidgeRow(
                title: shortCampusName(map.name),
                subtitle:
                    '${map.positionIds.length} ${map.positionIds.length == 1 ? 'place' : 'places'}',
                trailing: map.id == activeMap?.id
                    ? Icon(
                        PhosphorIconsFill.checkCircle,
                        color: context.rc.link,
                        size: 22,
                      )
                    : const SizedBox(),
                onTap: () {
                  Navigator.pop(sheet);
                  _showCampus(map);
                },
              ),
            ),
          ),
      ],
    ),
  );

  /// Shows another campus with the same filter on, where it has one.
  void _showCampus(UctMap map) {
    final before = activeCategory;
    final filter = before == null ? null : map.categoryLike(before);
    setState(() {
      campus = map.id;
      category = filter?.id;
      stopsOnly = false;
      only = null;
      selection = null;
      stop = null;
      collection = PlaceCollection.all;
      everywhere = null;
      availabilityFailed = false;
    });
    sheet.moveTo(SheetRest.peek);
    _frame(places);
    if (filter?.live == true) _loadAvailability(filter!);
  }

  // Services.

  /// Asks for the location only after a tap. Null leaves the reason in
  /// [locationProblem].
  Future<LatLng?> locate() async {
    if (locating) return me;

    setState(() {
      locating = true;
      locationProblem = null;
    });
    LocationProblem? problem;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        problem = LocationProblem.off;
        return null;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      problem = switch (permission) {
        LocationPermission.denied => LocationProblem.denied,
        LocationPermission.deniedForever => LocationProblem.blocked,
        _ => null,
      };
      if (problem != null) return null;

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return null;
      setState(() => me = LatLng(position.latitude, position.longitude));
      return me;
    } catch (_) {
      problem = LocationProblem.unavailable;
      return null;
    } finally {
      if (mounted) {
        setState(() {
          locating = false;
          locationProblem = problem;
        });
      }
    }
  }

  void _frameMe() {
    if (me case final point?) _framePoints([point], home: false);
  }

  /// From the Nearby list, which explains a problem in place.
  Future<LatLng?> _locateNearby() async {
    final point = await locate();
    if (mounted) _frameMe();
    return point;
  }

  Future<void> _locateMe() async {
    if (await locate() != null) {
      if (mounted) _frameMe();
    } else if (locationProblem case final problem? when mounted) {
      showRidgeToast(
        context,
        problem.message,
        icon: PhosphorIconsRegular.gpsSlash,
        action: problem.openSettings == null ? null : 'Settings',
        onAction: problem.openSettings,
      );
    }
  }

  Future<void> _loadAvailability(CampusCategory cat) async {
    bool current() => mounted && category == cat.id;
    try {
      final data = await widget.store.studentPortal.livePositions(cat.service);
      if (!mounted) return;
      final rows = records(data['positions']);
      setState(() {
        for (final row in rows) {
          live[(row['locRef'] ?? row['locationRef'] ?? '').toString()] = row;
        }
        if (current()) availabilityFailed = false;
      });
      if (rows.isEmpty && current()) {
        showRidgeToast(
          context,
          'UCT doesn’t say which are free right now. The list shows all of '
          'them.',
        );
      }
    } catch (_) {
      if (current()) setState(() => availabilityFailed = true);
    }
  }

  Future<void> _walkTo(String name, LatLng? point) => openLink(
    context,
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': point != null
          ? '${point.latitude},${point.longitude}'
          : '$name, University of Cape Town',
      if (me != null) 'origin': '${me!.latitude},${me!.longitude}',
      'travelmode': 'walking',
    }).toString(),
  );

  // Layout.

  @override
  Widget build(BuildContext context) {
    final page = ListenableBuilder(
      listenable: Listenable.merge([widget.store.content, widget.store]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          _measure(_Space.of(context, box.biggest));
          final map = activeMap;
          final tiles = _map(context);
          final shown = Visibility.maintain(child: tiles);
          final covered = Visibility.maintain(visible: false, child: tiles);
          final beside = this.beside;
          final side = beside ? space.panel : space.size.width;
          // The rounded corners and cameras of a phone on its side.
          final inset = EdgeInsets.only(
            left: space.edge.left - RidgeSpace.gutter,
            right: beside ? 0 : space.edge.right - RidgeSpace.gutter,
          );
          return Stack(
            children: [
              Positioned.fill(
                key: const ValueKey('map'),
                // It lives on, but is not drawn, once the page has closed over
                // it.
                child: AnimatedBuilder(
                  animation: sheet,
                  builder: (context, _) =>
                      beside || _covered < 1 ? shown : covered,
                ),
              ),
              if (beside)
                Positioned(
                  key: const ValueKey('controls'),
                  left: space.mapLeft,
                  right: 0,
                  bottom: 0,
                  child: _controls(context),
                )
              else
                Positioned(
                  key: const ValueKey('controls'),
                  left: 0,
                  right: 0,
                  bottom: 0,
                  // Rides on top of the sheet.
                  child: AnimatedBuilder(
                    animation: sheet,
                    child: _controls(context),
                    builder: (context, child) => Transform.translate(
                      offset: Offset(0, -sheet.value),
                      child: child,
                    ),
                  ),
                ),
              Positioned(
                key: const ValueKey('filters'),
                top: beside ? space.top + RidgeSpace.s : _topBar,
                left: beside ? space.mapLeft : 0,
                right: 0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (map != null)
                      _Tuck(
                        away: beside
                            ? searching
                            : exploring ||
                                  searchOpen ||
                                  sheet.rest == SheetRest.full ||
                                  (space.short && _hasSubject),
                        child: CampusFilterStrip(
                          map: map,
                          category: category,
                          stops: stopsOnly,
                          showStops: shuttlePins.isNotEmpty,
                          padding: beside
                              ? EdgeInsets.fromLTRB(
                                  RidgeSpace.l,
                                  0,
                                  space.edge.right,
                                  0,
                                )
                              : space.edge,
                          onChooseCampus: _chooseCampus,
                          onCategory: _chooseCategory,
                          onStops: _chooseStops,
                        ),
                      ),
                    if (tilesUnavailable) _notice(),
                  ],
                ),
              ),
              if (!beside)
                Positioned.fill(
                  key: const ValueKey('page'),
                  child: _page(context),
                ),
              Positioned(
                key: const ValueKey('sheet'),
                left: 0,
                width: side,
                bottom: -CampusSheet.reserve,
                child: CampusSheet(
                  sheet: sheet,
                  height: math.max(
                    0,
                    beside ? space.size.height : space.size.height - _topBar,
                  ),
                  child: Padding(
                    padding: inset.copyWith(top: beside ? _topBar : 0),
                    child: _content(context),
                  ),
                ),
              ),
              Positioned(
                key: const ValueKey('search'),
                top: space.top + RidgeSpace.s,
                left: 0,
                width: side,
                child: Padding(
                  padding: beside
                      ? space.edge.copyWith(right: RidgeSpace.gutter)
                      : space.edge,
                  child: CampusSearchBar(
                    controller: search,
                    focusNode: searchFocus,
                    floating: !beside,
                    hint: side / space.textScaler.scale(1) < 270
                        ? 'Find a place'
                        : 'Where do you need to go?',
                    onChanged: _searchChanged,
                    onSubmitted: _searchSubmitted,
                    backLabel: searchOpen ? 'Leave search' : 'Back',
                    onBack: searchOpen
                        ? _endSearch
                        : pushed
                        ? () => Navigator.maybePop(context)
                        : null,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
    if (docked) return page;

    return PopScope(
      canPop: !searchFocus.hasFocus,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) searchFocus.unfocus();
      },
      child: Scaffold(resizeToAvoidBottomInset: false, body: page),
    );
  }

  /// Takes in the space there is now, and settles the sheet and the map into it
  /// once they have been laid out.
  void _measure(_Space next) {
    final turned = _space != null && _space != next;
    if (turned) _before ??= (size: space.size, view: _view);
    _space = next;
    sheet
      ..beside = next.beside
      ..low = next.short;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final before = _before;
      _before = null;
      _layoutSheet(animate: before == null);
      _view = _uncovered();
      if (before != null) _resettle(before);
    });
  }

  /// The page's own colour closes over the map as the sheet fills the screen,
  /// so searching feels like a page rather than a window.
  Widget _page(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: sheet,
      builder: (context, _) => ColoredBox(
        color: context.rc.canvas.withValues(alpha: _covered),
        child: const SizedBox.expand(),
      ),
    ),
  );

  /// How much of the map [_page] has taken away, from 0 to 1.
  double get _covered {
    final max = math.max(1.0, space.size.height - _topBar);
    final from = sheet.has(SheetRest.half) && !_hasSubject
        ? sheet.heightOf(SheetRest.half)
        : math.max(max * .7, sheet.heightOf(SheetRest.peek));
    // Closed a little before the top, so nothing shows round its corners.
    return ((sheet.value - from) / math.max(1, (max - from) * .8)).clamp(
      0.0,
      1.0,
    );
  }

  Widget _notice() => Padding(
    padding: EdgeInsets.fromLTRB(
      beside ? RidgeSpace.l : space.edge.left,
      RidgeSpace.xs,
      space.edge.right,
      0,
    ),
    child: Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: CampusMapNotice(
          onRetry: () => setState(() {
            tilesUnavailable = false;
            tileRevision++;
          }),
        ),
      ),
    ),
  );

  Widget _controls(BuildContext context) {
    final duration = context.reduceMotion
        ? Duration.zero
        : RidgeMotion.standard;
    // Where there is little height, zoom lies down beside Locate.
    final low = space.short && !beside;
    final stacked = !low && space.size.height >= 700;
    // Not enough map left between the filters and the sheet.
    final limit = beside
        ? double.infinity
        : space.size.height - _topBar - space.strip - (low ? 84 : 160);
    final above = beside ? _clearance(compact: false) : 0.0;
    // Beside a dock that does not reach this far, the corner is free.
    final corner =
        beside &&
            docked &&
            space.size.width / 2 +
                    math.min(
                      310,
                      space.size.width / 2 - space.edge.right - RidgeSpace.m,
                    ) +
                    RidgeSpace.s <
                space.size.width - space.edge.right - 48
        ? math.max(space.bottom, RidgeSpace.m)
        : above + RidgeSpace.s;

    final recentre = ValueListenableBuilder(
      valueListenable: camera.moved,
      builder: (context, moved, _) => AnimatedSwitcher(
        duration: duration,
        switchInCurve: RidgeMotion.settle,
        switchOutCurve: RidgeMotion.curve,
        transitionBuilder: (child, animation) =>
            ScaleTransition(scale: animation, child: child),
        child: moved
            ? Padding(
                padding: stacked
                    ? const EdgeInsets.only(bottom: RidgeSpace.s)
                    : const EdgeInsets.only(right: RidgeSpace.s),
                child: RidgeRoundButton(
                  icon: camera.rotated
                      ? PhosphorIconsRegular.compass
                      : PhosphorIconsRegular.cornersOut,
                  label: 'Centre the map',
                  size: 48,
                  floating: true,
                  onTap: _recentre,
                ),
              )
            : const SizedBox(),
      ),
    );
    final zoom = MapZoomButtons(
      axis: low ? Axis.horizontal : Axis.vertical,
      onZoom: _zoom,
    );
    final here = RidgeRoundButton(
      icon: locating
          ? PhosphorIconsRegular.dotsThree
          : me == null
          ? PhosphorIconsRegular.gps
          : PhosphorIconsFill.gpsFix,
      label: locating ? 'Finding your location' : 'Show where I am',
      color: me == null ? null : context.rc.link,
      size: 48,
      floating: true,
      onTap: _locateMe,
    );
    return Padding(
      padding: EdgeInsets.only(
        left: beside ? RidgeSpace.l : space.edge.left,
        right: space.edge.right,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: above, right: RidgeSpace.s),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _WhileRoom(
                    sheet: sheet,
                    limit: limit,
                    child: _Tuck(
                      away: !beside && (_hasSubject || searching),
                      alignment: Alignment.bottomLeft,
                      child: JammieTimesButton(
                        onTap: () => ridgePush<void>(
                          context,
                          ShuttlesPage(store: widget.store),
                        ),
                      ),
                    ),
                  ),
                  _attribution(context),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: corner),
            child: _WhileRoom(
              sheet: sheet,
              limit: limit,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!stacked) recentre,
                  if (low) ...[
                    zoom,
                    const SizedBox(width: RidgeSpace.s),
                    here,
                  ] else
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (stacked) recentre,
                        zoom,
                        const SizedBox(height: RidgeSpace.s),
                        here,
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The map service that Ridge uses at the moment. OpenStreetMap, unless
  /// Ridge's own page says otherwise.
  Widget _withMap(Widget Function(MapService service) build) =>
      ValueListenableBuilder(
        valueListenable: _mapFeed,
        builder: (context, state, _) =>
            build(state.valueOrNull ?? MapService.openStreetMap),
      );

  /// Who made the map, always readable and never covered, and next to it the
  /// way to tell them that something on it is wrong.
  Widget _attribution(BuildContext context) => _withMap((service) {
    Widget link(String key, String text, String address, {Color? color}) =>
        RidgePress(
          key: ValueKey(key),
          onTap: () => openLink(context, address),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Text(text, style: context.type.micro.copyWith(color: color)),
          ),
        );

    return Padding(
      padding: const EdgeInsets.only(top: RidgeSpace.s, bottom: 7),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: context.rc.canvas.withValues(alpha: .94),
          shape: ridgeShape(RidgeRadius.tag),
        ),
        // Always readable, never so large that it hides the map.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Wrap(
            children: [
              link('campus-map-attribution', service.credit, service.licence),
              if (service.report case final report?)
                link(
                  'campus-map-report',
                  'Report a map issue',
                  report,
                  color: context.rc.link,
                ),
            ],
          ),
        ),
      ),
    );
  });

  Widget _content(BuildContext context) {
    final bottom =
        _clearance(compact: false) + MediaQuery.viewInsetsOf(context).bottom;
    final place = selected;
    final stop = this.stop;
    void measured(SubjectHeights heights) {
      subjectHeights = heights;
      _layoutSheet();
      _arrive();
    }

    return AnimatedSwitcher(
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
      child: place != null
          ? CampusPlaceSheet(
              key: ValueKey('place:${place.id}'),
              store: widget.store,
              place: place,
              location: me,
              availability: live[place.reference],
              onWalk: () => _walkTo(
                place.name,
                place.mapped ? LatLng(place.latitude!, place.longitude!) : null,
              ),
              onClose: _dismiss,
              onOpen: beside ? null : _openList,
              onMeasured: measured,
              bottomPadding: bottom,
            )
          : stop != null
          ? CampusStopSheet(
              key: ObjectKey(stop),
              store: widget.store,
              stop: stop,
              location: me,
              onWalk: () => _walkTo(
                stop.name,
                stop.point == null
                    ? null
                    : LatLng(stop.point!.latitude, stop.point!.longitude),
              ),
              onClose: _dismiss,
              onOpen: beside ? null : _openList,
              onMeasured: measured,
              bottomPadding: bottom,
            )
          : CampusPlaceBrowser(
              key: const ValueKey('browse'),
              store: widget.store,
              campus: activeMap?.id,
              category: category,
              everywhere: everywhere,
              onEverywhere: (value) {
                setState(() => everywhere = value);
                _frameList();
              },
              collection: collection,
              onCollection: _chooseCollection,
              only: only,
              stops: stopsOnly ? shuttlePins : null,
              onStop: _selectStop,
              query: search.text,
              onClearQuery: () {
                search.clear();
                setState(() => everywhere = null);
              },
              location: me,
              onLocate: _locateNearby,
              locationProblem: locationProblem,
              onSelect: select,
              onOpen: beside ? null : _openList,
              availabilityFailed: availabilityFailed,
              onRetryAvailability: () {
                if (activeCategory case final cat?) _loadAvailability(cat);
              },
              onMeasured: (title, header) {
                browseHeights = (title: title, header: header, body: 0);
                _layoutSheet();
                _arrive();
              },
              bottomPadding: bottom,
            ),
    );
  }

  Widget _map(BuildContext context) {
    final place = selected;
    return FlutterMap(
      mapController: camera.map,
      options: MapOptions(
        onPointerDown: widget.onMapPointerDown == null
            ? null
            : (event, _) => widget.onMapPointerDown!(event.pointer),
        initialCenter: place?.mapped == true
            ? LatLng(place!.latitude!, place.longitude!)
            : const LatLng(-33.9576, 18.4607),
        initialZoom: 16,
        minZoom: CampusCamera.minZoom,
        maxZoom: CampusCamera.maxZoom,
        onMapReady: () {
          camera.ready = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _arrive();
          });
        },
        onMapEvent: _onMapEvent,
        onTap: (_, _) =>
            sheet.moveTo(exploring ? SheetRest.peek : SheetRest.tucked),
        backgroundColor: context.rc.canvas,
      ),
      children: [
        _withMap(
          (service) => CampusTiles(
            key: ValueKey(tileRevision),
            service: service,
            provider: widget.tileProvider,
            onError: () {
              if (tilesUnavailable) return;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && !tilesUnavailable) {
                  setState(() => tilesUnavailable = true);
                }
              });
            },
          ),
        ),
        if (shuttlePins.isNotEmpty)
          CampusStopLayer(
            stops: shuttlePins,
            selected: stop?.id,
            onSelect: _selectStop,
          ),
        CampusMarkerLayer(
          directory: directory,
          clusters: markerClusters,
          // A stop has its own pin already.
          places: [
            for (final place in places)
              if (_stopAt(place) == null) place,
          ],
          selected: selection,
          location: me,
          onSelect: select,
          onCluster: _openCluster,
        ),
      ],
    );
  }
}

/// How the page uses the room it has: a sheet over the map where it is narrow,
/// a panel beside the map where it is not.
@immutable
class _Space {
  const _Space({
    required this.size,
    required this.edge,
    required this.top,
    required this.bottom,
    required this.panel,
    required this.mapLeft,
    required this.textScaler,
  });

  factory _Space.of(BuildContext context, Size size) {
    final window = RidgeWindow(size);
    final safe = MediaQuery.paddingOf(context);
    final edge = ridgeGutters(context, max: double.infinity);
    final scaler = MediaQuery.textScalerOf(context);
    // A phone on its side has no height to give to a sheet.
    final beside =
        !window.compact || (window.short && size.width > size.height * 1.3);
    var panel = 0.0;
    var mapLeft = 0.0;
    if (beside) {
      final larger = (scaler.scale(16) / 16).clamp(1.0, 1.25);
      panel = window.expanded
          ? math.min(
              (size.width * .38).clamp(360, 400) * larger,
              size.width * .45,
            )
          : (size.width / 2).clamp(0, 336);
      panel += edge.left - RidgeSpace.gutter;
      mapLeft = panel;
      // A hinge or fold near the middle decides for itself.
      for (final feature in MediaQuery.displayFeaturesOf(context)) {
        final bounds = feature.bounds;
        if (bounds.height >= size.height &&
            bounds.left > size.width * .3 &&
            bounds.right < size.width * .7) {
          panel = bounds.left;
          mapLeft = bounds.right;
        }
      }
    }
    return _Space(
      size: size,
      edge: edge,
      top: safe.top,
      bottom: safe.bottom,
      panel: panel,
      mapLeft: mapLeft,
      textScaler: scaler,
    );
  }

  final Size size;

  /// Page margins, clear of cameras and rounded corners.
  final EdgeInsets edge;
  final double top;
  final double bottom;

  /// Width of the panel, or 0 when the sheet lies over the map.
  final double panel;

  /// Where the map comes out from behind the panel.
  final double mapLeft;
  final TextScaler textScaler;

  bool get beside => panel > 0;

  bool get short => RidgeWindow(size).short;

  /// Height of the filter strip.
  double get strip => math.max(44, textScaler.scale(14.5) * 1.3 + 18);

  @override
  bool operator ==(Object other) =>
      other is _Space &&
      other.size == size &&
      other.edge == edge &&
      other.top == top &&
      other.bottom == bottom &&
      other.panel == panel &&
      other.mapLeft == mapLeft &&
      other.textScaler == textScaler;

  @override
  int get hashCode =>
      Object.hash(size, edge, top, bottom, panel, mapLeft, textScaler);
}

/// Shows the map controls while there is map left to control.
class _WhileRoom extends StatelessWidget {
  const _WhileRoom({
    required this.sheet,
    required this.limit,
    required this.child,
  });

  final CampusSheetController sheet;

  /// Sheet height at which they start to give way.
  final double limit;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: sheet,
    child: child,
    builder: (context, child) {
      final room = limit.isFinite
          ? (1 - (sheet.value - limit) / 48).clamp(0.0, 1.0)
          : 1.0;
      return IgnorePointer(
        ignoring: room < .5,
        child: ExcludeSemantics(
          excluding: room < .5,
          child: Opacity(opacity: room, child: child),
        ),
      );
    },
  );
}

/// Fades and folds a control away, inert from the first frame.
class _Tuck extends StatelessWidget {
  const _Tuck({
    required this.away,
    required this.child,
    this.alignment = Alignment.topCenter,
  });

  final bool away;
  final Alignment alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = context.reduceMotion
        ? Duration.zero
        : RidgeMotion.standard;
    return IgnorePointer(
      ignoring: away,
      child: ExcludeSemantics(
        excluding: away,
        child: AnimatedOpacity(
          opacity: away ? 0 : 1,
          duration: duration,
          curve: RidgeMotion.curve,
          child: AnimatedAlign(
            alignment: alignment,
            heightFactor: away ? 0 : 1,
            duration: duration,
            curve: RidgeMotion.enter,
            child: child,
          ),
        ),
      ),
    );
  }
}
