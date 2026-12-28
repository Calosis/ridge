import 'package:material_ui/material_ui.dart';

import '../theme/ridge_theme.dart';
import 'ridge_arrival.dart';

/// Content-shaped placeholders share a single moving sheen per loading region.
///
/// The sheen is light passing over the blocks. It never repaints them, so
/// cards and blocks inside the region keep their own colours.
class RidgeSkeleton extends StatefulWidget implements RidgeStandIn {
  const RidgeSkeleton({super.key, required this.child});

  final Widget child;

  @override
  State<RidgeSkeleton> createState() => _RidgeSkeletonState();
}

class _RidgeSkeletonState extends State<RidgeSkeleton>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion || !TickerMode.valuesOf(context).enabled) {
      controller.stop();
    } else if (!controller.isAnimating) {
      controller.repeat();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final light = Colors.white.withValues(alpha: context.isNight ? .06 : .55);
    final clear = Colors.white.withValues(alpha: 0);
    return Semantics(
      label: 'Loading',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: context.reduceMotion
              ? widget.child
              : AnimatedBuilder(
                  animation: controller,
                  child: widget.child,
                  builder: (context, child) => ShaderMask(
                    blendMode: BlendMode.srcATop,
                    shaderCallback: (rect) => LinearGradient(
                      begin: Alignment(-3 + controller.value * 6, -.3),
                      end: Alignment(-1 + controller.value * 6, .3),
                      colors: [clear, light, clear],
                      stops: const [.1, .5, .9],
                    ).createShader(rect),
                    child: child,
                  ),
                ),
        ),
      ),
    );
  }
}

/// One line of text, one glyph or one figure that has not arrived yet.
class SkeletonBlock extends StatelessWidget implements RidgeStandIn {
  const SkeletonBlock({
    super.key,
    this.width,
    this.height = 12,
    this.radius = RidgeRadius.tag,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: context.rc.neutralFill,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// Shared card loading state for Today and connected student services.
class RidgeLoadingCards extends StatelessWidget implements RidgeStandIn {
  const RidgeLoadingCards({super.key, this.count = 1});

  final int count;

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < count; i++)
          Container(
            margin: const EdgeInsets.only(bottom: RidgeSpace.m),
            padding: const EdgeInsets.all(RidgeSpace.l),
            decoration: ShapeDecoration(
              color: context.rc.surface,
              shape: ridgeShape(
                RidgeRadius.card,
                side: BorderSide(color: context.rc.line.withValues(alpha: .6)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Uneven widths, like the lines they stand in for.
                for (final (width, height, gap) in [
                  (const [.62, .74, .52][i % 3], 16.0, 10.0),
                  (const [.86, .58, .8][i % 3], 12.0, 18.0),
                  (.28, 12.0, 0.0),
                ]) ...[
                  FractionallySizedBox(
                    widthFactor: width,
                    child: SkeletonBlock(height: height),
                  ),
                  SizedBox(height: gap),
                ],
              ],
            ),
          ),
      ],
    ),
  );
}
