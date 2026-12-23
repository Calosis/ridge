import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/campus_clock.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../personal/personal_look.dart';
import 'event_paint.dart';
import 'schedule_agenda.dart';

/// The whole week against the clock, for screens wide enough to read it. The
/// week strip above heads the columns.
class ScheduleWeekGrid extends StatelessWidget {
  const ScheduleWeekGrid({
    super.key,
    required this.monday,
    required this.now,
    required this.selected,
    required this.eventsOn,
    required this.height,
    required this.onOpen,
    this.onAdd,
    this.holidayOn,
  });

  /// The public holiday on a day, by name.
  final String? Function(DateTime day)? holidayOn;

  /// Puts something at a free time that was tapped, given as campus times.
  final Future<void> Function(DateTime start, DateTime end)? onAdd;
  final DateTime monday;

  /// Campus time.
  final DateTime now;

  /// The day chosen on the strip.
  final DateTime selected;
  final List<StudentEvent> Function(DateTime day) eventsOn;

  /// The room on screen. A week that needs more scrolls.
  final double height;
  final ValueChanged<StudentEvent> onOpen;

  /// Width of the hours beside the columns.
  static double axisOf(BuildContext context) =>
      14 + MediaQuery.textScalerOf(context).scale(38);

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final days = [for (var i = 0; i < 7; i++) monday.add(Duration(days: i))];
    final agendas = [for (final day in days) DayAgenda(eventsOn(day))];
    final stops = agendas.expand((agenda) => agenda.stops);
    // Office hours at least, so that two weeks can be compared.
    var first = 8, last = 17;
    for (final stop in stops) {
      first = math.min(first, stop.start.hour);
      final end = stop.end;
      last = math.max(
        last,
        dateOnly(end) != dateOnly(stop.start)
            ? 24
            : end.hour + (end.minute > 0 ? 1 : 0),
      );
    }
    final hours = last - first;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final hour = (height / hours).clamp(62.0 * scale, 96.0 * scale);
    final axis = axisOf(context);
    final today = dateOnly(now);
    final column = days.indexOf(today);
    double at(DateTime time, DateTime day) =>
        (time.difference(day).inMinutes / 60 - first).clamp(0, hours) * hour;
    final present = column < 0 ? null : at(now, today);
    final visible =
        present != null &&
        now.hour >= first &&
        now.isBefore(today.add(Duration(hours: last)));
    final holidays = [for (final day in days) holidayOn?.call(day)];
    final allDay =
        agendas.any((agenda) => agenda.allDay.isNotEmpty) ||
        holidays.any((name) => name != null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (allDay)
          Padding(
            padding: EdgeInsets.only(left: axis, bottom: RidgeSpace.s),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (index, agenda) in agendas.indexed)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (holidays[index] case final name?)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
                            child: Text(
                              name,
                              textAlign: TextAlign.center,
                              style: context.type.micro.copyWith(color: c.ink2),
                            ),
                          ),
                        for (final event in agenda.allDay)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(3, 0, 3, 4),
                            child: _Block(
                              event: event,
                              now: now,
                              height: null,
                              onTap: () => onOpen(event),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        SizedBox(
          height: hours * hour + 10,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ExcludeSemantics(
                  child: CustomPaint(
                    painter: _HoursPainter(
                      hours: hours,
                      hour: hour,
                      axis: axis,
                      line: c.line,
                      column: days.indexOf(selected),
                      wash: context.isNight
                          ? c.surface
                          : c.sunk.withValues(alpha: .6),
                    ),
                  ),
                ),
              ),
              for (var i = 0; i <= hours; i++)
                if (!visible || (present - i * hour).abs() > 18 * scale)
                  Positioned(
                    left: 0,
                    top: i * hour,
                    width: axis - 10,
                    child: FractionalTranslation(
                      translation: const Offset(0, -.5),
                      child: Text(
                        '${'${first + i}'.padLeft(2, '0')}:00',
                        style: context.type.code.copyWith(color: c.ink3),
                      ),
                    ),
                  ),
              Positioned.fill(
                left: axis,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, day) in days.indexed)
                      Expanded(
                        child: _DayColumn(
                          day: day,
                          agenda: agendas[index],
                          now: now,
                          first: first,
                          hours: hours,
                          hour: hour,
                          present: visible && index == column ? present : null,
                          onOpen: onOpen,
                          onAdd: onAdd,
                        ),
                      ),
                  ],
                ),
              ),
              if (visible)
                Positioned(
                  left: 0,
                  top: present,
                  child: FractionalTranslation(
                    translation: const Offset(-.08, -.5),
                    child: Semantics(
                      label: 'Now, ${clockTime(now)}',
                      excludeSemantics: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: ShapeDecoration(
                          color: c.sun,
                          shape: ridgeShape(RidgeRadius.tag),
                        ),
                        child: Text(
                          clockTime(now),
                          style: context.type.code.copyWith(color: c.onSun),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One day. An empty stretch of it can be tapped to put something there.
class _DayColumn extends StatefulWidget {
  const _DayColumn({
    required this.day,
    required this.agenda,
    required this.now,
    required this.first,
    required this.hours,
    required this.hour,
    required this.present,
    required this.onOpen,
    required this.onAdd,
  });

  final DateTime day;
  final DayAgenda agenda;
  final DateTime now;

  /// The hour at the top, how many there are, and how tall each one is.
  final int first;
  final int hours;
  final double hour;

  /// Where now is, on today.
  final double? present;
  final ValueChanged<StudentEvent> onOpen;
  final Future<void> Function(DateTime start, DateTime end)? onAdd;

  @override
  State<_DayColumn> createState() => _DayColumnState();
}

class _DayColumnState extends State<_DayColumn> {
  /// The time being filled in, until its sheet closes.
  ({DateTime start, DateTime end})? _slot;

  double _at(DateTime time) =>
      (time.difference(widget.day).inMinutes / 60 - widget.first).clamp(
        0,
        widget.hours,
      ) *
      widget.hour;

  /// An hour from the half hour that was tapped, or what is free of it.
  ({DateTime start, DateTime end}) _free(double y) {
    final tapped = widget.day.add(
      Duration(minutes: ((widget.first + y / widget.hour) * 60).floor()),
    );
    final half = widget.day.add(
      Duration(minutes: tapped.difference(widget.day).inMinutes ~/ 30 * 30),
    );
    var start = half, end = half.add(const Duration(hours: 1));
    for (final stop in widget.agenda.stops) {
      if (!stop.end.isAfter(tapped) && stop.end.isAfter(start)) {
        start = stop.end;
        end = start.add(const Duration(hours: 1));
      }
    }
    for (final stop in widget.agenda.stops) {
      if (stop.start.isAfter(tapped) && stop.start.isBefore(end)) {
        end = stop.start;
      }
    }
    return (start: start, end: end);
  }

  Future<void> _add(double y) async {
    final slot = _free(y);
    setState(() => _slot = slot);
    try {
      await widget.onAdd!(slot.start, slot.end);
    } finally {
      if (mounted) setState(() => _slot = null);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Stack(
      clipBehavior: Clip.none,
      children: [
        // Behind the classes, so it never strikes through one. The class that
        // is on carries the sun itself.
        if (widget.present case final present?)
          Positioned(
            left: 0,
            right: 0,
            top: present - 1,
            child: Container(height: 2, color: context.rc.sun),
          ),
        if (widget.onAdd != null)
          Positioned.fill(
            // Screen readers add with the button, which asks for the time.
            child: GestureDetector(
              key: ValueKey('schedule-slots-${widget.day.weekday}'),
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapUp: (details) => _add(details.localPosition.dy),
            ),
          ),
        if (_slot case final slot?)
          Positioned(
            left: 3,
            right: 3,
            top: _at(slot.start) + 1,
            height: _at(slot.end) - _at(slot.start) - 2,
            child: IgnorePointer(child: _Slot(start: slot.start)),
          ),
        for (final stop in widget.agenda.stops) ..._stop(stop, box.maxWidth),
      ],
    ),
  );

  /// Overlapping events share the column: each takes the first lane that is
  /// free by the time it starts.
  Iterable<Widget> _stop(AgendaStop stop, double width) {
    final shortest = 38 * MediaQuery.textScalerOf(context).scale(1);
    final ends = <double>[];
    final placed = <({StudentEvent event, int lane, double top, double end})>[];
    for (final event in stop.events) {
      final top = _at(uctTime(event.start!));
      final end = math.max(
        top + shortest,
        eventLength(event) == null ? top : _at(uctTime(event.end!)),
      );
      var lane = ends.indexWhere((taken) => taken <= top + .5);
      if (lane < 0) {
        lane = ends.length;
        ends.add(end);
      } else {
        ends[lane] = end;
      }
      placed.add((event: event, lane: lane, top: top, end: end));
    }
    final share = (width - 4) / ends.length;
    return [
      for (final (:event, :lane, :top, :end) in placed)
        Positioned(
          left: 2 + lane * share + 1,
          width: share - 2,
          top: top + 1,
          height: end - top - 2,
          child: _Block(
            event: event,
            now: widget.now,
            height: end - top - 2,
            onTap: () => widget.onOpen(event),
          ),
        ),
    ];
  }
}

/// Where the entry being written will go.
class _Slot extends StatelessWidget {
  const _Slot({required this.start});

  final DateTime start;

  @override
  Widget build(BuildContext context) => RidgeEntrance(
    child: Container(
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.fromLTRB(9, 5, 4, 0),
      clipBehavior: Clip.hardEdge,
      decoration: ShapeDecoration(
        color: context.rc.surface,
        shape: ridgeShape(
          RidgeRadius.tile,
          side: BorderSide(color: context.rc.link, width: 1.6),
        ),
      ),
      child: Text(
        clockTime(start),
        maxLines: 1,
        softWrap: false,
        style: context.type.label.copyWith(
          color: context.rc.link,
          height: 1.15,
        ),
      ),
    ),
  );
}

class _Block extends StatelessWidget {
  const _Block({
    required this.event,
    required this.now,
    required this.height,
    required this.onTap,
  });

  final StudentEvent event;
  final DateTime now;

  /// Null for an all-day event, which is as tall as its words.
  final double? height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final paint = eventPaint(context, event);
    final exam = isExam(event);
    final own = event is OwnEvent;
    final kind = eventKind(event);
    final start = uctTime(event.start!);
    final end = event.allDay
        ? start.add(const Duration(days: 1))
        : eventLength(event) == null
        ? null
        : uctTime(event.end!);
    final past = ridgeClassPhase(start, end, now) == RidgeClassPhase.past;
    // All-day events are the background of a day, not a place to be.
    final quiet = past || event.allDay;
    // Pencil on paper is written on in ink, printed pigment in its own colour.
    final ink = own
        ? (past ? c.ink2 : c.ink)
        : quiet
        ? (past ? c.ink2 : paint.tone)
        : paint.onSolid;
    final ink2 = quiet || own ? c.ink2 : paint.onSolid2;
    final venue = eventVenue(event);
    final code = event.courseCode;
    final name = eventTitle(event);
    // The code is short enough for every cell. Its name goes where it fits.
    final title = exam && code.isNotEmpty
        ? '$code exam'
        : kind != null && code.isNotEmpty
        ? code
        : name;
    final small = context.type.micro.copyWith(color: ink2);
    final strong = context.type.label.copyWith(color: ink, height: 1.15);
    final height = this.height;
    final live =
        height != null &&
        end != null &&
        ridgeClassPhase(start, end, now) == RidgeClassPhase.now;
    return RidgePress(
      depth: .97,
      focusRadius: RidgeRadius.tile,
      label: [
        title,
        if (own) 'added by you',
        if (!title.contains(name)) name,
        if (kind != null && !title.contains(kind)) kind,
        campusDate(start),
        event.allDay ? 'all day' : eventTimes(event),
        if (venue.isNotEmpty) venue,
      ].join(', '),
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            height: height,
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: own
                ? pencilBlock(context, paint, past: past)
                : ShapeDecoration(
                    color: quiet ? paint.wash : paint.solid,
                    shape: ridgeShape(RidgeRadius.tile),
                  ),
            child: LayoutBuilder(
              builder: (context, box) => _Lines(
                width: box.maxWidth,
                height: height == null ? double.infinity : box.maxHeight,
                named: name == title
                    ? null
                    : [
                        (name, strong, 3),
                        if (venue.isNotEmpty) (venue, small, 2),
                        ([title, ?kind].join(' · '), small, 1),
                      ],
                lines: [
                  (title, strong, 2),
                  if (venue.isNotEmpty) (venue, small, 3),
                  if (kind != null && !exam) (kind, small, 1),
                ],
              ),
            ),
          ),
          if (live)
            Positioned(
              left: -5,
              top:
                  (height *
                          now.difference(start).inSeconds /
                          end.difference(start).inSeconds)
                      .clamp(5, height - 5) -
                  5,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: c.sun,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: c.sun.withValues(alpha: .35),
                      spreadRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

typedef _Line = (String text, TextStyle style, int most);

/// As many whole lines as fit, the most important first. Nothing is cut
/// through the middle; the rest is one tap away.
class _Lines extends StatelessWidget {
  const _Lines({
    required this.width,
    required this.height,
    required this.lines,
    this.named,
  });

  final double width;
  final double height;
  final List<_Line> lines;

  /// Shown instead when all of it fits.
  final List<_Line>? named;

  @override
  Widget build(BuildContext context) {
    final side = width < 80 ? 5.0 : 9.0;
    final room = width - side - 4;
    if (room <= 0) return const SizedBox.shrink();

    final named = this.named == null
        ? null
        : _fit(context, this.named!, room, whole: true);
    return Padding(
      padding: EdgeInsets.only(left: side, right: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: named ?? _fit(context, lines, room)!,
      ),
    );
  }

  /// Null when [whole] is asked for and something would be left out.
  List<Widget>? _fit(
    BuildContext context,
    List<_Line> lines,
    double room, {
    bool whole = false,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    var left = height;
    final shown = <Widget>[];
    for (final (text, style, most) in lines) {
      // A course code stays one word, however narrow its lane.
      final word = !text.contains(' ');
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: word ? 1 : most,
      )..layout(maxWidth: word ? double.infinity : room);
      final line = painter.preferredLineHeight;
      final needed = painter.computeLineMetrics().length;
      final cut =
          painter.didExceedMaxLines ||
          painter.minIntrinsicWidth > room && whole;
      painter.dispose();
      final fits = left.isFinite ? (left / line + .05).floor() : needed;
      if (whole && (cut || fits < needed)) return null;
      if (fits < 1 && shown.isNotEmpty) break;

      final count = needed.clamp(1, fits < 1 ? 1 : fits);
      left -= count * line;
      final words = Text(
        text,
        maxLines: count,
        softWrap: !word,
        overflow: word ? null : TextOverflow.ellipsis,
        style: style,
      );
      shown.add(word ? FittedBox(fit: BoxFit.scaleDown, child: words) : words);
    }
    return shown;
  }
}

class _HoursPainter extends CustomPainter {
  const _HoursPainter({
    required this.hours,
    required this.hour,
    required this.axis,
    required this.line,
    required this.column,
    required this.wash,
  });

  final int hours;
  final double hour;
  final double axis;
  final Color line;

  /// The selected day's column.
  final int column;
  final Color wash;

  @override
  void paint(Canvas canvas, Size size) {
    final width = (size.width - axis) / 7;
    if (column >= 0) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          axis + width * column,
          -6,
          axis + width * (column + 1),
          hours * hour + 6,
          const Radius.circular(RidgeRadius.control),
        ),
        Paint()..color = wash,
      );
    }
    final paint = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (var i = 0; i <= hours; i++) {
      canvas.drawLine(
        Offset(axis, i * hour),
        Offset(size.width, i * hour),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HoursPainter old) =>
      old.hours != hours ||
      old.hour != hour ||
      old.axis != axis ||
      old.line != line ||
      old.column != column ||
      old.wash != wash;
}
