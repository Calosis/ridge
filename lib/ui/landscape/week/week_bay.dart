import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../art_cache.dart';
import '../landscape_look.dart';
import '../mountain_art.dart';
import '../mountain_trace.dart';
import '../scene_light.dart';
import 'week_swell.dart';

/// A week as Table Bay in a small picture: the mountain, a swell for each day
/// and a boat that sails to where the week is.
class WeekBay extends CustomPainter {
  WeekBay({
    required this.heights,
    required this.light,
    required DateTime time,
    required this.day,
    this.sailed = 1,
  }) : hour = DateTime.utc(time.year, time.month, time.day, time.hour);

  /// How full each day is, from Monday on.
  final List<double> heights;
  final SceneLight light;

  /// Campus time, for where the light on the mountain comes from.
  final DateTime hour;

  /// How many days of the week are over. Null before it begins.
  final double? day;

  /// From the edge of the picture (0) to its place (1).
  final double sailed;

  static const height = 128.0;
  static const _horizon = 60.0;

  static final _behind = PictureCache<(SceneLight, DateTime, double)>(3);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..drawPicture(
        _behind.of((light, hour, size.width), (c) => _paintLand(c, size.width)),
      )
      ..translate(0, _horizon);

    const edge = 22.0;
    final step = (size.width - 2 * edge) / 7;
    final swell = WeekSwell(
      days: SwellDays([
        for (var i = 0; i < 7; i++) edge + step * (i + .5),
      ], heights),
      light: light,
      width: size.width,
      deep: size.height - _horizon,
    );
    final to = switch (day) {
      null => 24.0,
      final day => math.max(24.0, edge + step * day),
    };
    swell.paintBehind(canvas);
    swell.paintBoat(canvas, -24 + (to + 24) * sailed, scale: .92);
    swell.paintBefore(canvas);
  }

  /// The sky, and the mountain as it is seen from across the bay.
  void _paintLand(Canvas c, double width) {
    final sky = light.sky;
    c.drawRect(
      Rect.fromLTRB(0, 0, width, _horizon + 1),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, _horizon),
          [sky.top, sky.mid, sky.bottom],
          [0, .5, 1],
        ),
    );
    final art = MountainArt.of(
      LandscapeLook(
        sky: sky,
        canvas: sky.bottom,
        light: MountainLight.at(hour, null),
      ),
    );
    final scale = math.min(width / 400 * .78, .62);
    c
      ..save()
      ..translate(width * .56 - MountainTrace.width * scale / 2, _horizon)
      ..scale(scale);
    for (final massif in Massif.values) {
      if (massif == Massif.boland) continue;
      c.drawPicture(art.massifs[massif.index]);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(WeekBay old) =>
      old.sailed != sailed ||
      old.day != day ||
      old.light != light ||
      old.hour != hour ||
      !listEquals(old.heights, heights);
}
