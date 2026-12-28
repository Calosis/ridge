import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show ViewportOffset;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../core/campus_clock.dart';
import '../../../data/shuttles/shuttle_departures.dart';
import '../../../data/shuttles/shuttle_journeys.dart' show shuttleStopId;
import '../../../data/shuttles/shuttle_timetable.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../next_jammie.dart';
import '../shuttle_components.dart';

/// UCT's whole table, one row per trip. The stop names and the student's own
/// column stay in view, and the next trip is in the sun.
class FullTablePage extends StatefulWidget {
  const FullTablePage({
    super.key,
    required this.table,
    this.route,
    this.stopId,
    this.day,
  });

  final Timetable table;
  final ShuttleRoute? route;
  final String? stopId;

  /// The day being planned. Trips are only marked as gone or next when it is
  /// today and the table applies.
  final DateTime? day;

  @override
  State<FullTablePage> createState() => _FullTablePageState();
}

typedef _Mark = ({TimetableSection section, int row});

class _FullTablePageState extends State<FullTablePage> {
  static const _margin = 12.0;

  ScrollController? controller;
  final across = ScrollController();

  @override
  void dispose() {
    controller?.dispose();
    across.dispose();
    super.dispose();
  }

  /// When the bus is at the student's stop, or first timed anywhere.
  int? _minuteOf(TimetableSection section, List<String> row) {
    int? first;
    for (final column in section.stopColumns) {
      if (column >= row.length || !isDeparture(row[column])) continue;
      final parts = row[column].split(':').map(int.parse).toList();
      final minute = parts[0] * 60 + parts[1];
      if (shuttleStopId(section.headers[column]) == widget.stopId) {
        return minute;
      }
      first ??= minute;
    }
    return first;
  }

  void _slide(double by) {
    final to = (across.offset + by).clamp(0.0, across.position.maxScrollExtent);
    if (context.reduceMotion) {
      across.jumpTo(to);
    } else {
      unawaited(
        across.animateTo(
          to,
          duration: RidgeMotion.standard,
          curve: RidgeMotion.curve,
        ),
      );
    }
  }

  bool _serves(TimetableSection section) => section.stopColumns.any(
    (column) => shuttleStopId(section.headers[column]) == widget.stopId,
  );

  _Mark? _next(int minute) {
    _Mark? best;
    int? soonest;
    for (final section in widget.table.sections) {
      if (widget.stopId != null && !_serves(section)) continue;
      for (final (index, row) in section.rows.indexed) {
        final at = _minuteOf(section, row);
        if (at != null && at >= minute && (soonest == null || at < soonest)) {
          soonest = at;
          best = (section: section, row: index);
        }
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final day = widget.day;
    final route = widget.route;
    final live =
        day != null &&
        shuttleDay(day) == shuttleDay(now) &&
        (route == null || jammieRunsInPeriod(route, day));
    final minute = live ? now.hour * 60 + now.minute : null;
    final next = minute == null ? null : _next(minute);
    final paint = route == null ? null : jammiePaint(context, route.number);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6);
    final rowHeight = math.max(44.0, scaler.scale(17) + 24);
    final width = MediaQuery.sizeOf(context).width;
    final columns = widget.table.sections
        .map((section) => section.stopColumns.length)
        .fold(1, math.max);
    final least = scaler.scale(78);
    final room = width - _margin * 2;
    final wide = columns * least > room;
    // Where the table is wider than the page a column is cut in half at the
    // edge, so it is plain that there is more to the side.
    final column = wide
        ? room / (math.max(1, (room / least - .5).floor()) + .5)
        // Lines up with the page's title until the columns would drift apart.
        : math.min(
            math.min(room, RidgeSpace.maxWide - RidgeSpace.gutter * 2) /
                columns,
            190.0,
          );
    final tableWidth = columns * column;
    final overflow = tableWidth + _margin * 2 - width;
    final side = math.max(_margin, (width - tableWidth) / 2);

    final headings = [
      for (final section in widget.table.sections)
        _headingHeight(context, section, column, scaler),
    ];
    // Opens with the next trip in view, a couple of rows below the headings.
    controller ??= ScrollController(
      initialScrollOffset: next == null
          ? 0
          : _offsetOf(next, headings, rowHeight),
    );

    Widget page(ViewportOffset? shift) => RidgePage(
      title: 'Full timetable',
      subtitle: [
        ?route?.name,
        widget.table.label,
        if (wide) 'Swipe sideways for all $columns stops',
      ].join(' · '),
      paint: paint,
      seed: route?.number,
      maxWidth: RidgeSpace.maxWide,
      actions: [
        if (shift != null)
          for (final (icon, label, by) in [
            (PhosphorIconsBold.caretLeft, 'Earlier stops', -column * 2),
            (PhosphorIconsBold.caretRight, 'Later stops', column * 2),
          ])
            ListenableBuilder(
              listenable: shift,
              builder: (context, _) => JammieAction(
                icon: icon,
                label: label,
                paint: paint,
                onTap: (by < 0 ? shift.pixels > 1 : shift.pixels < overflow - 1)
                    ? () => _slide(by)
                    : null,
              ),
            ),
      ],
      controller: controller,
      slivers: [
        for (final (index, section) in widget.table.sections.indexed)
          SliverMainAxisGroup(
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: _HeadingDelegate(
                  height: headings[index],
                  child: _shifted(
                    section,
                    shift: shift,
                    side: side,
                    column: column,
                    cell: (index) => _headingCell(
                      context,
                      section,
                      index,
                      column: column,
                      scaler: scaler,
                      paint: paint,
                    ),
                  ),
                ),
              ),
              SliverFixedExtentList.builder(
                itemExtent: rowHeight,
                itemCount: section.rows.length,
                itemBuilder: (context, row) => _row(
                  context,
                  section,
                  section.rows[row],
                  shift: shift,
                  column: column,
                  side: side,
                  scaler: scaler,
                  paint: paint,
                  next: next?.section == section && next?.row == row,
                  gone:
                      minute != null &&
                      (_minuteOf(section, section.rows[row]) ?? minute) <
                          minute,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: RidgeSpace.xl)),
            ],
          ),
      ],
    );

    if (!wide) return page(null);
    return Scrollable(
      controller: across,
      axisDirection: AxisDirection.right,
      viewportBuilder: (context, offset) => LayoutBuilder(
        builder: (context, box) {
          offset
            ..applyViewportDimension(box.maxWidth)
            ..applyContentDimensions(0, overflow);
          return page(offset);
        },
      ),
    );
  }

  double _offsetOf(_Mark mark, List<double> headings, double rowHeight) {
    var y = 0.0;
    for (final (index, section) in widget.table.sections.indexed) {
      if (section == mark.section) {
        return math.max(0, y + (mark.row - 2) * rowHeight);
      }
      y += headings[index] + section.rows.length * rowHeight + RidgeSpace.xl;
    }
    return 0;
  }

  String _name(TimetableSection section, int column) =>
      shuttleStopName(section.headers[column]);

  bool _mine(TimetableSection section, int column) =>
      shuttleStopId(section.headers[column]) == widget.stopId;

  double _headingHeight(
    BuildContext context,
    TimetableSection section,
    double column,
    TextScaler scaler,
  ) {
    var height = 0.0;
    for (final index in section.stopColumns) {
      final painter = TextPainter(
        text: TextSpan(text: _name(section, index), style: context.type.micro),
        textAlign: TextAlign.center,
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 4,
      )..layout(maxWidth: column - 10);
      height = math.max(height, painter.height);
      painter.dispose();
    }
    return height + 22;
  }

  /// One line of cells that moves sideways, with the student's column held in
  /// view.
  Widget _shifted(
    TimetableSection section, {
    required ViewportOffset? shift,
    required double side,
    required double column,
    required Widget Function(int index) cell,
  }) {
    final columns = section.stopColumns;
    final mine = columns.indexWhere((index) => _mine(section, index));
    return _Shift(
      offset: shift,
      margin: _margin,
      keep: mine < 0
          ? null
          : (
              at: side + mine * column,
              width: column,
              child: cell(columns[mine]),
            ),
      child: Padding(
        padding: EdgeInsets.only(left: side),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final index in columns) cell(index)],
        ),
      ),
    );
  }

  Widget _headingCell(
    BuildContext context,
    TimetableSection section,
    int index, {
    required double column,
    required TextScaler scaler,
    required RidgePaint? paint,
  }) => Container(
    width: column,
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 5),
    color: _mine(section, index) ? paint?.wash : null,
    child: Text(
      _name(section, index),
      textAlign: TextAlign.center,
      textScaler: scaler,
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: context.type.micro.copyWith(
        color: _mine(section, index) ? paint?.tone : context.rc.ink,
      ),
    ),
  );

  Widget _row(
    BuildContext context,
    TimetableSection section,
    List<String> row, {
    required ViewportOffset? shift,
    required double column,
    required double side,
    required TextScaler scaler,
    required RidgePaint? paint,
    required bool next,
    required bool gone,
  }) {
    final c = context.rc;
    final label = [
      if (next) 'Next trip',
      if (gone) 'Earlier today',
      for (final index in section.stopColumns)
        if (index < row.length && row[index].isNotEmpty)
          '${_name(section, index)} ${row[index]}',
    ].join(', ');
    bool timed(int index) => index < row.length && isDeparture(row[index]);
    // Says what the sun means, where the student looks.
    final said = !next
        ? null
        : section.stopColumns
                  .where((index) => _mine(section, index) && timed(index))
                  .firstOrNull ??
              section.stopColumns.where(timed).firstOrNull;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: _shifted(
        section,
        shift: shift,
        side: side,
        column: column,
        cell: (index) => Container(
          width: column,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: next
                ? c.sun
                : _mine(section, index)
                ? paint?.wash
                : null,
            border: Border(
              bottom: BorderSide(color: c.line.withValues(alpha: .7)),
            ),
          ),
          child: _cell(
            context,
            index < row.length ? row[index] : '',
            word: index == said ? 'Next' : null,
            scaler: scaler,
            color: next
                ? c.onSun
                : gone
                ? c.ink3
                : c.ink,
          ),
        ),
      ),
    );
  }

  Widget _cell(
    BuildContext context,
    String value, {
    required String? word,
    required TextScaler scaler,
    required Color color,
  }) {
    final timed = isDeparture(value);
    final text = Text(
      timed
          ? value.padLeft(5, '0')
          : value.isEmpty
          ? '–'
          : value,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      textScaler: scaler,
      style: timed
          ? RidgeType.figure(17, color: color, tabular: true)
          : context.type.micro.copyWith(color: color),
    );
    if (word == null) return text;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        children: [
          text,
          Text(
            word,
            textScaler: scaler,
            style: context.type.micro.copyWith(color: color, height: 1.1),
          ),
        ],
      ),
    );
  }
}

/// Moves its child with the sideways scroll, so every heading and row travels
/// together while the page scrolls up and down as usual. [keep] travels too,
/// but stops at the edge of the page instead of leaving it.
class _Shift extends StatelessWidget {
  const _Shift({
    required this.offset,
    required this.margin,
    required this.keep,
    required this.child,
  });

  final ViewportOffset? offset;
  final double margin;
  final ({double at, double width, Widget child})? keep;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final offset = this.offset;
    if (offset == null) return child;

    final room = MediaQuery.sizeOf(context).width;
    Widget moving(Widget child, double Function(double pixels) left) =>
        OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: 0,
          maxWidth: double.infinity,
          child: AnimatedBuilder(
            animation: offset,
            child: child,
            builder: (context, child) => Transform.translate(
              offset: Offset(left(offset.pixels), 0),
              child: child,
            ),
          ),
        );
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          moving(child, (pixels) => -pixels),
          if (keep case final keep?)
            moving(
              DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: Border.symmetric(
                    vertical: BorderSide(color: context.rc.line),
                  ),
                ),
                child: keep.child,
              ),
              (pixels) => (keep.at - pixels).clamp(
                margin,
                math.max(margin, room - margin - keep.width),
              ),
            ),
        ],
      ),
    );
  }
}

class _HeadingDelegate extends SliverPersistentHeaderDelegate {
  const _HeadingDelegate({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) =>
      ColoredBox(
        color: context.rc.canvas,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: context.rc.ink3)),
          ),
          child: child,
        ),
      );

  @override
  bool shouldRebuild(covariant _HeadingDelegate old) => true;
}
