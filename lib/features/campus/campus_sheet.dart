import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';

/// Where the sheet comes to rest, from least to most.
enum SheetRest {
  /// One line, while the map is being explored.
  tucked,

  /// The answer in brief: a count, or one place and how to get there.
  peek,

  /// Map and list side by side.
  half,

  /// The list or the details fill the page under the search field.
  full,
}

/// Owns the height of the campus sheet. Its value is in logical pixels from
/// the bottom of the map, so the controls above it can ride along.
class CampusSheetController extends ChangeNotifier
    implements ValueListenable<double> {
  CampusSheetController({required TickerProvider vsync, this.onRest})
    : _motion = AnimationController.unbounded(vsync: vsync) {
    _motion.addListener(notifyListeners);
  }

  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 380,
    ratio: .9,
  );

  final AnimationController _motion;

  /// Called when a drag, tap or [moveTo] picks a different rest.
  final ValueChanged<SheetRest>? onRest;
  bool reduceMotion = false;

  /// Beside the map instead of over it: all of it shows and nothing drags. The
  /// rest is still remembered, for when the window gets narrow again.
  bool beside = false;

  /// There is little height, so a panel scrolls as a whole and a peek at a
  /// list is its title alone.
  bool low = false;
  bool _dragging = false;
  Map<SheetRest, double> _heights = const {};
  SheetRest _rest = SheetRest.peek;

  @override
  double get value => _motion.value;

  SheetRest get rest => _rest;

  double get _min => _heights.values.fold(double.infinity, math.min);

  double get _max => _heights.values.fold(0, math.max);

  bool get atFull => beside || _heights.isEmpty || value >= _max - .5;

  bool has(SheetRest rest) => _heights.containsKey(rest);

  double heightOf(SheetRest rest) =>
      _heights[rest] ?? _heights[SheetRest.peek] ?? 0;

  /// How far the sheet is between two rests, from 0 to 1.
  double between(SheetRest from, SheetRest to) {
    if (beside) return 1;

    final start = heightOf(from);
    final span = heightOf(has(to) ? to : SheetRest.full) - start;
    return span <= 0
        ? (value >= start ? 1 : 0)
        : ((value - start) / span).clamp(0, 1);
  }

  /// Sets the heights the content asks for and stays at the same rest. It gets
  /// there at once when the window itself changed shape.
  void layout(Map<SheetRest, double> heights, {bool animate = true}) {
    if (mapEquals(heights, _heights)) return;

    _heights = heights;
    if (_dragging) return;
    if (animate) {
      _go(heightOf(_rest), 0);
    } else {
      _motion.value = heightOf(_rest);
    }
  }

  void moveTo(SheetRest rest) => _choose(rest, 0);

  void _choose(SheetRest rest, double velocity) {
    final changed = rest != _rest;
    _rest = rest;
    if (_heights.isNotEmpty) _go(heightOf(rest), velocity);
    if (changed) {
      onRest?.call(rest);
      notifyListeners();
    }
  }

  void _go(double target, double velocity) {
    if (reduceMotion) {
      _motion.value = target;
    } else if ((target - value).abs() > .5 || velocity != 0) {
      _motion.animateWith(
        SpringSimulation(
          _spring,
          value,
          target,
          velocity,
          snapToEnd: true,
          tolerance: const Tolerance(distance: .4, velocity: 8),
        ),
      );
    }
  }

  /// Follows a finger moving [delta] pixels down.
  void drag(double delta) {
    if (beside || _heights.isEmpty) return;

    _dragging = true;
    _motion.value = (value - delta).clamp(_min, _max);
  }

  /// Lets go with an upward [velocity]: a flick goes one rest further, anything
  /// slower returns to the closest one.
  void settle(double velocity) {
    _dragging = false;
    if (beside || _heights.isEmpty) return;

    final rests = _heights.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    var target = rests.reduce(
      (a, b) => (a.value - value).abs() <= (b.value - value).abs() ? a : b,
    );
    if (velocity > 350) {
      target = rests.firstWhere(
        (rest) => rest.value > value + 1,
        orElse: () => rests.last,
      );
    } else if (velocity < -350) {
      target = rests.lastWhere(
        (rest) => rest.value < value - 1,
        orElse: () => rests.first,
      );
    }
    _choose(target.key, velocity.clamp(-2400, 2400));
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }
}

/// Hands the sheet to the scroll views inside it.
class CampusSheetScope extends InheritedWidget {
  const CampusSheetScope({
    super.key,
    required this.sheet,
    required super.child,
  });

  final CampusSheetController sheet;

  static CampusSheetController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<CampusSheetScope>()?.sheet;

  @override
  bool updateShouldNotify(CampusSheetScope old) => sheet != old.sheet;
}

/// The surface itself. Over the map it keeps one size and slides, so nothing
/// inside is laid out again while it moves. Beside the map it is a plain panel.
class CampusSheet extends StatelessWidget {
  const CampusSheet({
    super.key,
    required this.sheet,
    required this.height,
    required this.child,
  });

  /// Paper below the screen edge, so a spring never shows a gap.
  static const reserve = 32.0;

  final CampusSheetController sheet;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final beside = sheet.beside;
    return AnimatedBuilder(
      animation: sheet,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, beside ? 0 : height - sheet.value),
        child: child,
      ),
      child: RepaintBoundary(
        child: Container(
          height: height + reserve,
          padding: const EdgeInsets.only(bottom: reserve),
          decoration: ShapeDecoration(
            color: c.raised,
            shape: RoundedSuperellipseBorder(
              borderRadius: beside
                  ? BorderRadius.zero
                  : const BorderRadius.vertical(
                      top: Radius.circular(RidgeRadius.sheet),
                    ),
            ),
            shadows: [
              BoxShadow(
                color: c.shadow,
                blurRadius: 24,
                offset: beside ? const Offset(3, 0) : const Offset(0, -3),
              ),
            ],
          ),
          child: CampusSheetScope(sheet: sheet, child: child),
        ),
      ),
    );
  }
}

/// The part of the sheet that never scrolls. Dragging it anywhere moves the
/// sheet; [title] is what stays visible while the sheet is tucked.
class CampusSheetHeader extends StatelessWidget {
  const CampusSheetHeader({
    super.key,
    required this.title,
    required this.child,
    required this.onMeasured,
    this.brief = false,
  });

  /// Leaves [child] out of the peek where there is little height.
  final bool brief;
  final Widget title;
  final Widget child;

  /// Height of the title alone and of the whole header.
  final void Function(double title, double header) onMeasured;

  @override
  Widget build(BuildContext context) {
    final sheet = CampusSheetScope.maybeOf(context);
    final beside = sheet?.beside ?? false;
    final brief = this.brief && (sheet?.low ?? false);
    final header = _MeasuredHeader(
      onMeasured: onMeasured,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (beside)
              const SizedBox(height: RidgeSpace.s)
            else
              Center(
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  width: 36,
                  height: 4,
                  decoration: ShapeDecoration(
                    color: context.rc.ink3.withValues(alpha: .45),
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
            title,
          ],
        ),
        SheetReveal(
          from: brief ? SheetRest.peek : SheetRest.tucked,
          to: brief ? SheetRest.half : SheetRest.peek,
          child: child,
        ),
      ],
    );
    if (sheet == null) return header;

    return GestureDetector(
      excludeFromSemantics: beside,
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (details) => sheet.drag(details.delta.dy),
      onVerticalDragEnd: (details) =>
          sheet.settle(-(details.primaryVelocity ?? 0)),
      child: header,
    );
  }
}

/// What is in the sheet: a header that stays and content that scrolls. A panel
/// with little height scrolls all of it.
class CampusSheetLayout extends StatelessWidget {
  const CampusSheetLayout({
    super.key,
    required this.header,
    required this.slivers,
    required this.opensAt,
    this.contents,
  });

  final Widget header;
  final List<Widget> slivers;

  /// The rest at which [slivers] are in full view.
  final SheetRest opensAt;

  /// See [CampusSheetScroll.contents].
  final String? contents;

  @override
  Widget build(BuildContext context) {
    final sheet = CampusSheetScope.maybeOf(context);
    if (sheet != null && sheet.beside && sheet.low) {
      return CampusSheetScroll(
        contents: contents,
        slivers: [
          SliverToBoxAdapter(child: header),
          ...slivers,
        ],
      );
    }
    return Column(
      children: [
        header,
        Expanded(
          child: slivers.isEmpty
              ? const SizedBox()
              : SheetReveal(
                  from: SheetRest.peek,
                  to: opensAt,
                  child: CampusSheetScroll(
                    contents: contents,
                    slivers: slivers,
                  ),
                ),
        ),
      ],
    );
  }
}

/// Content that belongs to a taller rest: it fades in on the way there, and
/// cannot be touched or read out before it arrives.
class SheetReveal extends StatelessWidget {
  const SheetReveal({
    super.key,
    required this.from,
    required this.to,
    required this.child,
  });

  final SheetRest from;
  final SheetRest to;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sheet = CampusSheetScope.maybeOf(context);
    if (sheet == null) return child;

    return AnimatedBuilder(
      animation: sheet,
      child: child,
      builder: (context, child) {
        // Most of the fade happens early, before the content is in full view.
        final shown = (sheet.between(from, to) * 1.8).clamp(0.0, 1.0);
        final hidden = sheet.rest.index <= from.index && shown < .9;
        return IgnorePointer(
          ignoring: hidden,
          child: ExcludeSemantics(
            excluding: hidden,
            child: Opacity(opacity: shown, child: child),
          ),
        );
      },
    );
  }
}

/// A scroll view that shares its drag with the sheet: up first opens the sheet
/// and then scrolls, down first scrolls back and then lowers the sheet.
class CampusSheetScroll extends StatefulWidget {
  const CampusSheetScroll({super.key, required this.slivers, this.contents});

  final List<Widget> slivers;

  /// Names what is listed, so its position is kept while a place is open.
  final String? contents;

  @override
  State<CampusSheetScroll> createState() => _CampusSheetScrollState();
}

class _CampusSheetScrollState extends State<CampusSheetScroll> {
  late final sheet = CampusSheetScope.maybeOf(context);
  late final controller = sheet == null
      ? ScrollController()
      : _SheetScrollController(sheet!);

  @override
  void initState() {
    super.initState();
    sheet?.addListener(_rewind);
  }

  /// A list that is closed starts from the top when it is opened again.
  void _rewind() {
    if (!sheet!.beside &&
        sheet!.rest.index <= SheetRest.peek.index &&
        controller.hasClients &&
        controller.offset != 0) {
      controller.jumpTo(0);
    }
  }

  @override
  void dispose() {
    sheet?.removeListener(_rewind);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(
    key: widget.contents == null
        ? null
        : PageStorageKey('campus-list:${widget.contents}'),
    controller: controller,
    physics: const ClampingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    ),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    slivers: widget.slivers,
  );
}

class _SheetScrollController extends ScrollController {
  _SheetScrollController(this.sheet);

  final CampusSheetController sheet;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _SheetScrollPosition(
    physics: physics,
    context: context,
    oldPosition: oldPosition,
    sheet: sheet,
  );
}

class _SheetScrollPosition extends ScrollPositionWithSingleContext {
  _SheetScrollPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    required this.sheet,
  });

  final CampusSheetController sheet;
  bool _moving = false;

  @override
  void applyUserOffset(double delta) {
    if (delta < 0 ? !sheet.atFull : pixels <= minScrollExtent) {
      _moving = true;
      sheet.drag(delta);
    } else {
      super.applyUserOffset(delta);
    }
  }

  @override
  void goBallistic(double velocity) {
    if (!_moving) return super.goBallistic(velocity);

    _moving = false;
    goIdle();
    sheet.settle(velocity);
  }
}

/// Reports the height of its first child and of the whole column after layout.
class _MeasuredHeader extends MultiChildRenderObjectWidget {
  const _MeasuredHeader({required this.onMeasured, required super.children});

  final void Function(double title, double header) onMeasured;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasuredHeader(onMeasured);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderMeasuredHeader renderObject,
  ) => renderObject.onMeasured = onMeasured;
}

class _RenderMeasuredHeader extends RenderFlex {
  _RenderMeasuredHeader(this.onMeasured)
    : super(
        direction: Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        textDirection: TextDirection.ltr,
      );

  void Function(double title, double header) onMeasured;
  (double, double)? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final heights = (firstChild?.size.height ?? 0.0, size.height);
    if (heights == _reported) return;

    _reported = heights;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onMeasured(heights.$1, heights.$2);
    });
  }
}

/// Reports its child's height after layout.
class MeasuredBox extends SingleChildRenderObjectWidget {
  const MeasuredBox({super.key, required this.onMeasured, super.child});

  final ValueChanged<double> onMeasured;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderMeasuredBox(onMeasured);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderMeasuredBox renderObject,
  ) => renderObject.onMeasured = onMeasured;
}

class RenderMeasuredBox extends RenderProxyBox {
  RenderMeasuredBox(this.onMeasured);

  ValueChanged<double> onMeasured;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;

    _reported = height;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onMeasured(height);
    });
  }
}
