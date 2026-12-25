import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/campus/uct_content.dart';
import '../../data/shuttles/shuttle_journeys.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'campus_explorer.dart';
import 'campus_kind.dart';
import 'campus_marker_clusters.dart';
import 'campus_pins.dart';

class CampusMarkerLayer extends StatefulWidget {
  const CampusMarkerLayer({
    super.key,
    required this.directory,
    required this.clusters,
    required this.places,
    required this.selected,
    required this.location,
    required this.onSelect,
    required this.onCluster,
  });

  final CampusExplorer directory;
  final CampusMarkerClusters clusters;
  final List<CampusPosition> places;
  final String? selected;
  final LatLng? location;
  final ValueChanged<CampusPosition> onSelect;
  final ValueChanged<List<CampusPosition>> onCluster;

  @override
  State<CampusMarkerLayer> createState() => _CampusMarkerLayerState();
}

typedef _Group = List<CampusPosition>;

class _CampusMarkerLayerState extends State<CampusMarkerLayer> {
  ({
    List<_Group> groups,
    List<UctMap> maps,
    RidgeColors colors,
    String? selected,
    LatLng? location,
  })?
  _markerInputs;
  List<_Group> _groups = const [];
  Duration _changed = Duration.zero;
  late MarkerLayer _layer;
  MarkerLayer? _leaving;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final groups = widget.clusters.resolve(
      widget.places,
      camera.zoom,
      selected: widget.selected,
    );
    final colors = context.rc;
    final inputs = (
      groups: groups,
      maps: widget.directory.content.maps,
      colors: colors,
      selected: widget.selected,
      location: widget.location,
    );
    if (inputs != _markerInputs) {
      _markerInputs = inputs;
      final before = _groups;
      if (!identical(groups, before)) {
        _changed = SchedulerBinding.instance.currentFrameTimeStamp;
        _leaving = _departures(before, groups, camera);
        _groups = groups;
      }
      _layer = MarkerLayer(
        rotate: true,
        markers: [
          for (final group in groups) _marker(group, before, camera),
          if (widget.location case final location?)
            _locationMarker(location, colors),
        ],
      );
    }

    // MarkerLayer tracks the camera separately and retains its projected points
    // when the marker configuration stays the same.
    return Stack(fit: StackFit.passthrough, children: [?_leaving, _layer]);
  }

  static String _id(_Group group) => group.map((p) => p.id).join(',');

  static LatLng _point(_Group group) => LatLng(
    group.fold(0.0, (sum, p) => sum + p.latitude!) / group.length,
    group.fold(0.0, (sum, p) => sum + p.longitude!) / group.length,
  );

  /// The group in [others] that shares a place with [group].
  static _Group? _relative(_Group group, List<_Group> others) {
    final ids = {for (final place in group) place.id};
    return others
        .where((other) => other.any((place) => ids.contains(place.id)))
        .firstOrNull;
  }

  static Offset _between(LatLng from, LatLng to, MapCamera camera) =>
      camera.latLngToScreenOffset(to) - camera.latLngToScreenOffset(from);

  /// Groups that no longer exist slide into the ones that took their places.
  MarkerLayer? _departures(
    List<_Group> before,
    List<_Group> after,
    MapCamera camera,
  ) {
    if (context.reduceMotion) return null;

    final kept = after.map(_id).toSet();
    final gone = before.where((group) => !kept.contains(_id(group))).toList();
    if (gone.isEmpty) return null;

    return MarkerLayer(
      rotate: true,
      markers: [
        for (final group in gone)
          Marker(
            key: ValueKey('campus-leaving:${_id(group)}'),
            point: _point(group),
            width: 44,
            height: 44,
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: PinTravel(
                  from: Offset.zero,
                  to: switch (_relative(group, after)) {
                    final next? when next.length > group.length => _between(
                      _point(group),
                      _point(next),
                      camera,
                    ),
                    _ => Offset.zero,
                  },
                  leaving: true,
                  since: _changed,
                  child: _face(group),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _face(_Group group) {
    if (group.length == 1) {
      return CampusPin(
        kind: widget.directory.kindOf(group.first),
        selected: group.first.id == widget.selected,
      );
    }
    final kinds = <CampusKind, int>{};
    for (final place in group) {
      final kind = widget.directory.kindOf(place);
      kinds[kind] = (kinds[kind] ?? 0) + 1;
    }
    return CampusClusterPin(
      kinds: {for (final kind in CampusKind.values) kind: ?kinds[kind]},
    );
  }

  Marker _marker(_Group group, List<_Group> before, MapCamera camera) {
    final clustered = group.length > 1;
    final message = clustered ? '${group.length} places' : group.first.name;
    final parent = _relative(group, before);
    final point = _point(group);
    return Marker(
      key: ValueKey('campus-cluster:${_id(group)}'),
      point: point,
      width: 44,
      height: 44,
      child: PinTravel(
        from: parent != null && parent.length > group.length
            ? _between(point, _point(parent), camera)
            : Offset.zero,
        to: Offset.zero,
        leaving: false,
        since: _changed,
        child: Tooltip(
          message: message,
          excludeFromSemantics: true,
          child: Semantics(
            container: true,
            selected: group.first.id == widget.selected,
            child: RidgePress(
              label: clustered ? '$message. Zoom in or browse.' : message,
              depth: .88,
              focusRadius: 22,
              onTap: () => clustered
                  ? widget.onCluster(group)
                  : widget.onSelect(group.first),
              child: _face(group),
            ),
          ),
        ),
      ),
    );
  }

  Marker _locationMarker(LatLng location, RidgeColors colors) => Marker(
    key: const ValueKey('campus-user-location'),
    point: location,
    width: 44,
    height: 44,
    child: Tooltip(
      message: 'Your location',
      child: IgnorePointer(
        child: Center(
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.atlantic.withValues(alpha: .2),
            ),
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.atlantic,
                border: Border.all(color: colors.surface, width: 3),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Jammie stops: square, so they never read as places, and drawn under them.
class CampusStopLayer extends StatefulWidget {
  const CampusStopLayer({
    super.key,
    required this.stops,
    required this.selected,
    required this.onSelect,
  });

  final List<JourneyStop> stops;
  final String? selected;
  final ValueChanged<JourneyStop> onSelect;

  @override
  State<CampusStopLayer> createState() => _CampusStopLayerState();
}

class _CampusStopLayerState extends State<CampusStopLayer> {
  ({List<JourneyStop> stops, String? selected, bool small})? _inputs;
  late MarkerLayer _layer;

  @override
  Widget build(BuildContext context) {
    final inputs = (
      stops: widget.stops,
      selected: widget.selected,
      small: MapCamera.of(context).zoom < 14.5,
    );
    // The camera moves with every frame of a drag, and the pins only with it.
    if (inputs != _inputs) {
      _inputs = inputs;
      _layer = MarkerLayer(
        rotate: true,
        markers: [
          // The chosen stop is drawn last, above its neighbours.
          for (final stop in [
            ...inputs.stops.where((stop) => stop.id != inputs.selected),
            ...inputs.stops.where((stop) => stop.id == inputs.selected),
          ])
            if (stop.point case final point?)
              Marker(
                // Published stops may repeat an id, but never an entry.
                key: ObjectKey(stop),
                point: LatLng(point.latitude, point.longitude),
                width: 44,
                height: 44,
                child: Tooltip(
                  message:
                      '${stop.name} · ${stop.landmark ? 'Exact spot not known' : 'Jammie stop'}',
                  excludeFromSemantics: true,
                  child: Semantics(
                    container: true,
                    selected: stop.id == inputs.selected,
                    child: RidgePress(
                      label:
                          '${stop.name}, ${stop.landmark ? 'exact spot not known' : 'Jammie stop'}',
                      depth: .88,
                      onTap: () => widget.onSelect(stop),
                      child: CampusPin(
                        kind: CampusKind.stop,
                        selected: stop.id == inputs.selected,
                        hollow: stop.landmark,
                        small: inputs.small,
                      ),
                    ),
                  ),
                ),
              ),
        ],
      );
    }
    return _layer;
  }
}
