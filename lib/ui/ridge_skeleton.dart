import 'package:material_ui/material_ui.dart';

import '../theme/ridge_theme.dart';

/// Content-shaped placeholders share a single moving sheen per loading region.
class RidgeSkeleton extends StatefulWidget {
  const RidgeSkeleton({super.key, required this.child});

  final Widget child;

  @override
  State<RidgeSkeleton> createState() => _RidgeSkeletonState();
}

class _RidgeSkeletonState extends State<RidgeSkeleton>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion || !TickerMode.valuesOf(context).enabled) {
      controller.stop();
    } else {
      controller.repeat();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading content',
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
                    colors: [
                      context.rc.sunk,
                      context.rc.surface,
                      context.rc.sunk,
                    ],
                    stops: const [.15, .5, .85],
                  ).createShader(rect),
                  child: child,
                ),
              ),
      ),
    ),
  );
}

class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({
    super.key,
    this.width,
    this.height = 12,
    this.radius = 6,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: context.rc.sunk,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// Shared card loading state for Today and connected student services.
class RidgeLoadingCards extends StatelessWidget {
  const RidgeLoadingCards({super.key, this.count = 1});

  final int count;

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      children: [
        for (var i = 0; i < count; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: context.rc.surface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FractionallySizedBox(
                  widthFactor: .35,
                  child: SkeletonBlock(height: 10),
                ),
                SizedBox(height: 18),
                FractionallySizedBox(
                  widthFactor: .8,
                  child: SkeletonBlock(height: 20),
                ),
                SizedBox(height: 10),
                FractionallySizedBox(widthFactor: .6, child: SkeletonBlock()),
                SizedBox(height: 22),
                FractionallySizedBox(
                  widthFactor: .3,
                  child: SkeletonBlock(height: 28),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
