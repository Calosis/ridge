import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/ridge_theme.dart';
import 'ridge_motion.dart';

/// Something that stands in for content that is still loading. In a page's
/// list it gives way smoothly to what comes in its place.
abstract interface class RidgeStandIn implements Widget {}

/// Makes any widget a [RidgeStandIn], such as placeholders inside a column.
class RidgeWaiting extends StatelessWidget implements RidgeStandIn {
  const RidgeWaiting({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Content that arrives later, or changes into something else.
///
/// Whenever [stamp] changes, what was here fades out under what is here now,
/// and everything below moves along instead of jumping. A stamp of null means
/// still loading. With the same stamp the child changes as it is, so take what
/// makes it look different, such as the ids of the rows.
///
/// The first child just stands there; the page around it has its own entrance.
/// What was here is only a picture of it by then, so keys, pictures and
/// controllers are never there twice.
class RidgeArrival extends StatefulWidget {
  const RidgeArrival({
    super.key,
    required this.stamp,
    this.resize = true,
    required this.child,
  });

  final Object? stamp;

  /// Whether the height moves too. Not where the rest of the page comes in
  /// together with this, because then nothing below has to be moved.
  final bool resize;
  final Widget child;

  @override
  State<RidgeArrival> createState() => _RidgeArrivalState();
}

class _RidgeArrivalState extends State<RidgeArrival>
    with SingleTickerProviderStateMixin {
  late final progress = AnimationController(vsync: this, value: 1);

  @override
  void didUpdateWidget(covariant RidgeArrival old) {
    super.didUpdateWidget(old);
    if (old.stamp == widget.stamp) return;

    // Nobody sees a tab in the background.
    final hidden = !TickerMode.valuesOf(context).enabled;
    if (hidden || (RidgeMotionScope.of(context)?.immediate ?? false)) {
      progress.value = 1;
      return;
    }

    final box = context.findRenderObject();
    if (box is! _RenderArrival) return;
    final still = context.reduceMotion;
    box.replace(
      pixelRatio: MediaQuery.devicePixelRatioOf(context),
      resize: widget.resize && !still,
      rise: old.stamp == null && !still ? 8 : 0,
    );
    progress
      ..duration = still ? RidgeMotion.quick : RidgeMotion.emphasized
      ..forward(from: 0);
  }

  @override
  void dispose() {
    progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _Arrival(progress: progress, child: widget.child);
}

/// Fades a sliver in when it is first there, together with the surface that its
/// rows lie on. `RidgeSliverGroup` does this by itself.
class SliverArrival extends StatefulWidget {
  const SliverArrival({super.key, required this.sliver});

  final Widget sliver;

  @override
  State<SliverArrival> createState() => _SliverArrivalState();
}

class _SliverArrivalState extends State<SliverArrival>
    with SingleTickerProviderStateMixin {
  late final progress = AnimationController(
    vsync: this,
    duration: RidgeMotion.standard,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (RidgeMotionScope.of(context)?.immediate ?? false) {
      progress.value = 1;
    } else if (progress.isDismissed) {
      progress.forward();
    }
  }

  @override
  void dispose() {
    progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SliverFadeTransition(opacity: progress, sliver: widget.sliver);
}

class _Arrival extends SingleChildRenderObjectWidget {
  const _Arrival({required this.progress, required super.child});

  final Animation<double> progress;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderArrival(progress);
}

class _RenderArrival extends RenderProxyBox {
  _RenderArrival(this.progress);

  /// Shadows reach this far out of a card.
  static const _spill = 20.0;

  /// More than this is never on the screen at once.
  static const _tallest = 1400.0;

  static const _in = Interval(0, .6, curve: Curves.easeOut);
  static const _out = Interval(.25, .85, curve: Curves.easeInOut);

  /// Where the rest of the page comes in with it. The picture may lie on top of
  /// that, because the first sliver of a page is painted last.
  static const _outSoon = Interval(0, .5, curve: Curves.easeInOut);

  final Animation<double> progress;

  ui.Image? _before;
  Rect _beforeRect = Rect.zero;
  double? _beforeHeight;
  double _rise = 0;
  Size _shown = Size.zero;

  /// So that there is a layer to take a picture of.
  @override
  bool get isRepaintBoundary => true;

  /// Keeps what is on the screen now, just before the child changes.
  void replace({
    required double pixelRatio,
    required bool resize,
    required double rise,
  }) {
    _forget();
    final shown = layer;
    if (shown is OffsetLayer && !_shown.isEmpty) {
      _beforeRect = (Offset.zero & _shown).inflate(_spill);
      _beforeRect = Rect.fromLTWH(
        _beforeRect.left,
        _beforeRect.top,
        _beforeRect.width,
        math.min(_beforeRect.height, _tallest),
      );
      _before = shown.toImageSync(_beforeRect, pixelRatio: pixelRatio);
    }
    _beforeHeight = resize ? _shown.height : null;
    _rise = rise;
  }

  void _forget() {
    _before?.dispose();
    _before = null;
    _beforeHeight = null;
  }

  void _tick() {
    final moves = _beforeHeight != null;
    if (progress.value >= 1) _forget();
    if (moves) markNeedsLayout();
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    progress.addListener(_tick);
  }

  @override
  void detach() {
    progress.removeListener(_tick);
    super.detach();
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }

  @override
  void performLayout() {
    super.performLayout();
    if (_beforeHeight case final from?) {
      final t = RidgeMotion.curve.transform(progress.value);
      size = constraints.constrain(
        Size(size.width, ui.lerpDouble(from, size.height, t)!),
      );
    }
    _shown = size;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (progress.value >= 1) return super.paint(context, offset);

    if (_beforeHeight == null) return _paintBoth(context, offset);
    context.pushClipRect(
      true,
      offset,
      (Offset.zero & size).inflate(_spill),
      _paintBoth,
    );
  }

  void _paintBoth(PaintingContext context, Offset offset) {
    final out = _beforeHeight == null ? _outSoon : _out;
    final left = 1 - out.transform(progress.value);
    if (_before case final before? when left > 0) {
      context.canvas.drawImageRect(
        before,
        Offset.zero & Size(before.width.toDouble(), before.height.toDouble()),
        _beforeRect.shift(offset),
        Paint()
          ..filterQuality = FilterQuality.low
          ..color = Color.fromRGBO(0, 0, 0, left), // design: only its strength
      );
    }
    final seen = _in.transform(progress.value);
    context.pushOpacity(
      offset + Offset(0, _rise * (1 - seen)),
      (255 * seen).round(),
      super.paint,
    );
  }
}
