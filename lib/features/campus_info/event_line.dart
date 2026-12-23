import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart' show campusDays, campusMonths;
import '../../data/campus_info/campus_events.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/portal/student_models.dart' show clockTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'campus_event_page.dart';

/// "until Friday 9 April" for what is on all that time, and "repeats until
/// December" for a series. Null when UCT has not said what its last day means.
String? eventUntil(CampusEvent event, DateTime now) {
  if (event.isOneDay) return null;
  final last = event.last;
  return switch (event.span()) {
    EventSpan.lasts => 'until ${dayName(last, now)}',
    EventSpan.repeats =>
      'repeats until ${campusMonths[last.month - 1]}'
          '${last.year == now.year ? '' : ' ${last.year}'}',
    EventSpan.unclear => null,
  };
}

/// "17:30 to 19:00, Lecture Theatre 2" or "Until Friday 9 April".
String eventWhen(CampusEvent event, DateTime now, {bool running = false}) {
  final start = event.start, end = event.end;
  final time = start == null
      ? ''
      : end == null || end.difference(start).inHours >= 24
      ? 'From ${clockTime(start)}'
      : '${clockTime(start)} to ${clockTime(end)}';
  final until = running
      ? switch (event.span()) {
          EventSpan.lasts => null,
          EventSpan.repeats => 'the last time',
          EventSpan.unclear => 'the last day',
        }
      : eventUntil(event, now);
  return [
    ?until,
    if (time.isNotEmpty) time,
    if (event.place.isNotEmpty) event.place,
  ].join(', ').replaceFirstMapped(RegExp('^[a-z]'), (m) => m[0]!.toUpperCase());
}

/// "Today", "Tomorrow", or the day of the week.
String eventDay(DateTime day, DateTime now) => switch (daysFrom(now, day)) {
  0 => 'Today',
  1 => 'Tomorrow',
  _ => campusDays[day.weekday - 1],
};

/// The day an event begins, set large like on a printed programme.
class EventDate extends StatelessWidget {
  const EventDate(this.day, {super.key});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final color = DefaultTextStyle.of(context).style.color;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${day.day}',
          style: context.type.figure(46).copyWith(color: color),
        ),
        Text(
          campusMonths[day.month - 1].substring(0, 3),
          style: context.type.label.copyWith(color: color),
        ),
      ],
    );
  }
}

/// A leaf of a wall calendar. Today's has the sun on it.
class _Leaf extends StatelessWidget {
  const _Leaf(this.day, {required this.words, required this.isToday});

  static const width = 50.0;

  final DateTime day;

  /// Under the number: the weekday, or the month.
  final String words;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final paint = c.paint(RidgeHue.protea);
    final color = isToday ? c.onSun : paint.tone;
    return Container(
      padding: const EdgeInsets.fromLTRB(2, 5, 2, 6),
      decoration: ShapeDecoration(
        color: isToday ? c.sun : paint.wash,
        shape: ridgeShape(RidgeRadius.tile),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${day.day}',
            style: context.type.figure(22).copyWith(color: color),
          ),
          Text(
            words,
            maxLines: 1,
            style: context.type.micro.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

/// Events on one surface. A day has one leaf, however much is on.
class EventLines extends StatelessWidget {
  const EventLines({
    super.key,
    required this.store,
    required this.events,
    required this.now,
    this.month = false,
    this.running = false,
  });

  final CampusStore store;
  final Iterable<CampusEvent> events;
  final DateTime now;

  /// Whether a leaf names the month, because no heading above does.
  final bool month;

  /// They began before today, so the leaf has their last day.
  final bool running;

  @override
  Widget build(BuildContext context) {
    final selected = RidgeListDetail.selected(context);
    final indent =
        RidgeSpace.l +
        MediaQuery.textScalerOf(context).scale(_Leaf.width) +
        RidgeSpace.m;
    DateTime? above;
    final lines = <Widget>[];
    for (final event in events) {
      final day = running ? event.last : event.first;
      final again = day == above;
      above = day;
      if (lines.isNotEmpty) {
        lines.add(
          Divider(
            height: 1,
            indent: again ? indent : RidgeSpace.l,
            endIndent: RidgeSpace.l,
            color: context.rc.line.withValues(alpha: .7),
          ),
        );
      }
      lines.add(
        _EventLine(
          event: event,
          now: now,
          month: month,
          running: running,
          dated: !again,
          selected: selected == event,
          onTap: () => RidgeListDetail.open(
            context,
            CampusEventPage(store: store, event: event),
            id: event,
          ),
        ),
      );
    }
    return RidgeCard(
      padding: const EdgeInsets.symmetric(vertical: RidgeSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: lines,
      ),
    );
  }
}

/// One line of the programme. What it is about is on its own page.
class _EventLine extends StatelessWidget {
  const _EventLine({
    required this.event,
    required this.now,
    required this.onTap,
    required this.selected,
    required this.month,
    required this.running,
    required this.dated,
  });

  final CampusEvent event;
  final DateTime now;
  final VoidCallback onTap;
  final bool selected;
  final bool month;
  final bool running;

  /// False when the line above has the same date.
  final bool dated;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final when = eventWhen(event, now, running: running);
    final day = running ? event.last : event.first;
    final name = month || running
        ? campusMonths[day.month - 1]
        : campusDays[day.weekday - 1];
    return Semantics(
      container: true,
      selected: selected ? true : null,
      child: RidgePress(
        onTap: onTap,
        depth: .985,
        label: [
          event.title,
          if (running && event.span() == EventSpan.lasts)
            'until ${dayName(event.last, now)}'
          else if (running)
            dayName(event.last, now)
          else
            dayName(event.first, now),
          if (when.isNotEmpty) when,
        ].join(', '),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: RidgeSpace.xs),
          padding: const EdgeInsets.symmetric(
            horizontal: RidgeSpace.m,
            vertical: 11,
          ),
          decoration: ShapeDecoration(
            color: c.neutralFill.withValues(
              alpha: selected ? c.neutralFill.a : 0,
            ),
            shape: ridgeShape(RidgeRadius.control),
          ),
          child: Row(
            children: [
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(_Leaf.width),
                child: dated
                    ? _Leaf(
                        day,
                        words: name.substring(0, 3),
                        isToday: daysFrom(now, day) == 0,
                      )
                    : null,
              ),
              const SizedBox(width: RidgeSpace.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(event.title, style: context.type.lead),
                    if (when.isNotEmpty) Text(when, style: context.type.meta),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
