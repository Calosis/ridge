import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../mountain_art.dart' show tracePoints;
import '../mountain_trace.dart';

/// One mountain to cut out of the skyline above the campus.
///
/// The outline and the faces come from the same elevation data as the mountain
/// in the headers. The rock around one summit is taken out of it, and both
/// sides run down to the ground.
class RangeShape {
  RangeShape._(
    this._trace,
    this._from,
    this._summit,
    this._to, {
    required double left,
    this._hold = .4,
    this._spur = 0,
    this.mirrored = false,
  }) : left = mirrored ? 2 - left : left {
    _line = [
      for (final p in tracePoints(_trace.skyline))
        if (p.dx > _from && p.dx < _to) p,
    ];
    _top = _line.map((p) => -_rise(p)).reduce(math.max);
    _profile = [
      const Offset(-1, 0),
      for (final p in _line) Offset(_side(p.dx), -_rise(p) / _top),
      const Offset(1, 0),
    ];
  }

  final MassifTrace _trace;

  /// The part of the panorama it is cut from.
  final double _from, _summit, _to;

  /// How much of each side stays as it is before it runs out.
  final double _hold;
  final int _spur;
  final bool mirrored;

  /// Whether it has a top rather than a summit. Alone in a wide picture that
  /// would be a hill.
  bool get flat => _trace == MountainTrace.table && _summit > 400;

  /// How far it reaches to the left and the right of its summit. They are 2
  /// together.
  final double left;
  double get right => 2 - left;

  late final List<Offset> _line;
  late final double _top;

  /// The skyline from -1 to 1 before it is [mirrored], and from 0 to 1 high.
  late final List<Offset> _profile;

  double _side(double x) =>
      (x < _summit
              ? (x - _summit) / (_summit - _from)
              : (x - _summit) / (_to - _summit))
          .clamp(-1.0, 1.0);

  double _rise(Offset p) {
    final t = ((_side(p.dx).abs() - _hold) / (1 - _hold)).clamp(0.0, 1.0);
    return p.dy * (1 - t * t * (3 - 2 * t));
  }

  /// How high it is at [side], which is -1 at the left foot, 0 at the summit
  /// and 1 at the right foot.
  double heightAt(double side) {
    final x = mirrored ? -side : side;
    if (x <= -1 || x >= 1) return 0;
    for (var i = 1; i < _profile.length; i++) {
      final a = _profile[i - 1], b = _profile[i];
      if (x > b.dx) continue;
      return b.dx == a.dx
          ? math.max(a.dy, b.dy)
          : lerpDouble(a.dy, b.dy, (x - a.dx) / (b.dx - a.dx))!;
    }
    return 0;
  }

  /// The mountain in paper: its summit is [high] above (0, 0), and its feet are
  /// [left] and [right] of that.
  RangeCut cut({
    required double left,
    required double right,
    required double high,
  }) {
    Offset at(double side, double up) {
      final x = mirrored ? -side : side;
      return Offset(x * (x < 0 ? left : right), -up * high);
    }

    Offset place(Offset p) => at(_side(p.dx), -_rise(p) / _top);
    Path faces(String outlines) {
      final path = Path()..fillType = PathFillType.evenOdd;
      if (outlines.isEmpty) return path;
      for (final outline in outlines.split(';')) {
        path.addPolygon([for (final p in tracePoints(outline)) place(p)], true);
      }
      return path;
    }

    final (east, west) = (faces(_trace.east), faces(_trace.west));
    final (eastSteep, westSteep) = (
      faces(_trace.eastSteep),
      faces(_trace.westSteep),
    );
    const downs = [1.1, 1.0, .87, .7, .52, .36, .17, -.3];
    return RangeCut(
      outline: Path()
        ..addPolygon([
          for (final p in _profile) at(p.dx, p.dy),
          // The sheet goes on under the ground, for when it rises.
          at(1, -.3),
          at(-1, -.3),
        ], true),
      east: mirrored ? west : east,
      west: mirrored ? east : west,
      eastSteep: mirrored ? westSteep : eastSteep,
      westSteep: mirrored ? eastSteep : westSteep,
      cliff: faces(_trace.cliff),
      away: Path()
        ..addPolygon([
          Offset(-left * 1.2, -high * 1.1),
          for (final (i, down) in downs.indexed)
            Offset(_spurs[_spur][i] * (left + right) / 2, -high * down),
          Offset(-left * 1.2, high * .3),
        ], true),
    );
  }

  static const _spurs = [
    [.0, .0, .05, -.05, .04, -.02, .1, .06],
    [.0, .0, -.04, .05, -.01, .08, .02, .1],
    [.0, .0, .03, .0, .09, .04, .12, .05],
  ];

  /// Devil's Peak, Lion's Head and the western buttresses of the table, from
  /// both sides. Only shapes with about as much rock in them as the others are
  /// here, so that a whole range looks cut by one hand.
  static final all = [
    RangeShape._(MountainTrace.devilsPeak, 192, 268, 380, left: .86),
    RangeShape._(MountainTrace.lionsHead, 532, 587, 676, left: .8, spur: 1),
    RangeShape._(
      MountainTrace.table,
      392,
      446,
      540,
      left: .92,
      hold: .1,
      spur: 2,
    ),
    RangeShape._(
      MountainTrace.devilsPeak,
      192,
      268,
      380,
      left: .86,
      spur: 1,
      mirrored: true,
    ),
    RangeShape._(
      MountainTrace.table,
      214,
      268.5,
      340,
      left: .9,
      hold: .3,
      spur: 2,
    ),
    RangeShape._(
      MountainTrace.lionsHead,
      532,
      587,
      676,
      left: .8,
      mirrored: true,
    ),
    RangeShape._(
      MountainTrace.table,
      392,
      446,
      540,
      left: .92,
      hold: .1,
      spur: 1,
      mirrored: true,
    ),
    // Without its shoulders Devil's Peak is another mountain.
    RangeShape._(
      MountainTrace.devilsPeak,
      222,
      268,
      322,
      left: 1.04,
      hold: .25,
      spur: 2,
    ),
  ];
}

/// The outline of a mountain and the faces in it, in pixels around the middle
/// of its foot.
class RangeCut {
  const RangeCut({
    required this.outline,
    required this.east,
    required this.eastSteep,
    required this.west,
    required this.westSteep,
    required this.cliff,
    required this.away,
  });

  final Path outline;

  /// Rock that turns to the left and to the right, and its steeper parts.
  final Path east, eastSteep, west, westSteep;
  final Path cliff;

  /// The half of it that turns away from a light on the right, up to the ridge
  /// that comes down from the summit. Every mountain has one.
  final Path away;
}
