import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps a side column in view while the taller column next to it scrolls. A
/// column taller than the screen scrolls until its end shows, then stays.
///
/// For the shorter child of a [Row] that scrolls with [controller].
class BesideScroll extends SingleChildRenderObjectWidget {
  const BesideScroll({
    super.key,
    required this.controller,
    required this.start,
    required this.room,
    required super.child,
  });

  final ScrollController controller;

  /// The scroll offset at which the row reaches the pinned header.
  final double start;

  /// Height between the pinned header and whatever covers the bottom.
  final double room;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBesideScroll(controller, start, room);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) => (renderObject as _RenderBesideScroll).update(controller, start, room);
}

class _RenderBesideScroll extends RenderProxyBox {
  _RenderBesideScroll(this.controller, this.start, this.room);

  ScrollController controller;
  double start;
  double room;

  void update(ScrollController controller, double start, double room) {
    if (controller != this.controller) {
      if (attached) {
        this.controller.removeListener(_moved);
        controller.addListener(_moved);
      }
      this.controller = controller;
    }
    if (start == this.start && room == this.room) return;

    this.start = start;
    this.room = room;
    markNeedsPaint();
  }

  void _moved() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    controller.addListener(_moved);
  }

  @override
  void detach() {
    controller.removeListener(_moved);
    super.detach();
  }

  Offset get _shift {
    final row = parent;
    if (row is! RenderBox || !row.hasSize || controller.positions.length != 1) {
      return Offset.zero;
    }
    final past = controller.offset - start - math.max(0, size.height - room);
    return Offset(0, past.clamp(0, math.max(0, row.size.height - size.height)));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      super.paint(context, offset + _shift);

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.translateByDouble(0, _shift.dy, 0, 1);
  }

  // It is painted outside its own place in the row.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintOffset(
        offset: _shift,
        position: position,
        hitTest: (result, position) =>
            super.hitTest(result, position: position),
      );
}
