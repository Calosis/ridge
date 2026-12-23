import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';

/// The one frame of every tile on Today: a quiet label, under it what it says.
/// Colour is for the content, and only where it means something. The whole tile
/// opens its page.
class TileFrame extends StatelessWidget {
  const TileFrame({
    super.key,
    required this.name,
    required this.spoken,
    required this.onTap,
    required this.child,
    this.above,
  });

  final String name;

  /// The whole tile for a screen reader, without [name].
  final String spoken;
  final VoidCallback onTap;

  /// A picture from edge to edge, over the words.
  final Widget? above;
  final Widget child;

  static const padding = EdgeInsets.fromLTRB(16, 13, 16, 16);

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    onTap: onTap,
    semanticLabel: '$name. $spoken',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ?above,
        Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TileLabel(name, opens: true),
              const SizedBox(height: 6),
              child,
            ],
          ),
        ),
      ],
    ),
  );
}

/// The first line of every tile: what it is about.
class TileLabel extends StatelessWidget {
  const TileLabel(
    this.text, {
    super.key,
    this.color,
    this.aside,
    this.opens = false,
  });

  final String text;
  final Color? color;
  final Widget? aside;

  /// Whether all of the tile leads to a page.
  final bool opens;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: !opens,
          child: Text(
            text,
            style: context.type.label.copyWith(color: color ?? context.rc.ink2),
          ),
        ),
      ),
      ?aside,
      if (opens) ...[
        const SizedBox(width: 6),
        Icon(PhosphorIconsRegular.caretRight, size: 15, color: context.rc.ink3),
      ],
    ],
  );
}

/// Something to do, on paper like the tiles and as wide as they are.
class TileButton extends StatelessWidget {
  const TileButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    semanticLabel: label,
    onTap: onTap,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 19, color: context.rc.ink),
        const SizedBox(width: 10),
        Flexible(child: Text(label, style: context.type.lead)),
      ],
    ),
  );
}

/// The line that says it, and one quieter line under that.
class TileWords extends StatelessWidget {
  const TileWords(this.title, {super.key, this.detail});

  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: large ? 4 : 2,
          overflow: TextOverflow.ellipsis,
          style: context.type.lead,
        ),
        if (detail case final detail? when detail.isNotEmpty)
          Text(
            detail,
            maxLines: large ? 4 : 3,
            overflow: TextOverflow.ellipsis,
            style: context.type.meta,
          ),
      ],
    );
  }
}

/// A tile that is one figure: "3 unread".
class FigureTile extends StatelessWidget {
  const FigureTile({
    super.key,
    required this.name,
    required this.figure,
    required this.detail,
    required this.onTap,
  });

  final String name;
  final String figure;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TileFrame(
    name: name,
    spoken: '$figure $detail',
    onTap: onTap,
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(text: figure, style: context.type.figure(24)),
          TextSpan(text: '  $detail', style: context.type.meta),
        ],
      ),
    ),
  );
}

/// Lets a picture draw itself once, when it first comes into view. [builder]
/// gets a value from 0 to 1. Without motion it is there at once.
class TileDrawing extends StatefulWidget {
  const TileDrawing({
    super.key,
    required this.builder,
    this.duration = const Duration(milliseconds: 900),
    this.curve = Curves.easeInOutCubic,
  });

  final Widget Function(BuildContext context, double drawn) builder;
  final Duration duration;
  final Curve curve;

  @override
  State<TileDrawing> createState() => _TileDrawingState();
}

class _TileDrawingState extends State<TileDrawing>
    with SingleTickerProviderStateMixin {
  late final _drawn = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final _eased = CurvedAnimation(parent: _drawn, curve: widget.curve);
  ScrollPosition? _page;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_drawn.value > 0) return;
    if (context.reduceMotion) {
      _drawn.value = 1;
      return;
    }
    _page?.removeListener(_look);
    _page = Scrollable.maybeOf(context)?.position;
    _page?.addListener(_look);
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  void _look() {
    if (!mounted || _drawn.isAnimating || _drawn.value > 0) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;

    final top = box.localToGlobal(Offset.zero).dy;
    if (top > MediaQuery.sizeOf(context).height - 40) return;
    _page?.removeListener(_look);
    _page = null;
    _drawn.forward();
  }

  @override
  void dispose() {
    _page?.removeListener(_look);
    _eased.dispose();
    _drawn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _eased,
      builder: (context, _) => widget.builder(context, _eased.value),
    ),
  );
}
