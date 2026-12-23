import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';

/// How a view fills a header that is much wider than it is high, on a tablet or
/// a phone on its side. The title keeps the left; the mountain gets the rest.
@immutable
class WideFraming {
  const WideFraming({
    required this.center,
    required this.anchor,
    this.zoom = 1,
    this.reach = .45,
    this.sink = .4,
  });

  /// The point of the panorama to look at, and where it goes across the
  /// picture. Both run from 0 to 1.
  final double center;
  final double anchor;

  /// How much of the width the mountain takes. 1 is about three quarters.
  final double zoom;

  /// How high the table may stand, as a fraction of the header.
  final double reach;

  /// To get closer than [reach] allows, the foot of the mountain may drop
  /// below the horizon by up to this fraction of its height.
  final double sink;

  static WideFraming lerp(WideFraming a, WideFraming b, double t) =>
      WideFraming(
        center: lerpDouble(a.center, b.center, t)!,
        anchor: lerpDouble(a.anchor, b.anchor, t)!,
        zoom: lerpDouble(a.zoom, b.zoom, t)!,
        reach: lerpDouble(a.reach, b.reach, t)!,
        sink: lerpDouble(a.sink, b.sink, t)!,
      );

  @override
  bool operator ==(Object other) =>
      other is WideFraming &&
      other.center == center &&
      other.anchor == anchor &&
      other.zoom == zoom &&
      other.reach == reach &&
      other.sink == sink;

  @override
  int get hashCode => Object.hash(center, anchor, zoom, reach, sink);
}

/// Where a screen stands in the one Table Mountain panorama.
///
/// The mountain itself never changes. A view only chooses which part of it is
/// in the picture, so moving between tabs feels like turning your head.
@immutable
class LandscapeView {
  const LandscapeView({
    required this.center,
    this.zoom = 1,
    this.anchor = .5,
    this.sink = 0,
    this.wide = _whole,
  });

  /// The point of the panorama to look at, from 0 (the slopes east of Devil's
  /// Peak) to 1 (the Atlantic beyond Lion's Head).
  final double center;

  /// How close to stand. 1 fits the whole mountain on a phone.
  final double zoom;

  /// Where [center] sits across the picture, from 0 (left) to 1 (right).
  /// Beyond the middle, it leaves open sky beside a title.
  final double anchor;

  /// How far the foot of the mountain drops below the horizon line, as a
  /// fraction of the mountain's height. Close views hide the city this way.
  final double sink;

  /// The same view in a header that is much wider than it is high.
  final WideFraming wide;

  /// The greeting runs across the top of a wide Today header, so the mountain
  /// stays below it, and its middle stays clear of the text on either side.
  static const _whole = WideFraming(
    center: .459,
    anchor: .585,
    reach: .41,
    sink: .2,
  );

  /// The whole scene, with the table in the middle.
  static const today = LandscapeView(center: .507, zoom: .88);

  /// Devil's Peak, rising to the right of the title.
  static const schedule = LandscapeView(
    center: .325,
    zoom: 1.55,
    anchor: .66,
    sink: .16,
    wide: WideFraming(center: .325, anchor: .58),
  );

  /// The cliffs of the table and Platteklip Gorge, over the near hills.
  static const amathuba = LandscapeView(
    center: .471,
    zoom: 2.15,
    anchor: .68,
    sink: .67,
    wide: WideFraming(center: .471, anchor: .64, sink: .55),
  );

  /// Lion's Head behind Signal Hill, with the Twelve Apostles beyond.
  static const hub = LandscapeView(
    center: .71,
    zoom: 2.3,
    anchor: .52,
    sink: .34,
    wide: WideFraming(center: .71, anchor: .76, zoom: .85),
  );

  static LandscapeView lerp(LandscapeView a, LandscapeView b, double t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    return LandscapeView(
      center: lerpDouble(a.center, b.center, t)!,
      zoom: lerpDouble(a.zoom, b.zoom, t)!,
      anchor: lerpDouble(a.anchor, b.anchor, t)!,
      sink: lerpDouble(a.sink, b.sink, t)!,
      wide: WideFraming.lerp(a.wide, b.wide, t),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LandscapeView &&
      other.center == center &&
      other.zoom == zoom &&
      other.anchor == anchor &&
      other.sink == sink &&
      other.wide == wide;

  @override
  int get hashCode => Object.hash(center, zoom, anchor, sink, wide);
}
