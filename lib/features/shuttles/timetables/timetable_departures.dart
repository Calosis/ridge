import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';

import '../../../data/shuttles/shuttle_departures.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../next_jammie.dart';
import '../shuttle_components.dart' show textWidth;
import 'day_parts.dart';

/// Short facts on one line, or each on its own where that has no room.
String joinToFit(
  BuildContext context,
  List<String> facts,
  TextStyle style,
  double width, {
  TextScaler? scaler,
}) {
  final line = facts.join(' · ');
  return textWidth(context, line, style, scaler: scaler) <= width
      ? line
      : facts.join('\n');
}

/// Every departure from one stop on one day, as whole times in columns under
/// the part of the day they belong to.
///
/// Gone times fold away and the next bus says so. The trip that is looked at
/// opens right under its time, and that time stays where the finger touched it.
class DayTimes extends StatefulWidget {
  const DayTimes({
    super.key,
    required this.title,
    required this.detail,
    required this.trips,
    required this.now,
    required this.today,
    required this.tripBuilder,
    required this.onSelect,
    this.next,
    this.selected,
    this.first = false,
  });

  final String title;

  /// Nothing but the filters stands above.
  final bool first;

  /// Which day, and whose timetable.
  final List<String> detail;
  final List<JammieTrip> trips;
  final DateTime now;

  /// Whether [trips] are those of today. On another day none has gone.
  final bool today;

  /// Null outside the published dates: nothing there is a promise.
  final JammieTrip? next;

  /// The trip that is open. Null when none is.
  final JammieTrip? selected;

  /// The stops of the open trip.
  final Widget Function(JammieTrip trip) tripBuilder;
  final ValueChanged<JammieTrip> onSelect;

  @override
  State<DayTimes> createState() => _DayTimesState();
}

/// What there is room for: [columns] of times, [gap] apart, with [pad] on both
/// sides of each for the shape behind it.
typedef _Grid = ({
  int columns,
  TextStyle style,
  double time,
  double gap,
  double pad,
});

class _DayTimesState extends State<DayTimes>
    with SingleTickerProviderStateMixin {
  static const _row = 44.0;
  static const _shape = 36.0;

  late final _move = AnimationController(
    vsync: this,
    duration: RidgeMotion.standard,
    value: 1,
  )..addStatusListener(_moved);
  late final _curve = CurvedAnimation(parent: _move, curve: RidgeMotion.curve)
    ..addListener(_follow);

  bool earlier = false;

  /// The trip that folds away while another one opens.
  JammieTrip? leaving;
  GlobalKey _open = GlobalKey();
  GlobalKey _shut = GlobalKey();

  /// While a trip opens: where the page was, how far it goes back for the trip
  /// that closes above the touched time, and where the end of the new one gets
  /// into view.
  ({ScrollPosition page, double from, double back, double top, double bottom})?
  _trail;

  int _columns = 1;

  bool _gone(JammieTrip trip) =>
      widget.today && trip.at.isBefore(shuttleMinute(widget.now));

  /// The page reads the timetable again whenever it is drawn, so [leaving] is
  /// not in [DayTimes.trips] any more.
  bool _isLeaving(JammieTrip trip) => switch (leaving) {
    null => false,
    final leaving =>
      trip.at == leaving.at &&
          trip.departure.column == leaving.departure.column &&
          trip.destination == leaving.destination,
  };

  /// The times on the card, in the parts of the day.
  Map<DayPart, List<JammieTrip>> get _parts {
    final ahead = widget.trips.where((trip) => !_gone(trip)).toList();
    // After the last bus there is nothing else to show.
    return byDayPart(
      earlier || ahead.isEmpty ? widget.trips : ahead,
      (trip) => trip.at,
    );
  }

  /// Which row of the card a trip is in.
  (DayPart, int)? _rowOf(JammieTrip? trip) {
    if (trip == null) return null;
    final part = DayPart.of(trip.at);
    final index =
        _parts[part]?.indexWhere((other) => identical(other, trip)) ?? -1;
    return index < 0 ? null : (part, index ~/ _columns);
  }

  @override
  void initState() {
    super.initState();
    // The student came for a trip further down: have it in view.
    if (widget.selected != null && !identical(widget.selected, widget.next)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _bringIn());
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _move.dispose();
    super.dispose();
  }

  void _bringIn() {
    final box = mounted ? _open.currentContext?.findRenderObject() : null;
    if (box is! RenderBox) return;
    final page = Scrollable.of(context).position;
    final top = _offsetOf(box, 0) - _row - RidgeSpace.s;
    final bottom = math.min(_offsetOf(box, 1) + RidgeSpace.l, top);
    if (page.pixels < bottom || page.pixels > top) {
      page.jumpTo(
        (page.pixels < bottom ? bottom : top).clamp(
          page.minScrollExtent,
          page.maxScrollExtent,
        ),
      );
    }
  }

  /// Where the page has to be for the top (0) or the bottom (1) of [box] to be
  /// at that end of what is in view.
  double _offsetOf(RenderBox box, double alignment) =>
      RenderAbstractViewport.of(box).getOffsetToReveal(box, alignment).offset;

  void _select(BuildContext cell, JammieTrip trip) {
    if (identical(trip, widget.selected)) return;
    final from = _rowOf(widget.selected), to = _rowOf(trip);
    if (from == to) return widget.onSelect(trip);

    final row = cell.findRenderObject()! as RenderBox;
    final page = Scrollable.of(context).position;
    // How much of an open trip stands above the touched time.
    double above(GlobalKey trip, double share) {
      final box = trip.currentContext?.findRenderObject() as RenderBox?;
      return box != null &&
              box.localToGlobal(Offset.zero).dy <
                  row.localToGlobal(Offset.zero).dy
          ? box.size.height * share
          : 0;
    }

    final back =
        above(_open, _curve.value) +
        (leaving == null ? 0 : above(_shut, 1 - _curve.value));
    _trail = (
      page: page,
      from: page.pixels,
      back: back,
      top: _offsetOf(row, 0) - back - RidgeSpace.s,
      bottom:
          _offsetOf(row, 1) -
          back +
          RidgeSpace.l +
          MediaQuery.paddingOf(context).bottom,
    );
    setState(() {
      leaving = from == null ? null : widget.selected;
      _shut = _open;
      _open = GlobalKey();
    });
    widget.onSelect(trip);
    if (context.reduceMotion) {
      _move.value = 1;
      // The new trip has no height before the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow(done: true));
      _moved(AnimationStatus.completed);
    } else {
      _move.forward(from: 0);
    }
  }

  /// Moves the page along with the trip that closes, and just far enough for
  /// all of the one that opens.
  void _follow({bool done = false}) {
    final trail = _trail;
    if (trail == null || !mounted) return;
    // The student has taken over.
    if (trail.page.isScrollingNotifier.value) {
      _trail = null;
      return;
    }
    final t = _curve.value;
    final opening = _open.currentContext?.findRenderObject() as RenderBox?;
    final kept = trail.from - trail.back;
    final height = opening != null && opening.hasSize
        ? opening.size.height
        : 0.0;
    final goal = math.max(kept, math.min(trail.bottom + height, trail.top));
    trail.page.jumpTo(
      (trail.from + (goal - trail.from) * t).clamp(
        trail.page.minScrollExtent,
        math.max(trail.page.minScrollExtent, trail.page.maxScrollExtent),
      ),
    );
    if (done) _trail = null;
  }

  void _moved(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (!context.reduceMotion) _trail = null;
    if (leaving != null) setState(() => leaving = null);
  }

  _Grid _grid(BuildContext context, double width) {
    final room = width - RidgeSpace.l * 2;
    int fit(double time) => math.max(1, ((room + 9) / (time + 9)).floor());
    final times = [for (final trip in widget.trips) trip.at];
    // fact: only its width is measured, which is that of every time
    const any = '00:00';
    var style = RidgeType.figure(19, tabular: true);
    var time = textWidth(context, any, style);
    var columns = dayColumns(times, math.min(5, fit(time)));
    // Six in a row, for a bus every ten minutes, are a little smaller.
    final small = RidgeType.figure(17, tabular: true);
    final narrow = textWidth(context, any, small);
    if (fit(narrow) >= 6 && dayColumns(times, 6) == 6) {
      columns = 6;
      style = small;
      time = narrow;
    }
    final gap = columns == 1
        ? room - time
        : (room - time * columns) / (columns - 1);
    return (
      columns: columns,
      style: style,
      time: time,
      gap: gap,
      pad: (gap / 2 - 1).clamp(4.0, 10.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ahead = widget.trips.where((trip) => !_gone(trip)).length;
    final folds = ahead > 0 && ahead < widget.trips.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) => _heading(context, box.maxWidth, folds),
        ),
        RidgeCard(
          padding: EdgeInsets.zero,
          child: RidgeResize(
            child: LayoutBuilder(
              builder: (context, box) {
                final grid = _grid(context, box.maxWidth);
                _columns = grid.columns;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final MapEntry(key: part, value: trips)
                        in _parts.entries)
                      ..._part(context, part, trips, grid),
                    const SizedBox(height: RidgeSpace.s),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _heading(BuildContext context, double width, bool folds) {
    final action = earlier ? 'Hide earlier times' : 'Earlier times';
    final detail = joinToFit(context, widget.detail, context.type.meta, width);
    // Beside the name of the stop. A long one, or large text, needs the line
    // for itself.
    final room =
        width - textWidth(context, action, context.type.label) - RidgeSpace.m;
    final byTitle =
        textWidth(context, widget.title, context.type.heading) <= room;
    final byDetail = textWidth(context, detail, context.type.meta) <= room;
    void toggle() => setState(() => earlier = !earlier);
    final words = Text(detail, style: context.type.meta);
    final button = RidgeButton(
      label: action,
      variant: RidgeButtonStyle.quiet,
      small: true,
      onPressed: toggle,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RidgeSection(
          widget.title,
          first: widget.first,
          action: folds && byTitle ? action : null,
          onAction: toggle,
        ),
        if (!folds || byTitle)
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.m),
            child: words,
          )
        else if (byDetail)
          Row(
            children: [
              Expanded(child: words),
              button,
            ],
          )
        else ...[
          words,
          button,
        ],
      ],
    );
  }

  List<Widget> _part(
    BuildContext context,
    DayPart part,
    List<JammieTrip> trips,
    _Grid grid,
  ) {
    final rhythm = dayRhythm([for (final trip in trips) trip.at]);
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(RidgeSpace.l, 14, RidgeSpace.l, 2),
        child: Semantics(
          container: true,
          header: true,
          label: [part.label, ?rhythm].join('. '),
          excludeSemantics: true,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: RidgeSpace.m,
            children: [
              Text(part.label, style: context.type.lead),
              if (rhythm != null) Text(rhythm, style: context.type.meta),
            ],
          ),
        ),
      ),
      for (final (index, row) in [
        for (var i = 0; i < trips.length; i += grid.columns)
          trips.sublist(i, math.min(i + grid.columns, trips.length)),
      ].indexed) ...[
        KeyedSubtree(
          key: ValueKey((part, index)),
          child: _times(context, row, grid),
        ),
        for (final trip in row)
          if (identical(trip, widget.selected))
            _panel(context, row, trip, grid, opens: true)
          else if (_isLeaving(trip) &&
              !row.any((other) => identical(other, widget.selected)))
            _panel(context, row, trip, grid, opens: false),
      ],
    ];
  }

  Widget _times(BuildContext context, List<JammieTrip> row, _Grid grid) =>
      Padding(
        padding: EdgeInsets.only(left: RidgeSpace.l - grid.pad),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, trip) in row.indexed)
              SizedBox(
                // All of the way to the next time can be touched.
                width: index == grid.columns - 1
                    ? grid.time + grid.pad * 2
                    : grid.time + grid.gap,
                child: Builder(
                  builder: (cell) => _time(context, cell, trip, grid),
                ),
              ),
          ],
        ),
      );

  Widget _time(
    BuildContext context,
    BuildContext cell,
    JammieTrip trip,
    _Grid grid,
  ) {
    final c = context.rc;
    final gone = _gone(trip);
    // Only today's is the next one from now, and only that is in the sun.
    final next = widget.today && identical(trip, widget.next);
    final open = identical(trip, widget.selected);
    final ink = next
        ? c.onSun
        : open
        ? c.onPrimary
        : gone
        ? c.ink3
        : c.ink;
    final scaler = MediaQuery.textScalerOf(context);
    final shape = math.max(_shape, scaler.scale(19) + 14);
    final face = Container(
      constraints: const BoxConstraints(minHeight: _row),
      padding: EdgeInsets.symmetric(vertical: (_row - _shape) / 2),
      alignment: AlignmentDirectional.topStart,
      child: AnimatedContainer(
        duration: context.motion(RidgeMotion.quick),
        padding: EdgeInsets.symmetric(horizontal: grid.pad),
        decoration: ShapeDecoration(
          color: next ? c.sun : c.primary.withValues(alpha: open ? 1 : 0),
          shape: ridgeShape(RidgeRadius.tile),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: shape,
              child: Center(
                widthFactor: 1,
                child: Text(
                  trip.time,
                  softWrap: false,
                  style: grid.style.copyWith(color: ink),
                ),
              ),
            ),
            if (next)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'Next',
                  style: context.type.micro.copyWith(color: ink, height: 1),
                ),
              ),
          ],
        ),
      ),
    );
    final minutes = jammieMinutes(trip.at, widget.now);
    final label = [
      trip.time,
      if (next) 'next bus',
      if (next) minutes == 0 ? 'due now' : 'in ${_spoken(minutes)}',
      if (gone) 'earlier today',
    ].join(', ');
    if (gone) {
      return Semantics(
        container: true,
        label: label,
        excludeSemantics: true,
        child: face,
      );
    }
    return Semantics(
      container: true,
      selected: open,
      child: RidgePress(
        label: label,
        haptic: true,
        onTap: () => _select(cell, trip),
        child: face,
      ),
    );
  }

  /// The open trip, with its corner at the time it belongs to.
  Widget _panel(
    BuildContext context,
    List<JammieTrip> row,
    JammieTrip trip,
    _Grid grid, {
    required bool opens,
  }) {
    final column = row.indexWhere((other) => identical(other, trip));
    final tip = RidgeSpace.l + grid.time / 2 + column * (grid.time + grid.gap);
    final color = context.rc.canvas;
    return SizeTransition(
      key: ValueKey(opens ? _open : _shut),
      sizeFactor: opens ? _curve : ReverseAnimation(_curve),
      alignment: Alignment.topCenter,
      child: Padding(
        key: opens ? _open : _shut,
        padding: const EdgeInsets.fromLTRB(RidgeSpace.s, 0, RidgeSpace.s, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 9,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: tip - RidgeSpace.s),
                duration: context.reduceMotion
                    ? Duration.zero
                    : RidgeMotion.standard,
                curve: RidgeMotion.curve,
                builder: (context, x, _) => CustomPaint(
                  painter: _TipPainter(x: x, color: color),
                ),
              ),
            ),
            DecoratedBox(
              decoration: ShapeDecoration(
                color: color,
                shape: ridgeShape(RidgeRadius.control),
              ),
              child: RidgeResize(child: widget.tripBuilder(trip)),
            ),
          ],
        ),
      ),
    );
  }
}

/// "20 minutes", "1 hour 5 minutes".
String _spoken(int minutes) {
  String count(int number, String word) =>
      '$number $word${number == 1 ? '' : 's'}';
  return [
    if (minutes >= 60) count(minutes ~/ 60, 'hour'),
    if (minutes % 60 > 0) count(minutes % 60, 'minute'),
  ].join(' ');
}

/// The corner of the open trip that points at its time.
class _TipPainter extends CustomPainter {
  const _TipPainter({required this.x, required this.color});

  final double x;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(x - 12, size.height + 1)
      ..quadraticBezierTo(x - 5, size.height, x - 2, 2.4)
      ..quadraticBezierTo(x, .4, x + 2, 2.4)
      ..quadraticBezierTo(x + 5, size.height, x + 12, size.height + 1)
      ..close(),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(covariant _TipPainter old) =>
      old.x != x || old.color != color;
}
