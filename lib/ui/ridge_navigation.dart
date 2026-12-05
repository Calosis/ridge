import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:transition_lab/transition_lab.dart';

import '../theme/ridge_theme.dart';
import 'ridge_components.dart';

Future<T?> ridgePush<T>(
  BuildContext context,
  Widget page, {
  bool modal = false,
}) => Navigator.of(context).push<T>(
  modal && !context.reduceMotion
      ? SheetPageRoute<T>(
          duration: const Duration(milliseconds: 400),
          reverseDuration: const Duration(milliseconds: 300),
          builder: (_) => page,
        )
      : MaterialPageRoute<T>(builder: (_) => page, fullscreenDialog: modal),
);

// Reserve a small screen-edge strip so the floating dock never covers map credit.
double ridgeMapAttributionHeight(BuildContext context) =>
    math.max(24, MediaQuery.textScalerOf(context).scale(10) * 1.5 + 10);

class RidgeMapExplorationNotification extends Notification {
  const RidgeMapExplorationNotification({required this.exploring});

  final bool exploring;
}

typedef RidgeDockDestination = ({
  int index,
  String label,
  IconData icon,
  IconData selectedIcon,
});

/// Keeps the page viewport stable while the floating dock gets out of the way.
class RidgeDockLayout extends StatefulWidget {
  const RidgeDockLayout({
    super.key,
    required this.index,
    required this.onSelect,
    required this.child,
    this.onSearch,
    this.destinations = RidgeDock.shellDestinations,
    this.scrollDepth = 0,
    this.showDock = true,
    this.pageOffset,
    this.immediateSelection = false,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback? onSearch;
  final List<RidgeDockDestination> destinations;

  /// Use a deeper scroll notification for a dock surrounding a tab viewport.
  final int scrollDepth;
  final bool showDock;

  /// Horizontal displacement in page widths, negative toward the next page.
  final Animation<double>? pageOffset;
  final bool immediateSelection;
  final Widget child;

  @override
  State<RidgeDockLayout> createState() => _RidgeDockLayoutState();
}

class _RidgeDockLayoutState extends State<RidgeDockLayout> {
  bool compact = false;
  double travel = 0;

  @override
  void didUpdateWidget(covariant RidgeDockLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      compact = false;
      travel = 0;
    }
  }

  void expand() {
    travel = 0;
    if (compact) setState(() => compact = false);
  }

  bool observe(ScrollNotification notification) {
    if (notification.depth != widget.scrollDepth ||
        notification.metrics.axis != Axis.vertical ||
        MediaQuery.accessibleNavigationOf(context)) {
      return false;
    }
    if (notification is ScrollStartNotification) travel = 0;
    if (notification is! ScrollUpdateNotification) return false;

    final metrics = notification.metrics;
    if (metrics.pixels <= metrics.minScrollExtent + 8) {
      expand();
      return false;
    }
    // Count only content movement, including a swipe that reaches the bottom.
    // Programmatic scrolling and the spring back from overscroll stay ignored.
    if (notification.dragDetails == null) return false;

    final previous = metrics.pixels - (notification.scrollDelta ?? 0);
    final delta =
        metrics.pixels.clamp(metrics.minScrollExtent, metrics.maxScrollExtent) -
        previous.clamp(metrics.minScrollExtent, metrics.maxScrollExtent);
    if (delta == 0) return false;

    travel = travel.sign == delta.sign ? travel + delta : delta;
    if (!compact && travel >= 24) {
      setState(() => compact = true);
      travel = 0;
    } else if (compact && travel <= -12) {
      expand();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: NotificationListener<ScrollNotification>(
          onNotification: observe,
          child: NotificationListener<RidgeMapExplorationNotification>(
            onNotification: (notification) {
              if (identical(widget.destinations, RidgeDock.shellDestinations) &&
                  widget.index == 2 &&
                  !MediaQuery.accessibleNavigationOf(context)) {
                setState(() => compact = notification.exploring);
              }
              return false;
            },
            child: widget.child,
          ),
        ),
      ),
      if (widget.showDock)
        Align(
          alignment: Alignment.bottomCenter,
          child: RidgeDock(
            index: widget.index,
            compact: compact && !MediaQuery.accessibleNavigationOf(context),
            onExpand: expand,
            onSelect: widget.onSelect,
            onSearch: widget.onSearch,
            destinations: widget.destinations,
            pageOffset: widget.pageOffset,
            immediateSelection: widget.immediateSelection,
          ),
        ),
    ],
  );
}

class RidgeDock extends StatelessWidget {
  const RidgeDock({
    super.key,
    required this.index,
    required this.onSelect,
    this.onSearch,
    this.destinations = shellDestinations,
    this.compact = false,
    this.onExpand,
    this.pageOffset,
    this.immediateSelection = false,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback? onSearch;
  final List<RidgeDockDestination> destinations;
  final bool compact;
  final VoidCallback? onExpand;
  final Animation<double>? pageOffset;
  final bool immediateSelection;

  static const double _expandedHeight = 56;

  /// Trailing scroll padding for pages that already respect the system inset.
  static const contentClearance = _expandedHeight + 30;

  // Display order is independent of the shell's page indexes.
  static const shellDestinations = <RidgeDockDestination>[
    (
      index: 0,
      label: 'Today',
      icon: PhosphorIconsRegular.house,
      selectedIcon: PhosphorIconsFill.house,
    ),
    (
      index: 1,
      label: 'Schedule',
      icon: PhosphorIconsRegular.calendarBlank,
      selectedIcon: PhosphorIconsFill.calendarBlank,
    ),
    (
      index: 4,
      label: 'Amathuba',
      icon: PhosphorIconsRegular.graduationCap,
      selectedIcon: PhosphorIconsFill.graduationCap,
    ),
    (
      index: 3,
      label: 'Hub',
      icon: PhosphorIconsRegular.squaresFour,
      selectedIcon: PhosphorIconsFill.squaresFour,
    ),
    (
      index: 2,
      label: 'Campus',
      icon: PhosphorIconsRegular.mapTrifold,
      selectedIcon: PhosphorIconsFill.mapTrifold,
    ),
  ];

  Widget glass(
    BuildContext context,
    Widget child, {
    required double height,
    double radius = 22,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: dark
                      ? context.rc.surface.withValues(alpha: .48)
                      : Colors.white.withValues(alpha: .38),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: dark ? .18 : .45),
                  ),
                  borderRadius: BorderRadius.circular(radius),
                ),
              ),
            ),
          ),
          MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: child),
        ],
      ),
    );
  }

  Widget _destinations(
    BuildContext context,
    double dockWidth,
    double position,
    int selected, {
    required bool followsPage,
  }) {
    final width = (dockWidth - 8) / destinations.length;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        AnimatedPositioned(
          duration: context.reduceMotion || followsPage || immediateSelection
              ? Duration.zero
              : RidgeMotion.quick,
          curve: Curves.easeOutCubic,
          left: 4 + width * position - 2,
          top: 2,
          bottom: 2,
          width: width + 4,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: dark
                    ? Colors.white.withValues(alpha: .14)
                    : context.rc.primary.withValues(alpha: .09),
                border: Border.all(
                  color: Colors.white.withValues(alpha: dark ? .16 : .65),
                ),
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: List.generate(
              destinations.length,
              (i) => Expanded(
                child: Semantics(
                  selected: i == selected,
                  child: RidgePress(
                    label: destinations[i].label,
                    onTap: () => onSelect(destinations[i].index),
                    haptic: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            i == selected
                                ? destinations[i].selectedIcon
                                : destinations[i].icon,
                            size: 22,
                            color: i == selected
                                ? context.rc.ink
                                : context.rc.ink2,
                          ),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              destinations[i].label,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.2,
                                fontWeight: i == selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: i == selected
                                    ? context.rc.ink
                                    : context.rc.ink2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final offset = pageOffset;
    return offset == null
        ? _buildDock(context, 0)
        : AnimatedBuilder(
            animation: offset,
            builder: (context, _) => _buildDock(context, offset.value),
          );
  }

  Widget _buildDock(BuildContext context, double offset) {
    final committed = destinations.indexWhere(
      (destination) => destination.index == index,
    );
    assert(committed >= 0);
    final position = (committed - offset).clamp(0.0, destinations.length - 1.0);
    final selected = position.round();
    final hasSearch = onSearch != null;
    final narrow = MediaQuery.sizeOf(context).width < 360;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: narrow ? 8 : 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final expandedWidth = math.min(620.0, constraints.maxWidth);
          final gap = hasSearch ? (narrow ? 6.0 : 8.0) : 0.0;
          final navWidth = expandedWidth - (hasSearch ? gap + 48 : 0);
          final expanded = _destinations(
            context,
            navWidth,
            position,
            selected,
            followsPage: offset != 0,
          );
          return TweenAnimationBuilder<double>(
            tween: Tween(end: compact ? 1 : 0),
            duration: context.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 280),
            curve: RidgeMotion.enter,
            builder: (context, t, _) => Padding(
              padding: EdgeInsets.only(bottom: math.max(bottom, 12 - 4 * t)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: lerpDouble(navWidth, 160, t),
                    child: glass(
                      context,
                      Stack(
                        fit: StackFit.expand,
                        children: [
                          if (t < 1)
                            ExcludeSemantics(
                              excluding: compact,
                              child: IgnorePointer(
                                ignoring: compact,
                                child: Opacity(
                                  opacity: (1 - t * 4).clamp(0.0, 1.0),
                                  child: ClipRect(
                                    child: OverflowBox(
                                      minWidth: navWidth,
                                      maxWidth: navWidth,
                                      minHeight: _expandedHeight,
                                      maxHeight: _expandedHeight,
                                      child: expanded,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (t > 0)
                            ExcludeSemantics(
                              excluding: !compact,
                              child: IgnorePointer(
                                ignoring: !compact,
                                child: Opacity(
                                  opacity: ((t - .4) / .6).clamp(0.0, 1.0),
                                  child: RidgePress(
                                    label:
                                        'Show navigation, ${destinations[selected].label} selected',
                                    onTap: onExpand,
                                    haptic: true,
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          destinations[selected].selectedIcon,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 9),
                                        Flexible(
                                          child: Text(
                                            destinations[selected].label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Icon(
                                          PhosphorIconsRegular.caretUp,
                                          size: 14,
                                          color: context.rc.ink3,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      height: lerpDouble(_expandedHeight, 48, t)!,
                      radius: lerpDouble(22, 24, t)!,
                    ),
                  ),
                  SizedBox(width: gap * (1 - t)),
                  if (hasSearch && t < 1)
                    ExcludeSemantics(
                      excluding: compact,
                      child: IgnorePointer(
                        ignoring: compact,
                        child: ClipRect(
                          child: Align(
                            widthFactor: 1 - t,
                            heightFactor: 1,
                            child: Opacity(
                              opacity: (1 - t * 3).clamp(0.0, 1.0),
                              child: SizedBox(
                                width: 48,
                                child: glass(
                                  context,
                                  RidgePress(
                                    label: 'Search',
                                    onTap: onSearch,
                                    child: const Center(
                                      child: Icon(
                                        PhosphorIconsRegular.magnifyingGlass,
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                  height: 48,
                                  radius: 24,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
