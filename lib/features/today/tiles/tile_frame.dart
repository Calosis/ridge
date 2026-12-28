import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';

/// The one frame of every tile on Today: a quiet label, under it what it says.
/// Colour is for the content, and only where it means something. The whole tile
/// opens its page.
///
/// One rhythm for all of them: [inside] around the words, [between] two tiles,
/// [apart] from one group to the next. The label, the answer and what adds to
/// it are three steps, with [under] and [beside] between them. What doesn't fit
/// into that is on the page behind the tile.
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

  /// From the edge of a card to its words.
  static const inside = 20.0;

  /// Between two cards of a group, and from one group to the next.
  static const between = RidgeSpace.l, apart = RidgeSpace.xxl;

  /// From the label to the answer, from there to a line that goes with it, and
  /// to something else that the tile says as well.
  static const under = 10.0, beside = RidgeSpace.xs, below = RidgeSpace.l;

  /// The words begin a little lower than their line.
  static const padding = EdgeInsets.fromLTRB(inside, 17, inside, inside);

  @override
  Widget build(BuildContext context) => TileTouch(
    child: RidgeCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      semanticLabel: '$name. $spoken',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (above case final above?) TilePicture(child: above),
          Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                TileLabel(name, opens: true),
                const SizedBox(height: under),
                child,
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Tells the [TilePicture] in it that a finger is on the tile.
class TileTouch extends StatefulWidget {
  const TileTouch({super.key, required this.child});

  final Widget child;

  @override
  State<TileTouch> createState() => _TileTouchState();
}

class _TileTouchState extends State<TileTouch> {
  final _touched = ValueNotifier(false);
  Offset _from = Offset.zero;

  @override
  void dispose() {
    _touched.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) {
      _from = event.position;
      _touched.value = true;
    },
    onPointerMove: (event) {
      // The page is scrolled, and the tile not touched.
      if ((event.position - _from).distance > kTouchSlop) {
        _touched.value = false;
      }
    },
    onPointerUp: (_) => _touched.value = false,
    onPointerCancel: (_) => _touched.value = false,
    child: _Touch(notifier: _touched, child: widget.child),
  );
}

class _Touch extends InheritedNotifier<ValueNotifier<bool>> {
  const _Touch({required super.notifier, required super.child});
}

/// The painted part of a tile. While a finger is on the tile it comes a little
/// closer, as if one leaned towards a window.
class TilePicture extends StatelessWidget {
  const TilePicture({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final near =
        (context
                .dependOnInheritedWidgetOfExactType<_Touch>()
                ?.notifier
                ?.value ??
            false) &&
        !context.reduceMotion;
    return ClipRect(
      child: AnimatedScale(
        scale: near ? 1.045 : 1,
        duration: near ? RidgeMotion.quick : RidgeMotion.emphasized,
        curve: near ? Curves.easeOut : RidgeMotion.curve,
        child: child,
      ),
    );
  }
}

/// A scene that was painted for a small phone, as large as the tile is wide. It
/// keeps its proportions, so a wider tile shows it from closer by.
class TileScene extends StatelessWidget {
  const TileScene({super.key, required this.height, required this.child});

  /// Of the scene itself.
  final double height;
  final Widget child;

  /// The width that the scenes were painted for, and how far they grow.
  static const _width = 280.0, _most = 1.5;

  static double _scale(double width) => (width / _width).clamp(1, _most);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = _scale(box.maxWidth);
      return SizedBox(
        height: height * scale,
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: box.maxWidth / scale,
            height: height,
            child: child,
          ),
        ),
      );
    },
  );
}

/// A tile that says one thing, with a small picture in front of it. [half] as
/// wide as the others, or with large text, the picture stands over the words.
class SmallTile extends StatelessWidget {
  const SmallTile({
    super.key,
    required this.name,
    required this.spoken,
    required this.picture,
    required this.onTap,
    required this.child,
    this.half = false,
  });

  final String name;

  /// The whole tile for a screen reader, without [name].
  final String spoken;
  final Widget picture;
  final VoidCallback onTap;
  final bool half;
  final Widget child;

  /// How large a `RidgeGlyph` is as the [picture].
  static const glyph = 48.0;

  @override
  Widget build(BuildContext context) {
    final stacked = half || MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TileLabel(name),
        const SizedBox(height: TileFrame.beside),
        child,
      ],
    );
    return RidgeCard(
      padding: const EdgeInsets.all(TileFrame.inside),
      onTap: onTap,
      semanticLabel: '$name. $spoken',
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [picture, const TileArrow()],
                ),
                const SizedBox(height: RidgeSpace.m),
                words,
              ],
            )
          : Row(
              children: [
                picture,
                const SizedBox(width: RidgeSpace.l),
                Expanded(child: words),
                const SizedBox(width: RidgeSpace.s),
                const TileArrow(),
              ],
            ),
    );
  }
}

/// Leads on to a page, at the end of a line.
class TileArrow extends StatelessWidget {
  const TileArrow({super.key});

  @override
  Widget build(BuildContext context) =>
      Icon(PhosphorIconsRegular.caretRight, size: 15, color: context.rc.ink3);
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
      if (opens) ...[const SizedBox(width: RidgeSpace.s), const TileArrow()],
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
  const TileWords(
    this.title, {
    super.key,
    this.detail,
    this.leads = false,
    this.strong = false,
  });

  final String title;
  final String? detail;

  /// The answer of a painted tile, large enough to be read in passing.
  final bool leads;

  /// Whether [detail] is part of the answer.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: large ? 5 : 2,
          overflow: TextOverflow.ellipsis,
          style: leads ? context.type.heading : context.type.lead,
        ),
        if (detail case final detail? when detail.isNotEmpty) ...[
          const SizedBox(height: TileFrame.beside),
          Text(
            detail,
            maxLines: large ? 5 : 3,
            overflow: TextOverflow.ellipsis,
            style: context.type.meta.copyWith(
              color: strong ? context.rc.ink : null,
            ),
          ),
        ],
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
    required this.picture,
    required this.onTap,
    this.half = false,
  });

  final String name;
  final String figure;
  final String detail;
  final Widget picture;
  final VoidCallback onTap;
  final bool half;

  static final _unit = RegExp(' (hr|min)');

  @override
  Widget build(BuildContext context) => SmallTile(
    name: name,
    spoken: '$figure $detail',
    picture: picture,
    onTap: onTap,
    half: half,
    child: Wrap(
      spacing: RidgeSpace.s,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        // "22 hr 40 min" breaks between the two, if it has to.
        Text(
          figure.replaceAllMapped(_unit, (unit) => '\u00A0${unit[1]}'),
          style: context.type.figure(24),
        ),
        Text(detail, style: context.type.meta),
      ],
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
