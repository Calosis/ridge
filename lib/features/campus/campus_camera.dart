import 'dart:ui';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';

typedef _View = ({Offset center, double zoom, double rotation});

/// Moves the map to an answer smoothly, and knows when the student has moved
/// it away again.
class CampusCamera {
  CampusCamera({required TickerProvider vsync})
    : _motion = AnimationController(vsync: vsync) {
    _motion.addListener(_step);
  }

  static const minZoom = 5.0;
  static const maxZoom = 19.0;
  static const _crs = Epsg3857();

  final map = MapController();
  final AnimationController _motion;

  /// True once the view is no longer the one Ridge framed.
  final moved = ValueNotifier(false);
  bool ready = false;
  late _View _from;
  late _View _to;
  ({LatLng point, Offset anchor, double from, double to})? _zoom;

  bool get rotated => ready && map.camera.rotation % 360 != 0;

  /// Frames [points] inside [padding], north up. [home] is false for a detour,
  /// such as a cluster, that the student may want to come back from.
  void frame(
    List<LatLng> points, {
    required EdgeInsets padding,
    required double maxZoom,
    bool animate = true,
    bool home = true,
  }) {
    if (!ready || points.isEmpty) return;

    final now = map.camera;
    final target = CameraFit.coordinates(
      coordinates: points,
      padding: padding,
      maxZoom: maxZoom,
      minZoom: minZoom,
    ).fit(now.withRotation(0));
    moved.value = !home;
    stop();
    _from = _view(now);
    _to = _view(target);
    if (!animate) {
      _apply(_to);
      return;
    }
    // Crossing the city would load every tile on the way. Arrive instead.
    final distance =
        (_to.center - _from.center).distance *
        _crs.scale(target.zoom) /
        _crs.scale(0);
    if (distance > now.nonRotatedSize.longestSide * 3) {
      _from = (center: _to.center, zoom: _to.zoom - .7, rotation: _to.rotation);
    }
    _motion.duration = const Duration(milliseconds: 520);
    _motion.forward(from: 0);
  }

  /// Zooms by [steps] around [anchor], given from the centre of the map. Quick
  /// taps add up.
  void zoomBy(double steps, {required Offset anchor, bool animate = true}) {
    if (!ready) return;

    final now = map.camera;
    final heading = _motion.isAnimating ? _zoom?.to : null;
    final goal = ((heading ?? now.zoom) + steps).clamp(minZoom, maxZoom);
    stop();
    moved.value = true;
    final point = _at(anchor);
    if (!animate) {
      map.move(point, goal, offset: anchor);
      return;
    }
    _zoom = (point: point, anchor: anchor, from: now.zoom, to: goal);
    _motion.duration = const Duration(milliseconds: 260);
    _motion.forward(from: 0);
  }

  /// Moves what is at [from] to [to], both given from the centre of the map.
  /// For when the part of the map that is in view changes shape.
  void shift(Offset from, Offset to) {
    if (!ready || from == to) return;

    stop();
    map.move(_at(from), map.camera.zoom, offset: to);
  }

  /// Where [point] is on the screen, from the centre of the map.
  Offset fromCentre(LatLng point) =>
      map.camera.latLngToScreenOffset(point) -
      map.camera.nonRotatedSize.center(Offset.zero);

  LatLng _at(Offset fromCentre) => map.camera.screenOffsetToLatLng(
    map.camera.nonRotatedSize.center(Offset.zero) + fromCentre,
  );

  /// A gesture always wins over an animation.
  void stop() {
    _motion.stop();
    _zoom = null;
  }

  void _step() {
    final t = RidgeMotion.enter.transform(_motion.value);
    if (_zoom case final zoom?) {
      map.move(
        zoom.point,
        lerpDouble(zoom.from, zoom.to, t)!,
        offset: zoom.anchor,
      );
      return;
    }
    _apply((
      center: Offset.lerp(_from.center, _to.center, t)!,
      zoom: lerpDouble(_from.zoom, _to.zoom, t)!,
      rotation: lerpDouble(_from.rotation, _to.rotation, t)!,
    ));
  }

  void _apply(_View view) => map.moveAndRotate(
    _crs.offsetToLatLng(view.center, 0),
    view.zoom,
    view.rotation,
  );

  static _View _view(MapCamera camera) {
    final turn = camera.rotation % 360;
    return (
      center: _crs.latLngToOffset(camera.center, 0),
      zoom: camera.zoom,
      rotation: turn > 180 ? turn - 360 : turn,
    );
  }

  void dispose() {
    _motion.dispose();
    moved.dispose();
    map.dispose();
  }
}
