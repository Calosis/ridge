import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/personal/free_time.dart';
import '../../data/personal/personal_models.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../schedule/schedule_agenda.dart' show eventPigment;
import 'personal_look.dart';
import 'personal_words.dart';

/// The day an entry lands in, from morning to night: classes printed, the
/// student's own things pencilled, and the new one among them. Tap or drag to
/// move it.
class DayRibbon extends StatefulWidget {
  const DayRibbon({
    super.key,
    required this.day,
    required this.busy,
    required this.from,
    required this.to,
    required this.paint,
    required this.onMove,
  });

  /// A campus date.
  final DateTime day;
  final List<BusyTime> busy;

  /// The new entry, in minutes after midnight.
  final int from;
  final int to;
  final RidgePaint paint;

  /// A new start, on a quarter of an hour.
  final ValueChanged<int> onMove;

  @override
  State<DayRibbon> createState() => _DayRibbonState();
}

class _DayRibbonState extends State<DayRibbon> {
  static const _height = 36.0;

  /// The start and the finger when a drag began.
  ({int from, double x})? _drag;

  int _minutes(DateTime instant) =>
      uctTime(instant).difference(widget.day).inMinutes;

  void _move(double minutes) {
    final length = widget.to - widget.from;
    final latest = math.max(0, 1440 - length);
    final next = math.min(latest, math.max(0, (minutes / 15).round() * 15));
    if (next == widget.from) return;
    HapticFeedback.selectionClick();
    widget.onMove(next);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final busy = [
      for (final other in widget.busy)
        if (_minutes(other.end) > 0 && _minutes(other.start) < 1440) other,
    ];
    // Seven to ten holds nearly every day, so the ribbon rarely changes scale
    // while an entry moves along it.
    var first = 7 * 60, last = 22 * 60;
    for (final (from, to) in [
      (widget.from, widget.to),
      for (final other in busy) (_minutes(other.start), _minutes(other.end)),
    ]) {
      first = math.min(first, math.max(0, from) ~/ 60 * 60);
      last = math.max(last, math.min(1440, (to / 60).ceil() * 60));
    }
    final span = last - first;
    return Semantics(
      label: busy.isEmpty
          ? 'Nothing else on this day'
          : 'Also on this day: ${[for (final other in busy) '${busyWords(other)}, ${busyTimesWords(other)}'].join('; ')}',
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth;
            double x(int minute) =>
                ((minute - first) / span).clamp(0, 1) * width;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) => _move(
                first +
                    details.localPosition.dx / width * span -
                    (widget.to - widget.from) / 2,
              ),
              onHorizontalDragStart: (details) =>
                  _drag = (from: widget.from, x: details.localPosition.dx),
              onHorizontalDragUpdate: (details) {
                final drag = _drag;
                if (drag == null) return;
                _move(
                  drag.from +
                      (details.localPosition.dx - drag.x) / width * span,
                );
              },
              onHorizontalDragEnd: (_) => _drag = null,
              onHorizontalDragCancel: () => _drag = null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: _height,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _HourTicks(
                              first: first,
                              last: last,
                              color: c.line,
                            ),
                          ),
                        ),
                        for (final other in busy)
                          Positioned(
                            left: x(_minutes(other.start)),
                            width: math.max(
                              4,
                              x(_minutes(other.end)) -
                                  x(_minutes(other.start)) -
                                  1,
                            ),
                            top: 7,
                            bottom: 7,
                            child: DecoratedBox(
                              decoration: _face(context, other),
                            ),
                          ),
                        AnimatedPositioned(
                          duration: context.reduceMotion || _drag != null
                              ? Duration.zero
                              : RidgeMotion.standard,
                          curve: RidgeMotion.enter,
                          left: x(widget.from),
                          width: math.max(8, x(widget.to) - x(widget.from)),
                          top: 0,
                          bottom: 0,
                          child: DecoratedBox(
                            decoration: PencilDecoration(
                              paper: Color.alphaBlend(
                                widget.paint.tone.withValues(alpha: .16),
                                c.surface,
                              ).withValues(alpha: .82),
                              tone: widget.paint.tone,
                              strength: .85,
                              reach: 400,
                              radius: RidgeRadius.tag,
                              spacing: 5.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 3),
                  SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(18),
                    child: Stack(
                      children: [
                        for (var hour = 8; hour * 60 < last; hour += 4)
                          if (hour * 60 >= first)
                            Positioned(
                              left: x(hour * 60),
                              child: Text(
                                clockOf(hour * 60),
                                textScaler: MediaQuery.textScalerOf(context)
                                    .clamp(maxScaleFactor: 1.4),
                                style: context.type.micro.copyWith(
                                  color: c.ink3,
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Decoration _face(BuildContext context, BusyTime other) =>
      switch (other.source) {
        final PersonalOccurrence own => PencilDecoration(
          paper: context.rc.surface,
          tone: personalPaint(context, own).tone,
          reach: 400,
          radius: RidgeRadius.tag,
          spacing: 5,
        ),
        final StudentEvent event => ShapeDecoration(
          color: context.rc.coursePaint(eventPigment(event)).solid,
          shape: ridgeShape(RidgeRadius.tag),
        ),
        _ => const BoxDecoration(),
      };
}

class _HourTicks extends CustomPainter {
  const _HourTicks({
    required this.first,
    required this.last,
    required this.color,
  });

  final int first;
  final int last;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 1;
    final middle = size.height / 2;
    canvas.drawLine(Offset(0, middle), Offset(size.width, middle), line);
    for (var minute = first; minute <= last; minute += 60) {
      final x = (minute - first) / (last - first) * size.width;
      final tall = minute % 240 == 0;
      canvas.drawLine(
        Offset(x, tall ? 3 : middle - 4),
        Offset(x, tall ? size.height : middle + 4),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_HourTicks old) =>
      old.first != first || old.last != last || old.color != color;
}
