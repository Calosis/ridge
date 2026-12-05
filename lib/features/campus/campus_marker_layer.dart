import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/campus/uct_content.dart';
import '../../theme/ridge_theme.dart';
import 'campus_explorer.dart';
import 'campus_marker_clusters.dart';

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

class _CampusMarkerLayerState extends State<CampusMarkerLayer> {
  ({
    List<List<CampusPosition>> groups,
    List<UctMap> maps,
    RidgeColors colors,
    String? selected,
    LatLng? location,
  })?
  _markerInputs;
  late MarkerLayer _layer;

  @override
  Widget build(BuildContext context) {
    final groups = widget.clusters.resolve(
      widget.places,
      MapCamera.of(context).zoom,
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
      _layer = MarkerLayer(
        markers: [
          for (final group in groups) _placeMarker(group, colors),
          if (widget.location case final location?)
            _locationMarker(location, colors),
        ],
      );
    }

    // MarkerLayer tracks the camera separately and retains its projected points
    // when the marker configuration stays the same.
    return _layer;
  }

  Marker _placeMarker(List<CampusPosition> group, RidgeColors colors) {
    final place = group.first;
    final clustered = group.length > 1;
    final selected = place.id == widget.selected;
    final size = clustered
        ? 32.0
        : selected
        ? 36.0
        : 26.0;
    final message = clustered ? '${group.length} places' : place.name;
    final (color, icon) = clustered
        ? (colors.surface, null)
        : selected
        ? (colors.primary, Icons.place)
        : _placeStyle(place, colors);

    return Marker(
      key: ValueKey('campus-cluster:${group.map((p) => p.id).join(',')}'),
      point: LatLng(
        group.fold(0.0, (sum, p) => sum + p.latitude!) / group.length,
        group.fold(0.0, (sum, p) => sum + p.longitude!) / group.length,
      ),
      width: 44,
      height: 44,
      child: Semantics(
        button: true,
        label: clustered ? '$message. Zoom in or browse.' : message,
        child: Tooltip(
          message: message,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (clustered) {
                widget.onCluster(group);
              } else {
                widget.onSelect(place);
              }
            },
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: clustered
                        ? colors.atlantic.withValues(alpha: .5)
                        : colors.surface,
                    width: clustered ? 1.5 : 2.5,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 5,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: clustered
                    ? Center(
                        child: Text(
                          '${group.length}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                            fontSize: 12,
                          ),
                        ),
                      )
                    : Icon(
                        icon,
                        color: selected ? colors.onPrimary : colors.surface,
                        size: selected ? 22 : 15,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  (Color, IconData) _placeStyle(CampusPosition place, RidgeColors colors) {
    final categories = widget.directory
        .categoriesOf(place)
        .map((category) => category.name.toLowerCase())
        .join(' ');
    if (categories.contains('lab')) return (colors.atlantic, Icons.computer);
    if (categories.contains('parking')) {
      return (colors.amber, Icons.local_parking);
    }
    if (categories.contains('housing') || categories.contains('residence')) {
      return (colors.protea, Icons.home);
    }
    if (categories.contains('medical')) {
      return (colors.signal, Icons.local_hospital);
    }
    return (colors.primary, Icons.apartment);
  }

  Marker _locationMarker(LatLng location, RidgeColors colors) => Marker(
    key: const ValueKey('campus-user-location'),
    point: location,
    width: 28,
    height: 28,
    child: Tooltip(
      message: 'Your location',
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.atlantic.withValues(alpha: .2),
          border: Border.all(color: colors.atlantic.withValues(alpha: .3)),
        ),
        child: Center(
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.atlantic,
              border: Border.all(color: colors.surface, width: 2),
            ),
          ),
        ),
      ),
    ),
  );
}
