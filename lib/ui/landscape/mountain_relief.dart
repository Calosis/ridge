import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'art_cache.dart';
import 'mountain_art.dart' show tracePoints;
import 'mountain_trace.dart';

/// The mountain of the header as a print in one colour: its faces in light and
/// shade, dissolving into the paper at the foot.
///
/// In a box of [width] by [height], with the foot at the bottom.
class MountainRelief implements LandscapeArt {
  MountainRelief._(this.quiet, this.bright);

  static MountainRelief on(Color paper) => _cache[paper];

  static final _cache = ArtCache<Color, MountainRelief>(
    (paper) => MountainRelief._(
      recordPicture((c) => _paint(c, paper, 0)),
      recordPicture((c) => _paint(c, paper, 1)),
    ),
  );

  static const _left = 90.4, _right = 681.6;
  static const width = _right - _left;
  static const height = 86.0;

  /// The skyline from Devil's Peak to Lion's Head, as one open line.
  static final Path skyline = Path()
    ..addPolygon([
      for (final point in tracePoints(MountainTrace.contour)) _place(point),
    ], false);

  /// The same mountain in the shade, and with the sun on it.
  final ui.Picture quiet, bright;

  @override
  Iterable<ui.Picture> get pictures => [quiet, bright];

  static Offset _place(Offset point) => point.translate(-_left, height);

  static Path _shape(String outlines) {
    final path = Path()..fillType = PathFillType.evenOdd;
    if (outlines.isEmpty) return path;
    for (final outline in outlines.split(';')) {
      path.addPolygon([for (final p in tracePoints(outline)) _place(p)], true);
    }
    return path;
  }

  /// From back to front, and how much further off each one looks.
  static const _massifs = [
    (MountainTrace.apostles, .55),
    (MountainTrace.table, .12),
    (MountainTrace.devilsPeak, 0.0),
    (MountainTrace.lionsHead, 0.0),
    (MountainTrace.signalHill, .1),
  ];

  static void _paint(Canvas c, Color paper, double sun) {
    Paint fade(Color color, double strength) =>
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            const Offset(0, height),
            [
              color.withValues(alpha: strength),
              color.withValues(alpha: strength * .8),
              color.withValues(alpha: 0),
            ],
            const [0, .5, .97],
          );
    for (final (massif, far) in _massifs) {
      final outline = _shape(massif.skyline);
      Color at(Color color) => Color.lerp(color, paper, far)!;
      final rock = Color.lerp(paper, Colors.black, .30 - .14 * sun)!;
      c
        // The paper first, so that nothing behind shows through.
        ..drawPath(outline, Paint()..color = paper)
        ..drawPath(outline, fade(at(rock), 1))
        ..save()
        ..clipPath(outline);
      for (final (shape, color, strength) in [
        (massif.cliff, Colors.white, .07 + .12 * sun),
        (massif.east, Colors.white, .08 + .14 * sun),
        (massif.eastSteep, Colors.white, .05 + .08 * sun),
        (massif.west, Colors.black, .16),
        (massif.westSteep, Colors.black, .12),
      ]) {
        c.drawPath(_shape(shape), fade(color, strength * (1 - far)));
      }
      c.restore();
    }
  }
}
