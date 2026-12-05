import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/campus/uct_content.dart';

/// Clusters use fixed world coordinates, never viewport edges or fractional
/// zoom. A small dead band prevents repeated splits/merges near a zoom boundary.
class CampusMarkerClusters {
  int? _level;
  String? _selected;
  List<CampusPosition> _places = [];
  final _levels = <int, List<List<CampusPosition>>>{};

  List<List<CampusPosition>> resolve(
    List<CampusPosition> places,
    double zoom, {
    String? selected,
  }) {
    if (!listEquals(places, _places) || _selected != selected) {
      _places = List.of(places);
      _selected = selected;
      _levels.clear();
    }
    if (_level == null) {
      _level = zoom.floor();
    } else if (zoom >= _level! + 1.15) {
      _level = (zoom - .15).floor();
    } else if (zoom < _level! - .15) {
      _level = (zoom + .15).floor();
    }
    return _levels.putIfAbsent(_level!, () => _cluster(_level!));
  }

  List<List<CampusPosition>> _cluster(int level) {
    final places = _places.where((p) => p.mapped && p.id != _selected).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    final projected = {
      for (final p in places)
        p.id: const Epsg3857().latLngToOffset(
          LatLng(p.latitude!, p.longitude!),
          level.toDouble(),
        ),
    };
    final cells = <(int, int), List<CampusPosition>>{};
    for (final p in places) {
      final point = projected[p.id]!;
      (cells[((point.dx / 44).floor(), (point.dy / 44).floor())] ??= []).add(p);
    }
    final clusters = cells.values.toList();
    var merged = true;
    while (merged) {
      merged = false;
      final centers = clusters
          .map(
            (group) =>
                group.fold(Offset.zero, (sum, p) => sum + projected[p.id]!) /
                group.length.toDouble(),
          )
          .toList();
      for (var i = 0; i < clusters.length && !merged; i++) {
        for (var j = i + 1; j < clusters.length; j++) {
          if ((centers[i] - centers[j]).distanceSquared < 44 * 44) {
            clusters[i].addAll(clusters.removeAt(j));
            merged = true;
            break;
          }
        }
      }
    }
    for (final group in clusters) {
      group.sort((a, b) => a.id.compareTo(b.id));
    }
    // Keep the selected pin independent and on top of the other markers.
    final selected = _places
        .where((p) => p.id == _selected && p.mapped)
        .firstOrNull;
    return [
      ...clusters,
      if (selected != null) [selected],
    ];
  }
}
