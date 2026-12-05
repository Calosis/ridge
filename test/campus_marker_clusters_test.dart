import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/features/campus/campus_marker_clusters.dart';

CampusPosition place(String id, double lat, double lng) =>
    CampusPosition.fromJson(id, {
      'desc': id,
      'latitude': '$lat',
      'longitude': '$lng',
    });

List<List<String>> members(List<List<CampusPosition>> groups) =>
    groups.map((g) => g.map((p) => p.id).toList()).toList();

void main() {
  final places = [
    place('a', -33.9576, 18.4607),
    place('b', -33.9576, 18.4613),
    place('c', -33.9585, 18.4607),
    place('d', -33.9585, 18.4613),
    place('far', -33.9500, 18.4700),
  ];
  test(
    'fractional zoom frames retain the same groups and geographic anchors',
    () {
      final model = CampusMarkerClusters();
      final original = model.resolve(places, 16.2);
      for (final zoom in [16.21, 16.5, 16.99, 17.0, 17.14, 16.9, 16.3]) {
        expect(model.resolve(places, zoom), same(original));
      }
    },
  );
  test(
    'crossing a zoom band splits once and boundary jitter cannot toggle it',
    () {
      final model = CampusMarkerClusters();
      final initial = model.resolve(places, 16.5);
      final closer = model.resolve(places, 17.2);
      expect(closer.length, greaterThan(initial.length));
      for (final zoom in [17.05, 17.0, 16.99, 17.01, 16.86]) {
        expect(model.resolve(places, zoom), same(closer));
      }
      expect(model.resolve(places, 16.8), same(initial));
    },
  );
  test('group membership is independent of directory order and viewport', () {
    final model = CampusMarkerClusters();
    final first = members(model.resolve(places, 16.5));
    // No viewport input: map panning/rotation cannot affect cluster membership.
    expect(members(model.resolve(places.reversed.toList(), 16.5)), first);
    expect(
      model.resolve(places, 16.5).expand((g) => g).map((p) => p.id).toSet(),
      places.map((p) => p.id).toSet(),
    );
  });
  test('selection and refreshed coordinates invalidate the cache without losing pins', () {
    final model = CampusMarkerClusters();
    model.resolve(places, 16.5);
    final selected = model.resolve(places, 16.5, selected: 'a');
    expect(selected.last.single.id, 'a');
    expect(selected.expand((g) => g).length, places.length);
    final updated = [...places.skip(1), place('a', -33.90, 18.40)];
    final refreshed = model.resolve(updated, 16.5, selected: 'a');
    expect(refreshed.last.single.latitude, -33.90);
  });
}
