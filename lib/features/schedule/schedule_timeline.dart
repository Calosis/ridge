import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/calendar_reminders.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../exams/exam_widgets.dart';
import '../personal/personal_look.dart';
import 'event_paint.dart';
import 'find_venue.dart';
import 'schedule_agenda.dart';
import 'schedule_event_sheet.dart';

/// A day in the order it happens: every event on a sheet of its own that starts
/// with its time, and the free time between them.
///
/// What is on now is the only one painted. On a phone it is a card with the way
/// to the venue, and so is the next one. Beside a panel that already shows that
/// class, every event is a row and [selected] marks the one in the panel.
class ScheduleTimeline extends StatelessWidget {
  const ScheduleTimeline({
    super.key,
    required this.events,
    required this.date,
    required this.now,
    this.store,
    this.reminders,
    this.onOpen,
    this.cards = true,
    this.selected,
    this.complete = true,
    this.onAdd,
  });

  /// Whether [events] is everything there is on this day. Time between them is
  /// called free only then.
  final bool complete;

  /// Puts something in the free time between these campus times.
  final void Function(DateTime start, DateTime end)? onAdd;

  final List<StudentEvent> events;

  /// Opens the event's sheet when omitted.
  final ValueChanged<StudentEvent>? onOpen;

  /// Makes a card of the class that matters most now, and of exams.
  final bool cards;

  /// The [eventId] of the event shown beside the agenda.
  final String? selected;

  /// The campus date on show.
  final DateTime date;

  /// Campus time.
  final DateTime now;
  final CampusStore? store;
  final CalendarReminders? reminders;

  bool _isNow(StudentEvent event) =>
      _phase(event) == RidgeClassPhase.now && dateOnly(now) == date;

  RidgeClassPhase _phase(StudentEvent event) => ridgeClassPhase(
    uctTime(event.start!),
    eventLength(event) == null ? null : uctTime(event.end!),
    now,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => _build(context, _Columns.of(context, box)),
  );

  Widget _build(BuildContext context, _Columns columns) {
    final agenda = DayAgenda(events);
    final today = dateOnly(now) == date;
    final live = agenda.stops.any((stop) => stop.events.any(_isNow));
    final next = today && !live
        ? agenda.stops
              .where(
                (stop) => stop.events.any(
                  (e) => _phase(e) == RidgeClassPhase.upcoming,
                ),
              )
              .firstOrNull
        : null;
    final children = <Widget>[
      if (agenda.allDay.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: RidgeSpace.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RidgeSpace.s,
            children: [
              for (final event in agenda.allDay) _row(context, event, columns),
            ],
          ),
        ),
    ];
    for (var i = 0; i < agenda.stops.length; i++) {
      final stop = agenda.stops[i];
      if (i == 0) {
        if (today && now.isBefore(stop.start)) {
          children.add(
            const Padding(
              padding: EdgeInsets.only(bottom: RidgeSpace.m),
              child: _NowLine(),
            ),
          );
        }
      } else {
        final from = agenda.stops[i - 1].end;
        final present =
            today && !now.isBefore(from) && now.isBefore(stop.start);
        final add = onAdd;
        children.add(
          _Gap(
            columns: columns,
            from: from,
            until: stop.start,
            known: complete,
            present: present,
            onAdd: add == null || !now.isBefore(from)
                ? null
                : () => add(from, stop.start),
          ),
        );
      }
      children.add(_stop(context, stop, columns, next: stop == next));
    }
    if (today &&
        agenda.stops.isNotEmpty &&
        !now.isBefore(agenda.stops.last.end) &&
        !live) {
      children.add(
        const Padding(
          padding: EdgeInsets.only(top: RidgeSpace.m),
          child: _NowLine(),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (order, child) in children.indexed)
          RidgeEntrance(replay: date, order: order, child: child),
      ],
    );
  }

  /// One event, or several that overlap.
  Widget _stop(
    BuildContext context,
    AgendaStop stop,
    _Columns columns, {
    required bool next,
  }) {
    if (stop.events.length == 1) {
      return _event(context, stop.events.single, columns, next: next);
    }

    DateTime end(StudentEvent event) =>
        uctTime(eventLength(event) == null ? event.start! : event.end!);
    var until = end(stop.events.first);
    final children = <Widget>[];
    for (final (index, event) in stop.events.indexed) {
      if (index > 0) {
        // How long both are on, when their ends are known.
        final own = end(event), start = uctTime(event.start!);
        final both = own.isBefore(until) ? own : until;
        final shared = both.difference(start);
        if (own.isAfter(until)) until = own;
        children.add(
          _Between(
            columns: columns,
            icon: PhosphorIconsDuotone.stack,
            color: context.rc.kelp,
            title: shared.inMinutes > 0
                ? '${spanLabel(shared)} overlap'
                : 'Overlap',
            times: shared.inMinutes > 0
                ? '${clockTime(start)} to ${clockTime(both)}'
                : null,
          ),
        );
      }
      children.add(_event(context, event, columns, next: next));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _event(
    BuildContext context,
    StudentEvent event,
    _Columns columns, {
    required bool next,
  }) {
    if (!cards) return _row(context, event, columns);
    if (isExam(event)) {
      return ExamCard(
        event: event,
        store: store,
        dated: false,
        note: store == null ? null : examNote(store!.examSync, event, now),
        onTap: () => _open(context, event),
      );
    }
    return _isNow(event) || next
        ? _card(context, event)
        : _row(context, event, columns);
  }

  Widget _card(BuildContext context, StudentEvent event) {
    final campus = store;
    final own = event is OwnEvent;
    final venue = eventVenue(event);
    return RidgeClassCard(
      key: _keyOf(event),
      title: eventTitle(event),
      detail: _detail(event),
      start: uctTime(event.start!),
      end: eventLength(event) == null ? null : uctTime(event.end!),
      now: now,
      paint: eventPaint(context, event),
      mark: _Mark(event, size: 40),
      venue: venue,
      // The student knows where their own things are; UCT has to say.
      venueFallback: own ? null : 'No venue listed',
      onVenue: campus == null || own
          ? null
          : () => findVenue(context, campus, event.location),
      onTap: () => _open(context, event),
    );
  }

  Widget _row(BuildContext context, StudentEvent event, _Columns columns) =>
      _Row(
        key: _keyOf(event),
        event: event,
        detail: _detail(event),
        columns: columns,
        now: now,
        phase: event.allDay || event.start == null
            ? RidgeClassPhase.upcoming
            : _phase(event),
        selected: selected == eventId(event),
        onTap: () => _open(context, event),
      );

  static ValueKey<String> _keyOf(StudentEvent event) =>
      ValueKey('schedule-row-${eventId(event)}');

  static String? _detail(StudentEvent event) {
    final parts = [
      ?eventReference(event),
      if (!event.allDay) ?eventLength(event),
      if (event is OwnEvent && event.item.repeats) 'every week',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  void _open(BuildContext context, StudentEvent event) {
    if (onOpen case final open?) {
      open(event);
    } else if (isExam(event)) {
      showExamDetail(context, event, store: store);
    } else {
      showEventDetail(context, event, store: store, reminders: reminders);
    }
  }
}

/// Where the times and the words sit on every sheet.
class _Columns {
  const _Columns({required this.time, required this.stacked});

  factory _Columns.of(BuildContext context, BoxConstraints box) {
    final scaler = MediaQuery.textScalerOf(context);
    return _Columns(
      time: math.max(54, 54 * scaler.scale(19) / 19),
      // Large text or a narrow column: beside the times, whole words would not
      // fit, so the times go above them.
      stacked: box.maxWidth / (scaler.scale(16) / 16) < 268,
    );
  }

  static const _edge = 16.0;
  static const _between = RidgeSpace.m;

  final double time;
  final bool stacked;
}

/// One event on its sheet: when, what and where, and whose it is.
class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.event,
    required this.detail,
    required this.columns,
    required this.now,
    required this.phase,
    required this.selected,
    required this.onTap,
  });

  final StudentEvent event;
  final String? detail;
  final _Columns columns;

  /// Campus time.
  final DateTime now;
  final RidgeClassPhase phase;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final event = this.event;
    final own = event is OwnEvent;
    final paint = eventPaint(context, event);
    final past = phase == RidgeClassPhase.past;
    final painted = phase == RidgeClassPhase.now;
    final ink = painted
        ? paint.onSolid
        : past
        ? c.ink2
        : c.ink;
    final quiet = painted
        ? paint.onSolid2
        : past
        ? c.ink3
        : c.ink2;
    final venue = eventVenue(event);
    final start = event.allDay || event.start == null
        ? null
        : uctTime(event.start!);
    final end = start == null || eventLength(event) == null
        ? null
        : uctTime(event.end!);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (painted && start != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              children: [
                const RidgeNowDot(),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    end == null
                        ? 'Now'
                        : 'Now · ${ridgeCountdown(start, end, now)}',
                    style: context.type.label.copyWith(color: quiet),
                  ),
                ),
              ],
            ),
          ),
        Text(eventTitle(event), style: context.type.lead.copyWith(color: ink)),
        if (detail case final detail?)
          Text(detail, style: context.type.meta.copyWith(color: quiet)),
        // The student knows where their own things are; UCT has to say.
        if (venue.isNotEmpty || !own && !event.allDay) ...[
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FirstLineIcon(
                venue.isEmpty
                    ? PhosphorIconsRegular.mapPin
                    : PhosphorIconsFill.mapPin,
                size: 14,
                color: quiet,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  venue.isEmpty ? 'No venue listed' : venue,
                  style: venue.isEmpty
                      ? context.type.meta.copyWith(color: quiet)
                      : context.type.label.copyWith(color: ink),
                ),
              ),
            ],
          ),
        ],
      ],
    );
    final times = start == null
        ? Text(
            wholeDayLabel(event),
            style: context.type.label.copyWith(color: quiet),
          )
        : columns.stacked
        ? RidgeDayTimes(
            start: start,
            end: end,
            now: now,
            ink: ink,
            quiet: quiet,
            size: 21,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                clockTime(start),
                maxLines: 1,
                softWrap: false,
                style: context.type
                    .figure(19, tabular: true)
                    .copyWith(color: ink),
              ),
              if (end != null)
                Text(
                  clockTime(end),
                  style: context.type.code.copyWith(color: quiet),
                ),
            ],
          );
    final mark = painted ? null : _Mark(event);
    return RidgeDaySheet(
      paint: painted ? paint : null,
      seed: eventPigment(event),
      selected: selected,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(_Columns._edge, 13, 14, 14),
        child: columns.stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: RidgeSpace.s,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: RidgeSpace.s,
                    children: [
                      Expanded(child: times),
                      ?mark,
                    ],
                  ),
                  words,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: columns.time, child: times),
                  const SizedBox(width: _Columns._between),
                  Expanded(child: words),
                  if (mark != null) ...[
                    const SizedBox(width: RidgeSpace.s),
                    mark,
                  ],
                ],
              ),
      ),
    );
  }
}

/// Whose an event is: the department's letters for a class, and for what the
/// student added, what kind of thing it is.
class _Mark extends StatelessWidget {
  const _Mark(this.event, {this.size = 36});

  final StudentEvent event;
  final double size;

  @override
  Widget build(BuildContext context) {
    final event = this.event;
    if (event is OwnEvent) {
      return Semantics(
        label: 'Added by you',
        child: RidgeGlyph(
          personalIcon(event.item.kind),
          color: eventPaint(context, event).tone,
          size: size,
        ),
      );
    }
    return event.courseCode.isEmpty
        ? RidgeGlyph(
            PhosphorIconsRegular.calendarBlank,
            color: eventPaint(context, event).tone,
            size: size,
          )
        : RidgeCourseMark(event.courseCode, size: size);
  }
}

/// What is said between two events: a hollow between their sheets, with its
/// picture under the times and its words under the names.
class _Between extends StatelessWidget {
  const _Between({
    required this.columns,
    required this.icon,
    required this.color,
    required this.title,
    this.times,
    this.end,
  });

  final _Columns columns;
  final IconData icon;
  final Color color;
  final String title;
  final String? times;
  final Widget? end;

  @override
  Widget build(BuildContext context) {
    final glyph = RidgeGlyph(icon, color: color, size: 40);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: RidgeSpace.s),
      padding: const EdgeInsets.fromLTRB(
        _Columns._edge,
        10,
        _Columns._edge,
        10,
      ),
      decoration: ShapeDecoration(
        color: context.rc.sunk,
        shape: ridgeShape(RidgeRadius.card),
      ),
      child: Row(
        children: [
          if (columns.stacked)
            Padding(
              padding: const EdgeInsets.only(right: RidgeSpace.m),
              child: glyph,
            )
          else
            SizedBox(
              width: columns.time + _Columns._between,
              child: Align(alignment: Alignment.centerLeft, child: glyph),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.type.label),
                if (times case final times?)
                  Text(times, style: context.type.meta),
              ],
            ),
          ),
          ?end,
        ],
      ),
    );
  }
}

/// The time between two classes. A free one is a hollow between their sheets,
/// with something to do in it, and one that is only the walk between venues is
/// left out.
class _Gap extends StatelessWidget {
  const _Gap({
    required this.columns,
    required this.from,
    required this.until,
    required this.present,
    required this.known,
    required this.onAdd,
  });

  final _Columns columns;

  /// Campus time.
  final DateTime from, until;

  /// Whether this is now.
  final bool present;

  /// Known to be free, rather than only empty as far as Ridge could load.
  final bool known;
  final VoidCallback? onAdd;

  /// Lunch when it is time for that, otherwise what the time is enough for.
  (IconData, Color) _picture(RidgeColors c) {
    final noon = DateTime.utc(from.year, from.month, from.day, 12);
    final two = noon.add(const Duration(hours: 2));
    final midday = (until.isBefore(two) ? until : two).difference(
      from.isAfter(noon) ? from : noon,
    );
    if (midday >= DayAgenda.shortestFree) {
      return (PhosphorIconsDuotone.forkKnife, c.restio);
    }
    return until.difference(from) < const Duration(minutes: 90)
        ? (PhosphorIconsDuotone.coffee, c.disa)
        : (PhosphorIconsDuotone.tree, c.atlantic);
  }

  @override
  Widget build(BuildContext context) {
    if (present) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: RidgeSpace.m),
        child: _NowLine(until: known ? until : null),
      );
    }
    final gap = until.difference(from);
    if (!known || gap < DayAgenda.shortestFree) {
      return const SizedBox(height: RidgeSpace.s);
    }

    final c = context.rc;
    final (icon, color) = _picture(c);
    final free = _Between(
      columns: columns,
      icon: icon,
      color: color,
      title: '${spanLabel(gap)} free',
      times: '${clockTime(from)} to ${clockTime(until)}',
      end: onAdd == null
          ? null
          : Container(
              width: 32,
              height: 32,
              margin: const EdgeInsets.only(left: RidgeSpace.s),
              decoration: BoxDecoration(
                color: c.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(PhosphorIconsBold.plus, size: 14, color: c.link),
            ),
    );
    if (onAdd == null) return free;

    return RidgePress(
      depth: .985,
      label:
          '${spanLabel(gap)} free until ${clockTime(until)}. Add something here',
      onTap: onAdd,
      child: free,
    );
  }
}

/// The present, between classes.
class _NowLine extends StatelessWidget {
  const _NowLine({this.until});

  /// When the free time ends.
  final DateTime? until;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const RidgeNowDot(),
      const SizedBox(width: 8),
      Text(
        until == null ? 'Now' : 'Free until ${clockTime(until!)}',
        style: context.type.label,
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Container(
          height: 2,
          decoration: BoxDecoration(
            color: context.rc.sun,
            borderRadius: BorderRadius.circular(RidgeRadius.tag),
          ),
        ),
      ),
    ],
  );
}

/// An icon level with the first line of a label beside it, however large the
/// text is.
class FirstLineIcon extends StatelessWidget {
  const FirstLineIcon(
    this.icon, {
    super.key,
    required this.size,
    required this.color,
  });

  final IconData icon;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = context.type.label;
    final line =
        MediaQuery.textScalerOf(context).scale(style.fontSize!) *
        (style.height ?? 1.2);
    return SizedBox(
      height: line,
      child: Icon(icon, size: size, color: color),
    );
  }
}
