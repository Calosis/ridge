import 'dart:math' as math;
import 'dart:ui' show DisplayFeature, DisplayFeatureType;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../ridge_navigation.dart';

/// How much room a layout has. Decide from this, never from the kind of device
/// or its orientation: a phone on its side, a tablet in split screen and an
/// opened foldable are all just sizes.
@immutable
class RidgeWindow {
  const RidgeWindow(this.size);

  final Size size;

  /// Phones upright, and narrow split-screen windows.
  bool get compact => size.width < 600;

  /// Small tablets, opened foldables, large phones on their side.
  bool get medium => size.width >= 600 && size.width < 840;

  /// Tablets.
  bool get expanded => size.width >= 840;

  /// Little height, such as a phone on its side. Fold headers away early and
  /// never stack a hero above the content.
  bool get short => size.height < 480;

  /// Room for a list and its detail next to each other.
  bool get splits => size.width >= 720 && !short;
}

extension RidgeWindowContext on BuildContext {
  /// The space of the window, or of the pane this widget is in.
  RidgeWindow get window => RidgeWindow(MediaQuery.sizeOf(this));
}

/// Lays [children] out in as many equal columns as fit, and keeps their state
/// when the number of columns changes.
///
/// By default children line up in rows, for tiles and covers. With [flow] each
/// child goes under the shortest column, for sections of different heights.
/// Columns get wider with the text size, so large text ends in fewer columns.
class RidgeColumns extends MultiChildRenderObjectWidget {
  const RidgeColumns({
    super.key,
    required super.children,
    this.minWidth = 300,
    this.maxColumns = 3,
    this.gap = RidgeSpace.m,
    this.runGap,
    this.flow = false,
    this.stretch = true,
  });

  /// The narrowest a column may get at normal text size.
  final double minWidth;
  final int maxColumns;
  final double gap;

  /// Vertical distance. Defaults to [gap].
  final double? runGap;
  final bool flow;

  /// Gives every child in a row the height of the tallest one.
  final bool stretch;

  double _minWidth(BuildContext context) =>
      minWidth *
      (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.8);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderColumns(
    minWidth: _minWidth(context),
    maxColumns: maxColumns,
    gap: gap,
    runGap: runGap ?? gap,
    flow: flow,
    stretch: stretch,
    direction: Directionality.of(context),
  );

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) => (renderObject as _RenderColumns).update(
    minWidth: _minWidth(context),
    maxColumns: maxColumns,
    gap: gap,
    runGap: runGap ?? gap,
    flow: flow,
    stretch: stretch,
    direction: Directionality.of(context),
  );
}

class _ColumnsParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderColumns extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ColumnsParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ColumnsParentData> {
  _RenderColumns({
    required this.minWidth,
    required this.maxColumns,
    required this.gap,
    required this.runGap,
    required this.flow,
    required this.stretch,
    required this.direction,
  });

  double minWidth;
  int maxColumns;
  double gap;
  double runGap;
  bool flow;
  bool stretch;
  TextDirection direction;

  void update({
    required double minWidth,
    required int maxColumns,
    required double gap,
    required double runGap,
    required bool flow,
    required bool stretch,
    required TextDirection direction,
  }) {
    if (minWidth == this.minWidth &&
        maxColumns == this.maxColumns &&
        gap == this.gap &&
        runGap == this.runGap &&
        flow == this.flow &&
        stretch == this.stretch &&
        direction == this.direction) {
      return;
    }
    this
      ..minWidth = minWidth
      ..maxColumns = maxColumns
      ..gap = gap
      ..runGap = runGap
      ..flow = flow
      ..stretch = stretch
      ..direction = direction;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ColumnsParentData) {
      child.parentData = _ColumnsParentData();
    }
  }

  int _columns(double width) => math.max(
    1,
    math.min(
      math.min(maxColumns, childCount),
      ((width + gap) / (minWidth + gap)).floor(),
    ),
  );

  Size _arrange(
    BoxConstraints constraints,
    Size Function(RenderBox child, BoxConstraints constraints) measure, {
    void Function(RenderBox child, Offset offset)? place,
  }) {
    assert(constraints.hasBoundedWidth, 'RidgeColumns needs a bounded width.');
    final width = constraints.maxWidth;
    final columns = _columns(width);
    final column = math.max(0.0, (width - gap * (columns - 1)) / columns);
    final box = BoxConstraints.tightFor(width: column);
    double x(int index) {
      final slot = direction == TextDirection.ltr ? index : columns - 1 - index;
      return slot * (column + gap);
    }

    if (flow) {
      final heights = List.filled(columns, 0.0);
      for (var child = firstChild; child != null; child = childAfter(child)) {
        var index = 0;
        for (var i = 1; i < columns; i++) {
          if (heights[i] < heights[index] - .5) index = i;
        }
        final top = heights[index] == 0 ? 0.0 : heights[index] + runGap;
        final height = measure(child, box).height;
        place?.call(child, Offset(x(index), top));
        // An empty child leaves no gap behind.
        if (height > 0) heights[index] = top + height;
      }
      return constraints.constrain(Size(width, heights.reduce(math.max)));
    }

    var top = 0.0;
    var child = firstChild;
    while (child != null) {
      final row = <RenderBox>[];
      var height = 0.0;
      while (child != null && row.length < columns) {
        row.add(child);
        height = math.max(height, measure(child, box).height);
        child = childAfter(child);
      }
      for (final (index, item) in row.indexed) {
        if (stretch && columns > 1 && place != null) {
          // At least as tall as the row, not exactly: with a fixed height an
          // item could not tell the row when it grows later.
          measure(item, box.copyWith(minHeight: height));
        }
        place?.call(item, Offset(x(index), top));
      }
      top += height + (child == null ? 0 : runGap);
    }
    return constraints.constrain(Size(width, top));
  }

  @override
  void performLayout() {
    size = _arrange(
      constraints,
      (child, box) {
        child.layout(box, parentUsesSize: true);
        return child.size;
      },
      place: (child, offset) =>
          (child.parentData! as _ColumnsParentData).offset = offset,
    );
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _arrange(constraints, (child, box) => child.getDryLayout(box));

  @override
  double computeMinIntrinsicHeight(double width) => _arrange(
    BoxConstraints(maxWidth: width),
    (child, box) =>
        Size(box.maxWidth, child.getMinIntrinsicHeight(box.maxWidth)),
  ).height;

  @override
  double computeMaxIntrinsicHeight(double width) => _arrange(
    BoxConstraints(maxWidth: width),
    (child, box) =>
        Size(box.maxWidth, child.getMaxIntrinsicHeight(box.maxWidth)),
  ).height;

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// Builds a sliver for the room it gets, as with the columns of a grid.
///
/// Use this and not [SliverLayoutBuilder], which also hears how far the page
/// has scrolled, and so builds every row again for every pixel.
class RidgeSliverRoom
    extends AbstractLayoutBuilder<({double width, double height})> {
  const RidgeSliverRoom({super.key, required this.builder});

  /// The width of the sliver, and the height of the view it scrolls in.
  @override
  final Widget Function(
    BuildContext context,
    ({double width, double height}) room,
  )
  builder;

  @override
  RenderAbstractLayoutBuilderMixin<
    ({double width, double height}),
    RenderSliver
  >
  createRenderObject(BuildContext context) => _RenderSliverRoom();
}

class _RenderSliverRoom extends RenderSliver
    with
        RenderObjectWithChildMixin<RenderSliver>,
        RenderObjectWithLayoutCallbackMixin,
        RenderAbstractLayoutBuilderMixin<
          ({double width, double height}),
          RenderSliver
        > {
  @override
  ({double width, double height}) get layoutInfo => (
    width: constraints.crossAxisExtent,
    height: constraints.viewportMainAxisExtent,
  );

  @override
  void performLayout() {
    runLayoutCallback();
    child?.layout(constraints, parentUsesSize: true);
    geometry = child?.geometry ?? SliverGeometry.zero;
  }

  @override
  double childMainAxisPosition(RenderObject child) => 0;

  // The child lies exactly where this does.
  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {}

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child?.geometry?.visible ?? false) context.paintChild(child!, offset);
  }

  @override
  bool hitTestChildren(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) =>
      child != null &&
      child!.geometry!.hitTestExtent > 0 &&
      child!.hitTest(
        result,
        mainAxisPosition: mainAxisPosition,
        crossAxisPosition: crossAxisPosition,
      );
}

/// A list that opens its items beside it when there is room, and over it when
/// there is not.
///
/// Open items with [RidgeListDetail.open]; the same call works at every size.
/// The open item keeps its place in the tree, so turning the device, unfolding
/// it or resizing a split screen changes its size and nothing else: typed text,
/// scroll position, running uploads and web views stay.
///
/// Inside a pane [MediaQuery] describes the pane, so pages need no changes. Use
/// this for a whole page, not inside a dock tab.
class RidgeListDetail extends StatefulWidget {
  const RidgeListDetail({
    super.key,
    required this.list,
    required this.placeholder,
  });

  final Widget list;

  /// Fills the detail side before anything is chosen. Usually a [RidgeEmpty].
  final Widget placeholder;

  /// Opens [page] in the nearest [RidgeListDetail]. Without one, or from inside
  /// the open item, this pushes it. The placeholder may open items too; they
  /// lead back to it.
  ///
  /// [id] marks the chosen row; opening the same id again keeps what is there.
  /// [route] replaces the page transition where the item covers the list.
  /// Completes when the item closes.
  static Future<void> open(
    BuildContext context,
    Widget page, {
    Object? id,
    Route<void> Function(WidgetBuilder builder)? route,
  }) {
    final state = context
        .getInheritedWidgetOfExactType<_ListDetailScope>()
        ?.state;
    final pane = context.getInheritedWidgetOfExactType<RidgePane>();
    final inside = state != null && pane?._state == state;
    if (state == null || (inside && state._item != null)) {
      return route == null
          ? ridgePush<void>(context, page)
          : Navigator.of(context).push(route((_) => page));
    }
    return state._open(page, id, route, fromPlaceholder: inside);
  }

  /// Closes the open item, for example after deleting it. With [id] it only
  /// closes that item. Without a [RidgeListDetail] it leaves the page.
  static void close(BuildContext context, {Object? id}) {
    final state = context
        .getInheritedWidgetOfExactType<_ListDetailScope>()
        ?.state;
    if (state == null) {
      Navigator.maybePop(context);
    } else if (id == null || id == state._id) {
      state._navigator.currentState?.popUntil((route) => route == state._base);
    }
  }

  /// The id of the item shown beside the list. Null while items cover the list,
  /// where no row should look selected.
  static Object? selected(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ListDetailScope>()?.selected;

  @override
  State<RidgeListDetail> createState() => _RidgeListDetailState();
}

/// Tells whether anything lies on top of the placeholder, however it got there.
class _Stacked extends NavigatorObserver {
  _Stacked(this.onChanged);

  final VoidCallback onChanged;
  int _routes = 0;

  bool get value => _routes > 1;

  void _count(int change) {
    final before = value;
    _routes += change;
    if (value != before) onChanged();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _count(1);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _count(-1);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _count(-1);
}

class _RidgeListDetailState extends State<RidgeListDetail> {
  final _navigator = GlobalKey<NavigatorState>();
  late final _stacked = _Stacked(() {
    if (mounted) setState(() {});
  });

  /// Always at the bottom of the detail side: the placeholder beside the list,
  /// and nothing at all over it.
  late final Route<void> _base = PageRouteBuilder<void>(
    opaque: false,
    transitionDuration: Duration.zero,
    pageBuilder: (context, _, _) {
      final pane = RidgePane._of(context)!;
      return pane._beside ? pane._placeholder : const SizedBox.shrink();
    },
  );

  Route<void>? _item;
  Object? _id;

  /// The placeholder opened the item, so going back to it makes sense.
  bool _fromPlaceholder = false;

  /// The item has finished arriving, so what is under it need not be drawn.
  bool _settled = false;

  Future<void> _open(
    Widget page,
    Object? id,
    Route<void> Function(WidgetBuilder builder)? custom, {
    required bool fromPlaceholder,
  }) {
    final navigator = _navigator.currentState!;
    if (_item != null && id != null && id == _id) {
      // Opening it again would lose what is in it.
      navigator.popUntil((route) => route == _item);
      return Future.value();
    }

    Widget build(BuildContext context) => page;
    final item = context.window.splits
        ? PageRouteBuilder<void>(
            transitionDuration: context.reduceMotion
                ? Duration.zero
                : RidgeMotion.standard,
            reverseTransitionDuration: context.reduceMotion
                ? Duration.zero
                : RidgeMotion.quick,
            pageBuilder: (_, _, _) => page,
            transitionsBuilder: (_, animation, _, child) => FadeTransition(
              opacity: animation.drive(CurveTween(curve: RidgeMotion.enter)),
              child: child,
            ),
          )
        : custom?.call(build) ?? MaterialPageRoute<void>(builder: build);
    setState(() {
      _item = item;
      _id = id;
      _fromPlaceholder = fromPlaceholder;
      _settled = false;
    });
    final closed = navigator.pushAndRemoveUntil(
      item,
      (route) => route == _base,
    );
    if (item is TransitionRoute<void>) {
      void watch(AnimationStatus status) {
        if (!mounted || _item != item) return;
        final settled = status == AnimationStatus.completed;
        if (settled != _settled) setState(() => _settled = settled);
      }

      item.animation?.addStatusListener(watch);
      if (item.animation case final animation?) watch(animation.status);
    }
    return closed.whenComplete(() {
      if (!mounted || _item != item) return;
      setState(() {
        _item = null;
        _id = null;
        _settled = false;
      });
    });
  }

  /// Where the panes meet. A hinge or fold near the middle decides for itself.
  ({double left, double gap}) _seam(MediaQueryData media) {
    for (final feature in media.displayFeatures) {
      if (_divides(feature, media.size)) {
        return (left: feature.bounds.left, gap: feature.bounds.width);
      }
    }
    return (left: (media.size.width * .38).clamp(300, 400).toDouble(), gap: 0);
  }

  static bool _divides(DisplayFeature feature, Size size) =>
      (feature.type == DisplayFeatureType.hinge ||
          feature.type == DisplayFeatureType.fold) &&
      feature.bounds.height >= size.height &&
      feature.bounds.left > size.width * .3 &&
      feature.bounds.right < size.width * .7;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final beside = context.window.splits;
    final seam = beside ? _seam(media) : (left: width, gap: 0.0);
    final open = _stacked.value;
    final covered = !beside && open && _settled;

    // Both sides have the same widgets around them at every size. Only then do
    // they keep their state when the size changes.
    Widget side(double left, double width, MediaQueryData data, Widget child) =>
        Positioned(
          left: left,
          width: width,
          top: 0,
          bottom: 0,
          child: MediaQuery(
            data: beside
                ? data.copyWith(
                    size: Size(width, media.size.height),
                    displayFeatures: const [],
                  )
                : media,
            // Each side is its own container: a route hides everything painted
            // before it from screen readers, which here would be the list.
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              child: ClipRect(child: child),
            ),
          ),
        );

    final start = seam.left + seam.gap;
    return _ListDetailScope(
      state: this,
      selected: beside ? _id : null,
      // Messages show in the outermost Scaffold only. Without this one, each
      // side would show its own copy.
      child: Scaffold(
        backgroundColor: context.rc.canvas,
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            side(
              0,
              seam.left,
              media.removePadding(removeRight: true),
              Offstage(
                offstage: covered,
                child: TickerMode(
                  enabled: !covered,
                  child: ExcludeFocus(
                    excluding: !beside && open,
                    child: widget.list,
                  ),
                ),
              ),
            ),
            side(
              beside ? start : 0,
              beside ? width - start : width,
              media.removePadding(removeLeft: true),
              IgnorePointer(
                ignoring: !beside && !open,
                child: ExcludeSemantics(
                  excluding: !beside && !open,
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      border: beside
                          ? Border(left: BorderSide(color: context.rc.line))
                          : null,
                    ),
                    child: NavigatorPopHandler(
                      onPopWithResult: (_) =>
                          _navigator.currentState?.maybePop(),
                      child: RidgePane._(
                        state: this,
                        beside: beside,
                        placeholder: widget.placeholder,
                        child: Navigator(
                          key: _navigator,
                          observers: [_stacked],
                          // Choosing a row must not take the keyboard away from
                          // a search field beside it.
                          requestFocus: false,
                          onGenerateInitialRoutes: (_, _) => [_base],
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
  }
}

class _ListDetailScope extends InheritedWidget {
  const _ListDetailScope({
    required this.state,
    required this.selected,
    required super.child,
  });

  final _RidgeListDetailState state;
  final Object? selected;

  @override
  bool updateShouldNotify(_ListDetailScope old) => old.selected != selected;
}

/// The detail side of a [RidgeListDetail], as seen from a page inside it.
class RidgePane extends InheritedWidget {
  const RidgePane._({
    required this._state,
    required this._beside,
    required this._placeholder,
    required super.child,
  });

  final _RidgeListDetailState _state;
  final bool _beside;
  final Widget _placeholder;

  static RidgePane? _of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RidgePane>();

  /// Whether this page is showing next to its list.
  static bool beside(BuildContext context) => _of(context)?._beside ?? false;

  /// Whether this page is the item itself, next to its list. Going back from it
  /// leads nowhere useful, so it draws no back button.
  static bool isRoot(BuildContext context) {
    final pane = _of(context);
    if (pane == null || !pane._beside) return false;
    final route = ModalRoute.of(context);
    final state = pane._state;
    return route == state._base ||
        (route == state._item && !state._fromPlaceholder);
  }

  @override
  bool updateShouldNotify(RidgePane old) =>
      old._beside != _beside || old._placeholder != _placeholder;
}
