import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transition_lab/transition_lab.dart';

import 'ridge_motion.dart';

/// Opens a page out of the [ZoomSource] that was touched.
///
/// Two whole pages are too much to draw again for each frame of the way. So
/// both are photographed once, the page that opens and the one behind it, and
/// only their pictures move. Behind an open page nothing is drawn at all.
class RidgeZoomRoute<T> extends ZoomPageRoute<T> {
  RidgeZoomRoute({
    required super.tag,
    required super.builder,
    this.pulls = true,
    super.duration = const Duration(milliseconds: 420),
    super.reverseDuration = const Duration(milliseconds: 350),
  });

  /// Whether pulling the page down closes it.
  final bool pulls;

  /// The page itself is a picture for as long as this allows it.
  final _page = SnapshotController(allowSnapshotting: true);

  /// The page behind this one, while either of them is on its way.
  final _behind = ValueNotifier<ui.Image?>(null);
  ModalRoute<Object?>? _previous;

  /// Where a finger went down, and whether the page is being pulled away from
  /// what is behind it.
  Offset? _down;
  bool _pulled = false;
  bool _atTop = true;
  Timer? _settled;

  /// Where the way itself is. The route's own [animation] also says completed
  /// for one frame before it starts, while heroes are measured.
  AnimationStatus? get _status => controller?.status;

  @override
  bool get popGestureEnabled => pulls && super.popGestureEnabled;

  @override
  Simulation createSimulation({required bool forward}) => _Unhurried(
    from: controller!.value,
    to: forward ? 1 : 0,
    duration: forward ? transitionDuration : reverseTransitionDuration,
  );

  @override
  void install() {
    super.install();
    // After the listener of the superclass, which uncovers what is behind a
    // moving page.
    controller!.addStatusListener(_moved);
  }

  @override
  void didChangePrevious(Route<dynamic>? previousRoute) {
    super.didChangePrevious(previousRoute);
    _previous = previousRoute is ModalRoute ? previousRoute : null;
    if (_status != AnimationStatus.forward) return;
    _photographBehind();
    // In its first frame a page is only measured, and its picture of what is
    // behind it is not on the screen yet.
    SchedulerBinding.instance.addPostFrameCallback((_) => _cover());
  }

  void _moved(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _page.allowSnapshotting = false;
      _forgetBehind();
      _cover();
    } else if (status == AnimationStatus.reverse) {
      _page.allowSnapshotting = true;
      // What is behind may look different by now: another theme, or another
      // student. So it is drawn once more, and that is what stays.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (_status != AnimationStatus.reverse) return;
        _photographBehind();
        _cover();
      });
    }
  }

  void _photographBehind() {
    final context = _previous?.subtreeContext;
    final page = context?.findRenderObject();
    if (context == null || page is! RenderRepaintBoundary || !page.attached) {
      return;
    }
    // The boundary's own way to a picture wants a page that is up to date. The
    // last frame is just what is needed here.
    // ignore: invalid_use_of_protected_member
    final layer = page.layer;
    if (layer is! OffsetLayer || !layer.supportsRasterization()) return;

    _behind.value?.dispose();
    _behind.value = layer.toImageSync(
      Offset.zero & page.size,
      pixelRatio: View.of(context).devicePixelRatio,
    );
  }

  void _forgetBehind() {
    _behind.value?.dispose();
    _behind.value = null;
  }

  /// Nothing behind this page has to be drawn: it is hidden, or a picture.
  void _cover() {
    if (_pulled || overlayEntries.isEmpty) return;
    if (_behind.value != null || _status == AnimationStatus.completed) {
      overlayEntries.first.opaque = true;
    }
  }

  /// The page is about to give way to a finger, a little before it does.
  void _touchMoved(PointerMoveEvent event) {
    final down = _down;
    if (_pulled || down == null || !_atTop || !popGestureEnabled) return;

    final moved = event.position - down;
    if (moved.dy < 3 || moved.dy < moved.dx.abs()) return;
    _pulled = true;
    _settled?.cancel();
    if (overlayEntries.isNotEmpty) overlayEntries.first.opaque = false;
  }

  void _touchEnded(PointerEvent event) {
    _down = null;
    if (!_pulled) return;
    _pulled = false;
    // Unless it closes, the page needs a moment to be back in its place.
    _settled?.cancel();
    _settled = Timer(const Duration(milliseconds: 400), _cover);
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Listener(
    onPointerDown: (event) => _down = event.position,
    onPointerMove: _touchMoved,
    onPointerUp: _touchEnded,
    onPointerCancel: _touchEnded,
    child: NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.vertical) {
          _atTop = notification.metrics.extentBefore <= 0;
        }
        return false;
      },
      child: ListenableBuilder(
        listenable: _page,
        builder: (context, child) => RidgeMotionScope(
          active: true,
          // The zoom is the entrance. Inside the picture everything is there.
          immediate: _page.allowSnapshotting,
          child: child!,
        ),
        child: SnapshotWidget(
          controller: _page,
          mode: SnapshotMode.permissive,
          child: super.buildPage(context, animation, secondaryAnimation),
        ),
      ),
    ),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => Stack(
    fit: StackFit.expand,
    children: [
      ValueListenableBuilder(
        valueListenable: _behind,
        builder: (context, image, _) =>
            RawImage(image: image, fit: BoxFit.fill),
      ),
      super.buildTransitions(context, animation, secondaryAnimation, child),
    ],
  );

  @override
  void dispose() {
    _settled?.cancel();
    _forgetBehind();
    _behind.dispose();
    _page.dispose();
    super.dispose();
  }
}

/// Takes the time that the animation needs, not the time that passed. A first
/// frame that is slow, because the page is built in it, then makes the way
/// start a moment later instead of jumping over the beginning.
class _Unhurried extends Simulation {
  _Unhurried({required this.from, required this.to, required Duration duration})
    : _whole = duration.inMicroseconds / Duration.microsecondsPerSecond;

  final double from;
  final double to;
  final double _whole;

  /// No step is longer than two frames of a slow screen.
  static const _step = 1 / 30;

  double _last = 0;
  double _spent = 0;

  @override
  double x(double time) {
    if (time > _last) {
      _spent += (time - _last).clamp(0, _step);
      _last = time;
    }
    return from + (to - from) * (_spent / _whole).clamp(0.0, 1.0);
  }

  @override
  double dx(double time) => (to - from) / _whole;

  @override
  bool isDone(double time) => _spent >= _whole;
}
