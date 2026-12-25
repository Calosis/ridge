import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' show Client;
import 'package:http/io_client.dart';
import 'package:http/retry.dart';

import '../../data/freshness.dart';
import '../../data/live/live.dart';

/// Who draws the map, and what they ask of an app that shows it.
///
/// Ridge keeps to OpenStreetMap's rules for its free map pictures:
/// https://operations.osmfoundation.org/policies/tiles/. It says who it is,
/// keeps pictures for as long as the server allows, loads only what is on the
/// screen and right next to it, and shows the credit on the map. Read them
/// before you change this.
@immutable
class MapService {
  const MapService({
    required this.tiles,
    required this.credit,
    required this.licence,
    this.report,
  });

  /// Used until [mapService] has been read, and when it can't be.
  static const openStreetMap = MapService(
    tiles: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    credit: '© OpenStreetMap contributors',
    licence: 'https://www.openstreetmap.org/copyright',
    report: 'https://www.openstreetmap.org/fixthemap',
  );

  /// The address of one picture, with {z}, {x} and {y} in it.
  final String tiles;

  /// Has to be readable on the map at all times.
  final String credit;
  final String licence;

  /// Where a student can say that the map is wrong.
  final String? report;

  @override
  bool operator ==(Object other) =>
      other is MapService &&
      other.tiles == tiles &&
      other.credit == credit &&
      other.licence == licence &&
      other.report == report;

  @override
  int get hashCode => Object.hash(tiles, credit, licence, report);
}

/// Which map to use, from `config/map.json` in Ridge's own repository. When a
/// map service has to go, changing that file is enough: installed versions of
/// Ridge follow within a day.
const mapService = LiveSource(
  id: 'maps.service',
  page: OfficialPage.ridgeMap,
  address:
      'https://raw.githubusercontent.com/Calosis/ridge/master/config/map.json',
  parse: parseMapService,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.weeks,
  maxBytes: 10000,
);

MapService parseMapService(LiveReply reply) {
  final data = reply.json();
  if (data is! Map) throw const FormatException('Not a map service');

  String text(String key) => switch (data[key]) {
    final String value when value.trim().isNotEmpty => value.trim(),
    _ => throw FormatException('The map service has no $key'),
  };
  String address(String key) {
    final value = text(key);
    final uri = Uri.tryParse(value.replaceAll(RegExp('[{}]'), ''));
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw FormatException('Not a safe address for $key', value);
    }
    return value;
  }

  final tiles = address('tiles');
  if (!['{z}', '{x}', '{y}'].every(tiles.contains)) {
    throw FormatException('Not an address of map pictures', tiles);
  }
  return MapService(
    tiles: tiles,
    credit: text('credit'),
    licence: address('licence'),
    report: data['report'] == null ? null : address('report'),
  );
}

/// How Ridge introduces itself to whoever draws the map, so that they know
/// whom to ask when something is wrong. The version is the one in pubspec.yaml.
const mapUserAgent = 'Ridge/1.0 (+https://github.com/Calosis/ridge)';

/// Opens no more connections at once than a browser would, and asks again when
/// the map service is busy for a moment.
Client mapClient() =>
    RetryClient(IOClient(HttpClient()..maxConnectionsPerHost = 6));
