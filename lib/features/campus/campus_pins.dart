import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import 'campus_kind.dart';

/// One place on the map. A flat disc until it is chosen; then it lifts off the
/// ground and points at the exact spot.
class CampusPin extends StatelessWidget {
  const CampusPin({
    super.key,
    required this.kind,
    required this.selected,
    this.hollow = false,
    this.small = false,
  });

  final CampusKind kind;
  final bool selected;

  /// An approximate position: outlined instead of filled.
  final bool hollow;

  /// Seen from far away, where a full pin would hide the city.
  final bool small;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final paint = c.paint(kind.hue);
    final rest = small ? 6.0 : 14.0;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: selected ? 1 : 0),
      duration: context.reduceMotion
          ? Duration.zero
          : selected
          ? RidgeMotion.emphasized
          : RidgeMotion.quick,
      curve: selected ? RidgeMotion.settle : RidgeMotion.curve,
      child: small && !selected
          ? null
          : KindGlyph(
              kind,
              size: 15,
              color: hollow && !selected ? paint.tone : paint.onSolid,
            ),
      builder: (context, t, glyph) {
        final radius = rest + (22 - rest) * t;
        final lift = 31 * t;
        return CustomPaint(
          size: const Size.square(44),
          painter: _PinPainter(
            radius: radius,
            lift: lift,
            square: kind == CampusKind.stop,
            fill: hollow && !selected ? c.raised : paint.solid,
            edge: hollow && !selected ? paint.tone : c.surface,
            shadow: c.shadow,
          ),
          child: glyph == null
              ? const SizedBox.square(dimension: 44)
              : SizedBox.square(
                  dimension: 44,
                  child: Transform.translate(
                    offset: Offset(0, -lift),
                    child: Transform.scale(
                      scale: 1 + .5 * t,
                      child: Center(child: glyph),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _PinPainter extends CustomPainter {
  const _PinPainter({
    required this.radius,
    required this.lift,
    required this.square,
    required this.fill,
    required this.edge,
    required this.shadow,
  });

  final double radius;
  final double lift;
  final bool square;
  final Color fill;
  final Color edge;
  final Color shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final ground = size.center(Offset.zero);
    final center = ground.translate(0, -lift);
    // A flat, offset shadow reads as cut paper and costs nothing to draw.
    final shade = Paint()..color = shadow.withValues(alpha: .3);
    if (lift > 1) {
      canvas.drawOval(
        Rect.fromCenter(center: ground.translate(0, 1), width: 16, height: 6),
        shade,
      );
    }
    final body = _shape(center, ground, radius);
    canvas.drawPath(body.shift(const Offset(0, 1.6)), shade);
    canvas.drawPath(body, Paint()..color = edge);
    canvas.drawPath(
      _shape(center, ground.translate(0, -3.4), radius - 2.2),
      Paint()..color = fill,
    );
  }

  Path _shape(Offset center, Offset tip, double radius) {
    final head = square
        ? (Path()..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromCircle(center: center, radius: radius * .96),
              Radius.circular(radius * .58),
            ),
          ))
        : (Path()..addOval(Rect.fromCircle(center: center, radius: radius)));
    final reach = tip.dy - center.dy;
    if (reach <= radius) return head;

    // The point leaves the head along its tangents, like a drop.
    final angle = math.acos(radius / reach) * (square ? .72 : 1);
    final side = Offset(math.sin(angle), math.cos(angle)) * radius;
    final point = Path()
      ..moveTo(center.dx - side.dx, center.dy + side.dy)
      ..lineTo(tip.dx - 1.6, tip.dy - 1.4)
      ..quadraticBezierTo(tip.dx, tip.dy + .6, tip.dx + 1.6, tip.dy - 1.4)
      ..lineTo(center.dx + side.dx, center.dy + side.dy)
      ..close();
    return Path.combine(PathOperation.union, head, point);
  }

  @override
  bool shouldRepaint(_PinPainter old) =>
      old.radius != radius ||
      old.lift != lift ||
      old.square != square ||
      old.fill != fill ||
      old.edge != edge ||
      old.shadow != shadow;
}

/// Several places too close to tell apart. The ring shows what they are, in
/// the same pigments as the filters above the map.
class CampusClusterPin extends StatelessWidget {
  const CampusClusterPin({super.key, required this.kinds});

  /// How many of each kind, in a stable order.
  final Map<CampusKind, int> kinds;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final count = kinds.values.fold(0, (sum, value) => sum + value);
    final size = count < 5
        ? 34.0
        : count < 10
        ? 37.0
        : count < 20
        ? 41.0
        : 45.0;
    return Center(
      child: OverflowBox(
        maxWidth: size,
        maxHeight: size,
        child: CustomPaint(
          size: Size.square(size),
          painter: _ClusterPainter(
            shares: [
              for (final entry in kinds.entries)
                (color: c.paint(entry.key.hue).solid, count: entry.value),
            ],
            paper: c.raised,
            shadow: c.shadow,
          ),
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: Text(
                '$count',
                textScaler: TextScaler.noScaling,
                style: RidgeType.figure(count < 100 ? 15 : 12, color: c.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClusterPainter extends CustomPainter {
  const _ClusterPainter({
    required this.shares,
    required this.paper,
    required this.shadow,
  });

  static const _ring = 3.6;

  final List<({Color color, int count})> shares;
  final Color paper;
  final Color shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    canvas.drawCircle(
      center.translate(0, 1.6),
      radius,
      Paint()..color = shadow.withValues(alpha: .3),
    );
    canvas.drawCircle(center, radius, Paint()..color = paper);
    final arc = Rect.fromCircle(center: center, radius: radius - _ring / 2 - 1);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _ring;
    final total = shares.fold(0, (sum, share) => sum + share.count);
    final gap = shares.length > 1 ? 2.4 / arc.width * 2 : 0.0;
    var start = -math.pi / 2;
    for (final share in shares) {
      final sweep = share.count / total * math.pi * 2;
      canvas.drawArc(
        arc,
        start + gap / 2,
        math.max(.08, sweep - gap),
        false,
        stroke..color = share.color,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_ClusterPainter old) =>
      old.paper != paper || old.shadow != shadow || old.shares != shares;
}

/// Grows a pin out of the cluster it came from, or shrinks it into the one it
/// joins. Plays only when the grouping has just changed: a pin that scrolls
/// back into view is simply there.
class PinTravel extends StatefulWidget {
  const PinTravel({
    super.key,
    required this.from,
    required this.to,
    required this.leaving,
    required this.since,
    required this.child,
  });

  /// Offsets from the pin's own point, in pixels.
  final Offset from;
  final Offset to;
  final bool leaving;

  /// Frame time at which the grouping changed.
  final Duration since;
  final Widget child;

  @override
  State<PinTravel> createState() => _PinTravelState();
}

class _PinTravelState extends State<PinTravel>
    with SingleTickerProviderStateMixin {
  late final AnimationController motion = AnimationController(
    vsync: this,
    duration: widget.leaving ? RidgeMotion.exit : RidgeMotion.emphasized,
    value: _fresh ? 0 : 1,
  );
  late final Animation<double> travel = CurvedAnimation(
    parent: motion,
    curve: RidgeMotion.enter,
  );
  late final Animation<double> scale = widget.leaving
      ? Tween<double>(
          begin: 1,
          end: 0,
        ).animate(CurvedAnimation(parent: motion, curve: Curves.easeInCubic))
      : Tween<double>(
          begin: .3,
          end: 1,
        ).animate(CurvedAnimation(parent: motion, curve: RidgeMotion.settle));

  bool get _fresh =>
      SchedulerBinding.instance.currentFrameTimeStamp - widget.since <
      const Duration(milliseconds: 60);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      motion.value = 1;
    } else if (motion.value < 1 && !motion.isAnimating) {
      motion.forward();
    }
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: motion,
    child: widget.child,
    builder: (context, child) => motion.isCompleted && !widget.leaving
        ? child!
        : Transform.translate(
            offset: Offset.lerp(widget.from, widget.to, travel.value)!,
            child: Transform.scale(
              scale: math.max(0, scale.value),
              child: child,
            ),
          ),
  );
}
