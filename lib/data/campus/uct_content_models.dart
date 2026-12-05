import 'package:flutter/foundation.dart';

import '../content_json.dart';
import '../portal/student_models.dart';

String _mobileAction(Map<String, dynamic> raw, TargetPlatform targetPlatform) {
  final platform = targetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
  for (final override in records(raw['overrides'])) {
    final platforms = object(override['conditions'])['platforms'];
    if (platforms is List && platforms.contains(platform)) {
      final action = object(override['properties'])['action'];
      if (action != null) return scalar(action);
    }
  }
  return scalar(raw['action'] ?? object(raw['extraWeb2Data'])['action']);
}

class UctFeature {
  UctFeature.fromJson(this.raw, {TargetPlatform? platform})
    : id = scalar(raw['code']),
      title = plainText(raw['desc']),
      kind = scalar(raw['menuRefCode']),
      action = _mobileAction(raw, platform ?? defaultTargetPlatform);

  final Map<String, dynamic> raw;
  final String id;
  final String title;
  final String kind;
  final String action;

  bool get canHide => scalar(raw['disablePersonalisationHideTile']) != 'true';

  List<String> get banners =>
      records(raw['banners'])
          .map((banner) => scalar(banner['advertURL']))
          .where((url) => url.isNotEmpty)
          .toList();

  List<({String title, String url})> get feeds => records(raw['feeds'])
      .map((feed) => (title: plainText(feed['desc']), url: scalar(feed['url'])))
      .toList();
}

class GuideItem {
  GuideItem.fromJson(Map<String, dynamic> json, {required this.menuId})
    : id = scalar(json['itemNo']),
      title = plainText(json['desc']),
      html = scalar(json['htmlContent']),
      url = scalar(json['url']),
      children = records(json['items'])
          .map((item) => GuideItem.fromJson(item, menuId: menuId))
          .toList();

  final String id;
  final String title;
  final String html;
  final String url;
  final String menuId;
  final List<GuideItem> children;

  Iterable<GuideItem> get descendants sync* {
    yield this;
    for (final child in children) {
      yield* child.descendants;
    }
  }
}

class CampusPosition {
  CampusPosition.fromJson(String key, Map<String, dynamic> json)
    : id = key,
      name = plainText(json['desc']),
      latitude = double.tryParse(scalar(json['latitude'])),
      longitude = double.tryParse(scalar(json['longitude'])),
      note = scalar(json['note']),
      image = scalar(json['img']),
      reference = scalar(json['locRef'] ?? json['locationRef'] ?? key);

  final String id;
  final String name;
  final String note;
  final String image;
  final String reference;
  final double? latitude;
  final double? longitude;

  bool get mapped =>
      latitude != null &&
      longitude != null &&
      latitude!.abs() <= 90 &&
      longitude!.abs() <= 180;
}

class CampusCategory {
  CampusCategory.fromJson(Map<String, dynamic> json)
    : id = scalar(json['code']),
      name = plainText(json['desc']),
      positionIds = Set.unmodifiable(
        (json['positions'] as List? ?? []).map(scalar),
      ),
      live = json['realTimeData'] == 'Y',
      service = scalar(json['realTimeServiceName']);

  final String id;
  final String name;
  final String service;
  final bool live;
  final Set<String> positionIds;
}

class UctMap {
  UctMap.fromJson(Map<String, dynamic> json)
    : id = scalar(json['code']),
      name = plainText(json['desc']),
      categories = List.unmodifiable(
        records(json['locations']).map(CampusCategory.fromJson),
      );

  final String id;
  final String name;
  final List<CampusCategory> categories;

  late final Set<String> positionIds = Set.unmodifiable(
    categories.expand((category) => category.positionIds),
  );
}
