import 'package:material_ui/material_ui.dart';

import '../../ui/ridge_motion.dart';
import 'day_travel.dart';

/// Swipes from day to day, or week to week, inside the page's own scroll view, so the header can
/// still fold. Only the days on screen are built, and dragging moves their
/// layers without building them again.
class ScheduleDayPager extends StatefulWidget {
  const ScheduleDayPager({
    super.key,
    required this.travel,
    required this.minHeight,
    required this.onLanded,
    required this.ready,
    required this.builder,
  });

  final DayTravel travel;

  /// Fills the screen, so a short day can be swiped anywhere.
  final double minHeight;

  /// A swipe ended on this day. It may be the day it started on.
  final ValueChanged<DateTime> onLanded;

  /// Whether a day is complete when it slides in. Its content then moves with
  /// the finger; anything that loads later makes an entrance.
  final bool Function(DateTime day) ready;
  final Widget Function(DateTime day) builder;

  @override
  State<ScheduleDayPager> createState() => _ScheduleDayPagerState();
}

class _ScheduleDayPagerState extends State<ScheduleDayPager> {
  final _panes = <DateTime, Widget>{};

  /// Pages that arrived complete.
  final _calm = <DateTime>{};
  final _shown = <DateTime>{};
  double _width = 1;

  @override
  void initState() {
    super.initState();
    _shown.add(widget.travel.pageOf(widget.travel.day));
  }

  @override
  void didUpdateWidget(covariant ScheduleDayPager old) {
    super.didUpdateWidget(old);
    _panes.clear();
  }

  Widget _pane(DateTime day) {
    final page = widget.travel.pageOf(day);
    if (_shown.add(page) && widget.ready(day)) _calm.add(page);
    return _panes.putIfAbsent(page, () {
      final content = widget.builder(day);
      return RepaintBoundary(
        child: SizedBox(
          width: double.infinity,
          child: _calm.contains(page)
              ? RidgeMotionScope(active: true, immediate: true, child: content)
              : content,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _width = box.maxWidth;
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        onHorizontalDragStart: (_) => widget.travel.grab(),
        onHorizontalDragUpdate: (details) =>
            widget.travel.drag((details.primaryDelta ?? 0) / _width),
        onHorizontalDragCancel: () => widget.travel.release(0),
        onHorizontalDragEnd: (details) => widget.onLanded(
          widget.travel.release((details.primaryVelocity ?? 0) / _width),
        ),
        // Beside another column, a day must not slide over it.
        child: ClipRect(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: widget.minHeight,
              minWidth: double.infinity,
            ),
            child: ListenableBuilder(
              listenable: widget.travel,
              builder: (context, _) {
                final travel = widget.travel;
                final page = travel.pageOf(travel.day);
                final beside = travel.other;
                // After turning the device, both days can be on one page.
                final other = beside == null || travel.pageOf(beside) == page
                    ? null
                    : beside;
                bool gone(DateTime at) =>
                    at != page && (other == null || at != travel.pageOf(other));
                _panes.removeWhere((at, _) => gone(at));
                _calm.removeWhere(gone);
                _shown.removeWhere(gone);
                return Stack(
                  children: [
                    _slide(travel.day, travel.offset, 1),
                    if (other != null)
                      _slide(
                        other,
                        travel.offset - travel.offset.sign,
                        travel.offset.abs().clamp(0, 1),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    },
  );

  /// The leaving day gives up its height as it goes, so the page never jumps.
  Widget _slide(DateTime day, double offset, double height) => Align(
    key: ValueKey(widget.travel.pageOf(day)),
    alignment: Alignment.topCenter,
    heightFactor: height,
    child: FractionalTranslation(
      translation: Offset(offset, 0),
      child: IgnorePointer(
        ignoring: day != widget.travel.day,
        child: ExcludeSemantics(
          excluding: day != widget.travel.day,
          child: _pane(day),
        ),
      ),
    ),
  );
}
