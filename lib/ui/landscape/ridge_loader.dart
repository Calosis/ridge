import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import 'ridge_line.dart';

class RidgeLoader extends StatefulWidget {
  const RidgeLoader({
    super.key,
    this.width = 100,
    this.height = 32,
    this.color,
  });

  final double width;
  final double height;
  final Color? color;

  @override
  State<RidgeLoader> createState() => _RidgeLoaderState();
}

class _RidgeLoaderState extends State<RidgeLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  ScrollPosition? _scroll;
  bool _compact = false;

  bool _awayFromTop(ScrollPosition position) =>
      position.hasPixels &&
      position.hasContentDimensions &&
      position.pixels - position.minScrollExtent >= 18;

  void _compactWhenScrolled() {
    final scroll = _scroll;
    if (scroll != null && !_compact && _awayFromTop(scroll)) {
      scroll.removeListener(_compactWhenScrolled);
      setState(() => _compact = true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      controller.stop();
    } else if (!controller.isAnimating) {
      controller.repeat();
    }
    final scroll = widget.width > 48
        ? Scrollable.maybeOf(context, axis: Axis.vertical)?.position
        : null;
    if (!identical(_scroll, scroll)) {
      _scroll?.removeListener(_compactWhenScrolled);
      _scroll = scroll;
      _compact = scroll != null && _awayFromTop(scroll);
      if (!_compact) scroll?.addListener(_compactWhenScrolled);
    }
  }

  @override
  void dispose() {
    _scroll?.removeListener(_compactWhenScrolled);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = context.reduceMotion;
    final line = AnimatedBuilder(
      animation: controller,
      builder: (_, _) {
        final t = controller.value;
        final end = Curves.easeOutCubic.transform((t / .55).clamp(0.0, 1.0));
        final start = Curves.easeInOut.transform(
          ((t - .55) / .45).clamp(0.0, 1.0),
        );
        return RidgeLine(
          color: widget.color ?? context.rc.primary,
          progress: reduced ? 1 : end,
          start: reduced ? 0 : start,
        );
      },
    );
    return Semantics(
      label: 'Loading',
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: _scroll == null
            ? line
            : AnimatedScale(
                scale: _compact ? .45 : 1,
                duration: reduced ? Duration.zero : RidgeMotion.emphasized,
                curve: RidgeMotion.curve,
                child: line,
              ),
      ),
    );
  }
}
