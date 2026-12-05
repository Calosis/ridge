import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../content_json.dart';
import '../portal/student_models.dart';
import '../services/uct_products.dart';
import 'uct_content_models.dart';

typedef UctContentSnapshot = ({
  Map<String, dynamic> config,
  List<UctFeature> features,
  Map<String, List<GuideItem>> guides,
  List<UctMap> maps,
  Map<String, CampusPosition> positions,
});

typedef CachedUctContent = ({UctContentSnapshot snapshot, DateTime? updatedAt});

CachedUctContent? parseCachedUctContent(
  ({String source, TargetPlatform platform}) input,
) {
  final cached = object(jsonDecode(input.source));
  if (cached.isEmpty) return null;

  return (
    snapshot: parseUctContent(
      config: object(cached['config']),
      guide: object(cached['guide']),
      geography: object(cached['maps']),
      platform: input.platform,
    ),
    updatedAt: DateTime.tryParse(scalar(cached['at'])),
  );
}

UctContentSnapshot parseBundledUctContent(
  ({List<String> files, TargetPlatform platform}) input,
) => parseUctContent(
  config: object(jsonDecode(input.files[0])),
  guide: object(jsonDecode(input.files[1])),
  geography: object(jsonDecode(input.files[2])),
  platform: input.platform,
);

UctContentSnapshot parseUctContent({
  required Map<String, dynamic> config,
  required Map<String, dynamic> guide,
  required Map<String, dynamic> geography,
  required TargetPlatform platform,
}) {
  final features = _parseFeatures(config, platform);
  final guides = _parseGuides(guide);
  final maps = records(geography['maps']).map(UctMap.fromJson).toList();
  final positions = {
    for (final entry in object(geography['positions']).entries)
      entry.key: CampusPosition.fromJson(entry.key, object(entry.value)),
  };

  if (maps.isEmpty || positions.isEmpty || guides.isEmpty) {
    throw const FormatException('Incomplete UCT content');
  }

  return (
    config: config,
    features: features,
    guides: guides,
    maps: maps,
    positions: positions,
  );
}

List<UctFeature> _parseFeatures(
  Map<String, dynamic> config,
  TargetPlatform platform,
) {
  final features = records(config['menu'])
      .map((json) => UctFeature.fromJson(json, platform: platform))
      .where((feature) => feature.id.isNotEmpty && feature.title.isNotEmpty)
      .toList();
  if (features.isEmpty) {
    throw const FormatException('Empty service catalogue');
  }

  final tileOrder = object(config['web2Data'])['tileOrder'] as List? ?? [];
  final rankById = <String, int>{};
  for (final (index, feature) in features.indexed) {
    rankById[feature.id] = tileOrder.length + index;
  }

  final publishedRanks = <String, int>{};
  for (final (index, id) in tileOrder.indexed) {
    publishedRanks.putIfAbsent(scalar(id), () => index);
  }
  rankById.addAll(publishedRanks);

  features.sort((first, second) {
    return rankById[first.id]!.compareTo(rankById[second.id]!);
  });
  return features;
}

Map<String, List<GuideItem>> _parseGuides(Map<String, dynamic> guide) {
  final guides = <String, List<GuideItem>>{};
  for (final section in records(guide['content'])) {
    final menuId = scalar(section['menuCode']);
    guides[menuId] = records(section['items'])
        .map((item) => GuideItem.fromJson(item, menuId: menuId))
        .toList();
  }
  return guides;
}

({UctContentSnapshot snapshot, String cache}) prepareUctContentRefresh(
  ({
    Map<String, dynamic> startup,
    Map<String, dynamic> guide,
    Map<String, dynamic> geography,
    TargetPlatform platform,
    DateTime checkedAt,
  })
  request,
) {
  final startup = request.startup;
  final config = <String, dynamic>{
    for (final key in [
      'menu',
      'aekToolbars',
      'webUIComponents',
      'mapsUpd',
      'locationsLastUpdated',
      'web2Data',
    ])
      if (startup[key] != null) key: startup[key],
    'integrations': publishedIntegrations(startup),
    'productContent': publishedProducts(startup),
  };

  return (
    snapshot: parseUctContent(
      config: config,
      guide: request.guide,
      geography: request.geography,
      platform: request.platform,
    ),
    cache: jsonEncode({
      'config': config,
      'guide': request.guide,
      'maps': request.geography,
      'at': request.checkedAt.toIso8601String(),
    }),
  );
}

/// Retain routing IDs, never product credentials or the full startup response.
Map<String, String> publishedIntegrations(Map<String, dynamic> startup) {
  final output = <String, String>{};
  for (final feature in records(startup['menu'])) {
    final action = Uri.tryParse(scalar(feature['action']));
    if (action?.host == 'productscreen' &&
        action!.pathSegments.firstOrNull == 'grades') {
      output['grades'] = action.pathSegments.last;
    }
  }
  try {
    dynamic products = startup['products'];
    if (products is String) products = jsonDecode(products);
    for (final product in records(object(products)['product'])) {
      if (scalar(product['name']).toUpperCase() != 'OUTLOOK') continue;
      final instances = object(product['instances'])['instance'];
      for (final instance
          in instances is List ? records(instances) : [object(instances)]) {
        dynamic configuration = instance['config'];
        if (configuration is String) configuration = jsonDecode(configuration);
        final id = scalar(
          object(object(configuration)['connection'])['integrationProfileId'],
        );
        if (RegExp(r'^\d+$').hasMatch(id)) output['outlook'] = id;
      }
    }
  } catch (_) {
    /* Older profiles may omit product metadata. */
  }
  return output;
}
