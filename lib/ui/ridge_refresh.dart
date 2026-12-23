import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/ridge_theme.dart';
import 'campus_landscape.dart';

/// Pull-to-refresh feedback that stays out of the way while the page scrolls.
class RidgeRefresh extends StatefulWidget {
  const RidgeRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.refreshing = false,
    this.refreshLabel = 'Refreshing',
    this.progressPercent,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final bool refreshing;
  final String refreshLabel;
  final int? progressPercent;

  @override
  State<RidgeRefresh> createState() => _RidgeRefreshState();
}

class _RidgeRefreshState extends State<RidgeRefresh> {
  static const _compactThreshold = 18.0;

  double distance = 0;
  double _scrollOffset = 0;
  bool _compact = false;
  bool armed = false;
  bool busy = false;
  int? pointer;
  Timer? _completion;
  int _progressRun = 0;

  bool get isBusy => busy || widget.refreshing;

  @override
  void didUpdateWidget(covariant RidgeRefresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshing && !oldWidget.refreshing) {
      _completion?.cancel();
      _completion = null;
      _progressRun++;
      _compact = _scrollOffset >= _compactThreshold;
      distance = 0;
      armed = false;
      pointer = null;
    } else if (oldWidget.refreshing &&
        !widget.refreshing &&
        widget.progressPercent == 100 &&
        !context.reduceMotion) {
      _completion = Timer(RidgeMotion.emphasized + RidgeMotion.quick, () {
        setState(() => _completion = null);
      });
    }
  }

  @override
  void dispose() {
    _completion?.cancel();
    super.dispose();
  }

  void release(PointerUpEvent event) {
    if (!mounted || event.pointer != pointer) return;

    pointer = null;
    if (isBusy) return;
    if (armed) {
      unawaited(refresh());
    } else {
      setState(() => distance = 0);
    }
  }

  void cancel(PointerCancelEvent event) {
    if (!mounted || event.pointer != pointer) return;

    pointer = null;
    if (!isBusy) {
      setState(() {
        distance = 0;
        armed = false;
      });
    }
  }

  Future<void> refresh() async {
    if (isBusy) return;

    setState(() {
      busy = true;
      distance = 0;
      armed = false;
      _compact = _scrollOffset >= _compactThreshold;
    });
    try {
      await Future.wait([
        Future.sync(widget.onRefresh),
        // Even cached responses leave enough time to see the mountain draw.
        Future<void>.delayed(const Duration(milliseconds: 900)),
      ]);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'Ridge refresh',
          context: ErrorDescription('while refreshing page content'),
        ),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool observe(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }

    final metrics = notification.metrics;
    _scrollOffset = math.max(0, metrics.pixels - metrics.minScrollExtent);
    if ((isBusy || _completion != null) &&
        !_compact &&
        _scrollOffset >= _compactThreshold) {
      setState(() => _compact = true);
    }
    if (isBusy) return false;
    // Start on release, rather than waiting for the overscroll bounce to end.
    if (armed && notification is ScrollEndNotification && pointer == null) {
      unawaited(refresh());
      return false;
    }

    double? nextDistance;
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      nextDistance = 0;
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null) {
      nextDistance = math.max(
        0,
        notification.metrics.minScrollExtent - notification.metrics.pixels,
      );
    } else if (notification is OverscrollNotification &&
        notification.dragDetails != null &&
        notification.metrics.pixels <= notification.metrics.minScrollExtent) {
      nextDistance = math.max(0, distance - notification.overscroll);
    } else if (notification is ScrollEndNotification && pointer == null) {
      nextDistance = 0;
    }
    if (nextDistance != null && nextDistance != distance) {
      final nextArmed = nextDistance >= 90;
      if (nextArmed && !armed) HapticFeedback.lightImpact();
      setState(() {
        distance = nextDistance!;
        armed = nextArmed;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final showRefresh =
        isBusy || (_completion != null && !context.reduceMotion);
    final pulling = distance > 12;
    final visible = showRefresh || pulling;
    final label = pulling
        ? armed
              ? 'Release to refresh'
              : 'Pull to refresh'
        : widget.refreshLabel;
    final percent = showRefresh && !pulling ? widget.progressPercent : null;
    return Listener(
      onPointerDown: (event) {
        if (!isBusy) pointer ??= event.pointer;
      },
      onPointerUp: release,
      onPointerCancel: cancel,
      child: RidgeLoadingOverlay(
        visible: visible,
        compact: showRefresh && !pulling && _compact,
        label: label,
        progressPercent: percent,
        progressRun: _progressRun,
        child: NotificationListener<ScrollNotification>(
          onNotification: observe,
          child: KeyedSubtree(
            key: const ValueKey('refresh-page-content'),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// A floating indicator for a page whose content is still interactive.
class RidgeLoadingOverlay extends StatelessWidget {
  const RidgeLoadingOverlay({
    super.key,
    required this.visible,
    required this.label,
    required this.child,
    this.compact = false,
    this.progressPercent,
    this.progressRun = 0,
  });

  final bool visible;
  final bool compact;
  final String label;
  final int? progressPercent;
  final int progressRun;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: child),
      Positioned(
        top: MediaQuery.paddingOf(context).top + 12,
        left: 16,
        right: 16,
        child: IgnorePointer(
          child: AnimatedSwitcher(
            duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
            child: visible
                ? _RefreshBadge(
                    compact: compact,
                    label: label,
                    percent: progressPercent,
                    progressRun: progressRun,
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ),
    ],
  );
}

class _RefreshBadge extends StatelessWidget {
  const _RefreshBadge({
    required this.compact,
    required this.label,
    required this.percent,
    required this.progressRun,
  });

  final bool compact;
  final String label;
  final int? percent;
  final int progressRun;

  @override
  Widget build(BuildContext context) {
    final colors = context.rc;
    final target = compact ? 1.0 : 0.0;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: target, end: target),
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.emphasized,
      curve: RidgeMotion.curve,
      builder: (context, fold, _) {
        final expansion = 1 - fold;
        return Align(
          alignment: AlignmentDirectional(fold, -1),
          heightFactor: 1,
          child: Transform.translate(
            offset: Offset(0, -4 * fold),
            child: Semantics(
              key: const ValueKey('ridge-refresh-indicator'),
              liveRegion: true,
              label: label,
              value: percent == null ? null : '$percent%',
              child: ExcludeSemantics(
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                    lerpDouble(24, 10, fold)!,
                    lerpDouble(13, 5, fold)!,
                    lerpDouble(24, 10, fold)!,
                    lerpDouble(14, 6, fold)!,
                  ),
                  decoration: ShapeDecoration(
                    color: colors.raised,
                    shape: ridgeShape(
                      lerpDouble(RidgeRadius.card, RidgeRadius.tile, fold)!,
                      side: BorderSide(
                        color: colors.line.withValues(alpha: .6),
                      ),
                    ),
                    shadows: [
                      BoxShadow(
                        color: colors.shadow,
                        blurRadius: 24 - 12 * fold,
                        offset: Offset(0, 6 - 3 * fold),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RidgeLoader(
                        width: lerpDouble(110, 31, fold)!,
                        height: lerpDouble(32, 14, fold)!,
                        color: colors.link,
                      ),
                      _RefreshDetail(
                        expansion: expansion,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: context.type.micro.copyWith(
                              color: colors.ink,
                            ),
                          ),
                        ),
                      ),
                      if (percent case final value?) ...[
                        SizedBox(height: lerpDouble(7, 2, fold)),
                        _RefreshProgress(
                          key: ValueKey(progressRun),
                          percent: value,
                          expansion: expansion,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RefreshDetail extends StatelessWidget {
  const _RefreshDetail({required this.expansion, required this.child});

  final double expansion;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Fade the caption and track before folding their space into the badge.
    const fadeStart = .7;
    final size = (expansion / fadeStart).clamp(0.0, 1.0);
    final opacity = const Interval(fadeStart, 1).transform(expansion);
    return ClipRect(
      child: Align(
        widthFactor: size,
        heightFactor: size,
        child: Opacity(opacity: opacity, child: child),
      ),
    );
  }
}

class _RefreshProgress extends StatefulWidget {
  const _RefreshProgress({
    super.key,
    required this.percent,
    required this.expansion,
  });

  final int percent;
  final double expansion;

  @override
  State<_RefreshProgress> createState() => _RefreshProgressState();
}

class _RefreshProgressState extends State<_RefreshProgress>
    with SingleTickerProviderStateMixin {
  late final _sheen = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion || !TickerMode.valuesOf(context).enabled) {
      _sheen.stop();
    } else if (!_sheen.isAnimating) {
      _sheen.repeat();
    }
  }

  @override
  void dispose() {
    _sheen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.rc;
    final reduced = context.reduceMotion;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: widget.percent.toDouble()),
      duration: reduced ? Duration.zero : RidgeMotion.emphasized,
      curve: Curves.easeInOutCubic,
      builder: (context, value, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${value.round()}%',
            style: RidgeType.figure(
              lerpDouble(11, 22, widget.expansion)!,
              color: colors.ink,
              tabular: true,
            ),
          ),
          _RefreshDetail(
            expansion: widget.expansion,
            child: Padding(
              padding: const EdgeInsets.only(top: 9),
              child: RepaintBoundary(
                child: CustomPaint(
                  size: const Size(156, 5),
                  painter: _RefreshTrack(
                    value / 100,
                    fill: colors.link,
                    track: context.isNight ? colors.line : colors.sunk,
                    sheen: reduced || widget.expansion == 0 ? null : _sheen,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RefreshTrack extends CustomPainter {
  _RefreshTrack(
    this.progress, {
    required this.fill,
    required this.track,
    required this.sheen,
  }) : super(repaint: sheen);

  final double progress;
  final Color fill;
  final Color track;
  final Animation<double>? sheen;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, radius),
      Paint()..color = track,
    );
    if (progress == 0) return;

    final done = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width * progress, size.height),
      radius,
    );
    canvas.drawRRect(done, Paint()..color = fill);
    if (sheen case final phase?) {
      final x = (size.width + 44) * phase.value - 44;
      canvas.drawRRect(
        done,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: .3),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTWH(x, 0, 44, size.height)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RefreshTrack old) =>
      old.progress != progress ||
      old.fill != fill ||
      old.track != track ||
      old.sheen != sheen;
}
