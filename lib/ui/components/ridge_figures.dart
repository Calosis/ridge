import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';

/// A number that counts to its value when it first appears or changes.
class RidgeCount extends StatelessWidget {
  const RidgeCount(
    this.value, {
    super.key,
    this.size = 28,
    this.color,
    this.suffix = '',
    this.decimals = 0,
  });

  final num value;
  final double size;
  final Color? color;
  final String suffix;
  final int decimals;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value.toDouble()),
    duration: context.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 700),
    curve: RidgeMotion.enter,
    builder: (context, t, _) => Text(
      '${t.toStringAsFixed(decimals)}$suffix',
      semanticsLabel: '${value.toStringAsFixed(decimals)}$suffix',
      style: RidgeType.figure(size, color: color ?? context.rc.ink),
    ),
  );
}

/// A mark or proportion as a ring. Draws itself once.
class RidgeRing extends StatelessWidget {
  const RidgeRing({
    super.key,
    required this.progress,
    this.size = 56,
    this.stroke = 6,
    this.color,
    this.track,
    this.child,
  });

  /// 0 to 1.
  final double progress;
  final double size;
  final double stroke;
  final Color? color;
  final Color? track;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: progress.clamp(0, 1).toDouble()),
      duration: context.reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 900),
      curve: RidgeMotion.enter,
      builder: (context, t, child) => CustomPaint(
        painter: _RingPainter(
          t,
          stroke,
          color ?? context.rc.link,
          track ?? (context.isNight ? context.rc.line : context.rc.sunk),
        ),
        child: child,
      ),
      child: Center(child: child),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.progress, this.stroke, this.color, this.track);

  final double progress;
  final double stroke;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(rect, paint..color = track);
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress,
        false,
        paint..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.track != track ||
      old.stroke != stroke;
}

/// A proportion as a bar.
class RidgeBar extends StatelessWidget {
  const RidgeBar({
    super.key,
    required this.progress,
    this.height = 6,
    this.color,
  });

  final double progress;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height),
    child: ColoredBox(
      color: context.isNight ? context.rc.line : context.rc.sunk,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: progress.clamp(0, 1).toDouble()),
          duration: context.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 700),
          curve: RidgeMotion.enter,
          builder: (context, t, _) => FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: t,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color ?? context.rc.link,
                borderRadius: BorderRadius.circular(height),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Marks what is happening now. Breathes every few seconds while on screen.
class RidgeNowDot extends StatefulWidget {
  const RidgeNowDot({super.key});

  @override
  State<RidgeNowDot> createState() => _RidgeNowDotState();
}

class _RidgeNowDotState extends State<RidgeNowDot>
    with SingleTickerProviderStateMixin {
  late final ring = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  Timer? timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    timer?.cancel();
    // A timer between finite pulses keeps the page idle most of the time.
    if (!context.reduceMotion && TickerMode.valuesOf(context).enabled) {
      timer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (mounted) ring.forward(from: 0);
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: const Size.square(9),
      painter: _NowPainter(ring, context.rc.sun),
    ),
  );
}

class _NowPainter extends CustomPainter {
  _NowPainter(this.ring, this.color) : super(repaint: ring);

  final Animation<double> ring;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    if (ring.isAnimating) {
      final t = Curves.easeOut.transform(ring.value);
      canvas.drawCircle(
        center,
        radius * (1 + t * 1.5),
        Paint()..color = color.withValues(alpha: .45 * (1 - t)),
      );
    }
    canvas.drawCircle(center, radius, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _NowPainter old) => old.color != color;
}
