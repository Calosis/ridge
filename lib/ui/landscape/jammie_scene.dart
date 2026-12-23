import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'jammie_bus.dart';
import 'paper_trees.dart';
import 'scene_light.dart';

/// What there is to see at the stop.
enum JammieStopState {
  /// A bus with a published time is on its way.
  coming,

  /// Nobody knows when one leaves, so one stands in the bay without lights.
  parked,

  /// The road, and no bus.
  empty,

  /// The road with more than one stop to choose from.
  stops,
}

/// The road along the foot of the mountain, with a stop at its far side. In
/// South Africa buses drive on the left, so there they go to the right, and
/// their doors are at the side that is not seen.
abstract final class JammieRoad {
  static const height = 92.0;

  /// Pixels for one unit of the bus, which is ten centimetres.
  static const scale = 1.12;

  /// From back to front: the pavement, its kerb, where the wheels stand, the
  /// middle of the road, and the kerb on this side.
  static const _paving = 61.6, _kerb = 66.0, _wheels = 74.6, _middle = 78.4;
  static const _near = 87.4;

  /// How deep the bay is.
  static const _depth = 3.4;

  /// Where the front of a bus is that leaves in [minutes]. A picture of the
  /// published time: at the sign when it is due, most of a bus length before it
  /// with three minutes to go, and half behind the bush with half an hour.
  static double front(num minutes, double width) {
    const far = 74.0;
    final stop = width - 89;
    return stop + (far - stop) * math.pow((minutes / 30).clamp(0, 1), .35);
  }

  /// The front of a bus that waits in the bay.
  static double bay(double width) => width / 2 + 40;
}

/// Everything behind the bus, with the stop.
class JammieRoadPainter extends CustomPainter {
  const JammieRoadPainter(this.light, this.state);

  final SceneLight light;
  final JammieStopState state;

  @override
  void paint(Canvas c, Size size) {
    final sky = light.sky;
    final w = size.width;
    c
      ..clipRect(Offset.zero & size)
      ..drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            const Offset(0, 62),
            [sky.top, sky.mid, sky.bottom],
            const [0, .5, 1],
          ),
      );
    if (sky.stars > .1) _stars(c, w);
    // The slopes come down from the left and run out behind the stop.
    c
      ..drawPath(
        _slope(w, const [-4, 6, 20, 25, 34, 40, 44]),
        Paint()..color = mixed(sky.back, sky.bottom, .28),
      )
      ..drawPath(
        _slope(w, const [17, 30, 36, 41, 50, 49, 52]),
        Paint()..color = mixed(sky.back, sky.ridge, .75),
      );
    final wood = PaperTrees();
    final random = math.Random(5);
    for (var x = w * .58; x > -8; x -= 5 + random.nextDouble() * 7) {
      final along = 1 - x / w / .58;
      wood.shrubs(
        Rect.fromLTRB(x, 50 - along * 14 - random.nextDouble() * 5, x + 3, 64),
        random.nextInt(99),
        size: 4.2,
      );
    }
    wood.paint(c, light, leaf: const Color(0xFF47705A), far: .46);

    // Behind the road: a hedge, trees that stand apart, and a stone wall.
    PaperTrees()
      ..pine(w * .27, 60, 43, 7)
      ..pine(w * .36, 60, 35, 23)
      ..oak(w * .53, 60, 30, 4)
      ..pine(w * .70, 60, 40, 11)
      ..cypress(w * .955, 60, 33, 8)
      ..cypress(w * .985, 60, 40, 3)
      ..shrubs(Rect.fromLTRB(0, 51, w * .2, 61), 9, size: 5)
      ..shrubs(Rect.fromLTRB(w * .40, 53, w * .66, 61), 12, size: 4.4)
      ..shrubs(Rect.fromLTRB(w * .74, 53, w * .95, 61), 31, size: 4.6)
      ..paint(c, light, far: .10);
    const stone = Color(0xFFD9C29C);
    c
      ..drawRect(
        Rect.fromLTRB(0, 57.4, w, JammieRoad._paving),
        Paint()..color = light.shaded(stone, .16),
      )
      ..drawRect(
        Rect.fromLTRB(0, 56.6, w, 57.8),
        Paint()..color = light.lit(stone),
      );
    _road(c, w, size.height);
    for (final x in _lamps(w)) {
      _lamp(c, x);
    }
    _sign(c, w - 77);
    if (state == JammieStopState.stops) {
      _sign(c, w * .30);
      _sign(c, w * .54);
    }
    _shelter(c, w - 35);
  }

  static List<double> _lamps(double w) => [w * .21, w * .615];

  void _road(Canvas c, double w, double h) {
    const kerb = JammieRoad._kerb, depth = JammieRoad._depth;
    final edge = Path()..moveTo(0, kerb);
    if (state == JammieStopState.parked) {
      // The bay where a bus can wait, cut into the pavement.
      final front = JammieRoad.bay(w);
      edge
        ..lineTo(front - 124, kerb)
        ..lineTo(front - 114, kerb - depth)
        ..lineTo(front + 10, kerb - depth)
        ..lineTo(front + 20, kerb);
    }
    edge.lineTo(w, kerb);
    const asphalt = Color(0xFF626973);
    c
      ..drawRect(
        Rect.fromLTRB(0, JammieRoad._paving, w, kerb + 1),
        Paint()..color = light.on(const Color(0xFFCFC6B6)),
      )
      ..drawPath(
        Path.from(edge)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close(),
        Paint()..color = light.on(asphalt),
      )
      ..drawPath(
        edge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = light.lit(const Color(0xFFE6DFD0)),
      );
    if (state == JammieStopState.parked) {
      // Its edge on the road.
      final front = JammieRoad.bay(w);
      final mark = Paint()
        ..color = light.on(const Color(0xFFE9E3D4)).withValues(alpha: .55);
      for (var x = front - 120; x < front + 14; x += 9) {
        c.drawRect(Rect.fromLTWH(x, JammieRoad._wheels - 1.8, 5, .9), mark);
      }
    }
    final dash = Paint()
      ..color = light.on(const Color(0xFFE9E3D4)).withValues(alpha: .8);
    for (var x = 10.0; x < w; x += 30) {
      c.drawRect(Rect.fromLTWH(x, JammieRoad._middle, 15, 1.1), dash);
    }
    for (final x in _lamps(w)) {
      paintGlow(c, Offset(x, 69), 34, 5, lampWarm, .34 * light.lamps);
    }
  }

  void _stars(Canvas c, double w) {
    final random = math.Random(19);
    c.drawRawPoints(
      ui.PointMode.points,
      Float32List.fromList([
        for (var i = 0; i < w ~/ 9; i++) ...[
          random.nextDouble() * w,
          3 + math.pow(random.nextDouble(), 1.4) * 34,
        ],
      ]),
      Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.1
        ..color = Colors.white.withValues(alpha: .6 * light.sky.stars),
    );
  }

  /// Seven heights from the left edge to the right one.
  static Path _slope(double w, List<double> heights) {
    final step = w / (heights.length - 1);
    final path = Path()
      ..moveTo(0, 70)
      ..lineTo(0, heights.first);
    for (var i = 1; i < heights.length; i++) {
      final x = step * i;
      path.cubicTo(
        x - step * .6,
        heights[i - 1],
        x - step * .45,
        heights[i],
        x,
        heights[i],
      );
    }
    return path
      ..lineTo(w, 70)
      ..close();
  }

  /// The green lamp posts of the campus.
  void _lamp(Canvas c, double x) {
    final post = Paint()..color = light.shaded(const Color(0xFF2F6B58), .2);
    paintGlow(c, Offset(x, 31), 17, 15, lampWarm, .6 * light.lamps);
    c
      ..drawRect(Rect.fromLTRB(x - .6, 33, x + .6, 64), post)
      ..drawRect(Rect.fromLTRB(x - 1.2, 60, x + 1.2, 64), post)
      ..drawOval(
        Rect.fromCenter(center: Offset(x, 31.4), width: 4.4, height: 4.8),
        Paint()
          ..color = mixed(
            light.on(const Color(0xFFF3EEDF)),
            lampNear,
            light.lamps,
          ),
      )
      ..drawRect(Rect.fromLTRB(x - 1.6, 33.4, x + 1.6, 34.4), post);
  }

  /// The roof over the stop: ribbed steel on posts that fork at the top, with
  /// their feet in concrete. A person fits under it twice.
  void _shelter(Canvas c, double x) {
    const ground = 64.8, half = 32.0, low = 38.6, high = 35.4;
    final steel = Paint()..color = light.shaded(const Color(0xFF333B45), .16);
    paintGlow(c, Offset(x, 46), 40, 21, lampWarm, .5 * light.lamps);
    final beam = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = steel.color;
    for (final post in [x - 17, x + 17]) {
      c
        ..drawRect(Rect.fromLTRB(post - 1, 46, post + 1, ground), steel)
        ..drawPath(
          Path()
            ..moveTo(post - 11, 39)
            ..lineTo(post, 47.6)
            ..lineTo(post + 11, 38.4)
            ..moveTo(post - 5, 39)
            ..lineTo(post, 45)
            ..lineTo(post + 5, 38.6),
          beam,
        )
        ..drawRect(
          Rect.fromLTRB(post - 2.6, ground - 3.6, post + 2.6, ground),
          Paint()..color = light.on(const Color(0xFFA9A79F)),
        );
    }
    // Seen a little from below: the sheets, and the light on their edge.
    c.drawPath(
      Path()..addPolygon([
        Offset(x - half, high),
        Offset(x + half, high - .8),
        Offset(x + half - 2, low),
        Offset(x - half - 2, low + .6),
      ], true),
      steel,
    );
    // Two tubes under it.
    final tube = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round
      ..color = lampNear.withValues(alpha: light.lamps);
    for (final at in const [-8.0, 21.0]) {
      c.drawLine(Offset(x + at, 39.9), Offset(x + at + 8, 39.8), tube);
    }
    final rib = Paint()
      ..strokeWidth = .7
      ..color = light.lit(const Color(0xFF7C8792));
    for (var at = -half; at <= half; at += 2.2) {
      final top = high - (at + half) / (2 * half) * .8;
      c.drawLine(Offset(x + at, top - .5), Offset(x + at + 1.2, top - .5), rib);
    }
    c.drawLine(
      Offset(x - half, high + .1),
      Offset(x + half, high - .7),
      Paint()
        ..strokeWidth = .8
        ..color = light.lit(const Color(0xFF66717D)),
    );
  }

  void _sign(Canvas c, double x) {
    const blue = Color(0xFF1F5FA8);
    c
      ..save()
      ..translate(x, 65)
      ..drawRect(
        const Rect.fromLTRB(-.6, -20, .6, 0),
        Paint()..color = light.shaded(const Color(0xFF6B7682), .2),
      )
      ..drawRRect(
        RRect.fromLTRBR(-4.6, -30, 4.6, -19, const Radius.circular(1.6)),
        Paint()..color = light.on(blue),
      );
    // A bus from the front.
    final white = Paint()..color = light.on(const Color(0xFFFDFBF5));
    c
      ..drawRRect(
        RRect.fromLTRBR(-2.9, -28.2, 2.9, -21.6, const Radius.circular(1)),
        white,
      )
      ..drawRect(const Rect.fromLTRB(-2.4, -21.9, -1.2, -20.6), white)
      ..drawRect(const Rect.fromLTRB(1.2, -21.9, 2.4, -20.6), white)
      ..drawRect(
        const Rect.fromLTRB(-2.1, -27.2, 2.1, -24.4),
        Paint()..color = light.on(blue),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(JammieRoadPainter old) =>
      old.light != light || old.state != state;
}

/// The bus, on a layer of its own, as it is all that moves.
class JammieBusPainter extends CustomPainter {
  const JammieBusPainter(
    this.light, {
    required this.front,
    this.inService = true,
  });

  final SceneLight light;

  /// Of the bus, from the left edge.
  final double front;

  /// Whether it drives. One that does not waits in the bay without lights.
  final bool inService;

  @override
  void paint(Canvas c, Size size) => c
    ..clipRect(Offset.zero & size)
    ..translate(front, JammieRoad._wheels - (inService ? 0 : JammieRoad._depth))
    ..scale(JammieRoad.scale)
    ..drawPicture(JammieBusArt.of(light, inService: inService).picture);

  @override
  bool shouldRepaint(JammieBusPainter old) =>
      old.light != light || old.front != front || old.inService != inService;
}

/// This side of the road, with the bush that a bus comes out from.
class JammieNearPainter extends CustomPainter {
  const JammieNearPainter(this.light);

  final SceneLight light;

  @override
  void paint(Canvas c, Size size) {
    final w = size.width, h = size.height;
    const near = JammieRoad._near;
    c
      ..clipRect(Offset.zero & size)
      ..drawRect(
        Rect.fromLTRB(0, near, w, h),
        Paint()..color = light.on(const Color(0xFFCFC6B6)),
      )
      ..drawRect(
        Rect.fromLTRB(0, near, w, near + 1.4),
        Paint()..color = light.lit(const Color(0xFFEDE6D8)),
      );
    PaperTrees()
      ..bush(-4, h + 2, 84, 52, 41)
      ..bush(38, h + 2, 44, 27, 14)
      ..paint(c, light, leaf: const Color(0xFF355E48));
  }

  @override
  bool shouldRepaint(JammieNearPainter old) => old.light != light;
}
