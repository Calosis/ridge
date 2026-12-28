import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart' show campusDays;
import '../../core/week/week_ahead.dart';
import '../../core/week/week_words.dart';
import '../../data/campus_info/academic_dates.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/landscape/posters/poster_painter.dart' show Poster;
import '../../ui/ridge_components.dart';
import '../campus_info/academic_pictures.dart';
import '../campus_info/poster_piece.dart';
import '../personal/personal_words.dart' show clockOf;
import '../schedule/schedule_agenda.dart';
import 'week_rows.dart';

/// A week day by day, from today on. What is out of the ordinary is in sight,
/// and the classes of a day open under it.
class WeekDays extends StatefulWidget {
  const WeekDays({
    super.key,
    required this.week,
    required this.now,
    required this.onEvent,
    required this.onDue,
    required this.onDate,
  });

  final WeekAhead week;

  /// Campus time.
  final DateTime now;
  final OpenEvent onEvent;
  final OpenDue onDue;
  final ValueChanged<AcademicDate> onDate;

  @override
  State<WeekDays> createState() => WeekDaysState();
}

class WeekDaysState extends State<WeekDays> {
  final _open = <DateTime>{};

  /// The day that was asked for, and how often one was.
  DateTime? _shown;
  int _times = 0;

  late final _keys = {for (final day in widget.week.days) day.day: GlobalKey()};

  /// Brings [day] into view and opens its classes, so that whoever taps a high
  /// swell sees what makes it high.
  void show(DateTime day) {
    final target = _keys[day]?.currentContext;
    if (target == null) return;

    final still = context.reduceMotion;
    setState(() {
      _open.add(day);
      _shown = day;
      _times++;
    });
    Scrollable.ensureVisible(
      target,
      alignment: .2,
      duration: still ? Duration.zero : RidgeMotion.standard,
      curve: RidgeMotion.curve,
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(widget.now);
    // Days with nothing in them that follow each other are one line.
    final rows = <List<WeekDay>>[];
    for (final day in widget.week.days) {
      if (day.day.isBefore(today)) continue;

      final joins =
          day.isEmpty &&
          rows.isNotEmpty &&
          rows.last.last.isEmpty &&
          rows.last.last.day != today;
      joins ? rows.last.add(day) : rows.add([day]);
    }
    return RidgeCard(
      padding: const EdgeInsets.fromLTRB(10, 4, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, days) in rows.indexed)
            _Called(
              times: days.any((day) => day.day == _shown) ? _times : 0,
              child:
                  days.length > 1 || days.first.isWeekend && days.first.isEmpty
                  ? _together(days, first: index == 0)
                  : WeekDated(
                      key: _keys[days.first.day],
                      day: days.first.day,
                      now: widget.now,
                      first: index == 0,
                      children: _day(context, days.first),
                    ),
            ),
        ],
      ),
    );
  }

  /// "Nothing on Tuesday and Wednesday".
  Widget _together(List<WeekDay> days, {required bool first}) {
    String name(WeekDay day) => campusDays[day.day.weekday - 1];
    final which = days.first.day.weekday == 6 && days.length == 2
        ? null
        : switch (days.length) {
            1 => name(days.first),
            2 => '${name(days.first)} and ${name(days.last)}',
            _ => '${name(days.first)} to ${name(days.last)}',
          };
    Widget line = WeekUndated(
      widget.week.isSure
          ? which == null
                ? 'Nothing on at the weekend'
                : 'Nothing on $which'
          : 'Nothing here yet for ${which ?? 'the weekend'}',
      first: first,
    );
    for (final day in days) {
      line = KeyedSubtree(key: _keys[day.day], child: line);
    }
    return line;
  }

  List<Widget> _day(BuildContext context, WeekDay day) {
    final week = widget.week;
    final lessons = day.of(AgendaKind.lesson).isNotEmpty;
    final open = lessons && _open.contains(day.day);
    final holiday = day.holiday;
    // The one thing that is on stands for its day, and isn't listed again.
    final only = !lessons && holiday == null && day.events.length == 1
        ? day.events.first
        : null;
    final due = holiday == null && day.events.isEmpty && day.due.length == 1
        ? day.due.first
        : null;
    final events = [
      for (final event in day.events)
        if (event != only && (open || agendaKind(event) != AgendaKind.lesson))
          event,
    ];
    return [
      if (only != null)
        _DayHead(
          title: eventTitle(only),
          details: [
            only.allDay ? wholeDayLabel(only) : eventTimes(only),
            ?_kindWords(only),
            if (eventVenue(only).isNotEmpty) eventVenue(only),
            ?_tag(week, day),
          ],
          onTap: () => widget.onEvent(only),
        )
      else if (due != null)
        _DayHead(
          title: due.task?.title ?? due.work!.title,
          details: [due.time == null ? 'Due' : 'Due at ${clockOf(due.time!)}'],
          onTap: () => widget.onDue(due),
        )
      else
        _DayHead(
          title:
              holiday?.name ??
              _counts(day) ??
              (day.due.isNotEmpty
                  ? '${day.due.length} things due'
                  : week.isSure
                  ? 'Nothing on'
                  : 'Nothing here yet'),
          quiet: holiday == null && day.agenda.isEmpty && day.due.isEmpty,
          details: [
            if (holiday != null && holiday.name != 'Public holiday')
              'Public holiday',
            if (holiday != null) ?_counts(day),
            ?_hours(day.agenda),
            ?_tag(week, day),
          ],
          picture: holiday == null ? null : posterOf(holiday),
          open: lessons ? open : null,
          onTap: lessons
              ? () => setState(
                  () => open ? _open.remove(day.day) : _open.add(day.day),
                )
              : holiday != null
              ? () => widget.onDate(holiday)
              : null,
        ),
      RidgeResize(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final date in day.dates)
              if (date != holiday)
                WeekLine(
                  key: ValueKey((date.kind, date.first)),
                  what: dateWordsOn(date, day.day),
                  onTap: () => widget.onDate(date),
                ),
            for (final event in events)
              WeekLine(
                key: ValueKey(eventId(event)),
                when: event.allDay ? wholeDayLabel(event) : hhmm(event.start!),
                what: eventTitle(event),
                detail: _kindWords(event) ?? '',
                strong: const {
                  AgendaKind.test,
                  AgendaKind.exam,
                }.contains(agendaKind(event)),
                onTap: () => widget.onEvent(event),
              ),
            for (final item in day.due)
              if (item != due)
                WeekLine(
                  key: ValueKey(item.id),
                  when: 'Due',
                  what: item.task?.title ?? item.work!.title,
                  detail: item.time == null ? '' : clockOf(item.time!),
                  strong: true,
                  onTap: () => widget.onDue(item),
                ),
          ],
        ),
      ),
    ];
  }

  /// "3 classes and a test". What the student added stands under it by name, so
  /// it is only counted on a day that has nothing else.
  static String? _counts(WeekDay day) {
    String? some(AgendaKind kind, String one, String many) =>
        switch (day.of(kind).length) {
          0 => null,
          1 => one,
          final count => '$count $many',
        };
    final parts = [
      ?some(AgendaKind.lesson, '1 class', 'classes'),
      ?some(AgendaKind.exam, 'an exam', 'exams'),
      ?some(AgendaKind.test, 'a test', 'tests'),
      ?some(AgendaKind.event, 'an event', 'events'),
    ];
    final own = day.of(AgendaKind.own).length;
    if (parts.isEmpty) return own < 2 ? null : '$own things you planned';

    final words = listWords(parts);
    return '${words[0].toUpperCase()}${words.substring(1)}';
  }

  static String? _tag(WeekAhead week, WeekDay day) =>
      day.day == week.fullest?.day
      ? 'fullest day'
      : day.day == week.lightest?.day
      ? 'lightest day'
      : null;

  /// What the title of [event] leaves out: "Lecture", "Exam".
  static String? _kindWords(StudentEvent event) => switch (agendaKind(event)) {
    AgendaKind.exam => 'Exam',
    AgendaKind.lesson => eventKind(event),
    _ => null,
  };

  /// "08:00 to 15:45". Null for a day without times.
  static String? _hours(DayAgenda agenda) {
    if (agenda.stops.isEmpty) return null;

    final from = clockTime(agenda.stops.first.start);
    final to = clockTime(
      agenda.stops
          .map((stop) => stop.end)
          .reduce((a, b) => a.isAfter(b) ? a : b),
    );
    return from == to ? from : '$from to $to';
  }
}

/// A wash over a day that somebody asked for, which goes again.
class _Called extends StatelessWidget {
  const _Called({required this.times, required this.child});

  /// Zero for a day that nobody asked for. Another number shows it again.
  final int times;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: times == 0 || context.reduceMotion
            ? const SizedBox.shrink()
            : TweenAnimationBuilder<double>(
                key: ValueKey(times),
                tween: Tween(begin: 1, end: 0),
                duration: const Duration(milliseconds: 1400),
                curve: const Interval(.35, 1),
                builder: (context, left, _) => DecoratedBox(
                  decoration: ShapeDecoration(
                    color: context.rc.primary.withValues(alpha: .09 * left),
                    shape: ridgeShape(RidgeRadius.tile),
                  ),
                ),
              ),
      ),
      child,
    ],
  );
}

/// A day in a line or two: how much is on in it, or the one thing that is.
class _DayHead extends StatelessWidget {
  const _DayHead({
    required this.title,
    required this.details,
    this.quiet = false,
    this.picture,
    this.open,
    this.onTap,
  });

  final String title;
  final List<String> details;

  /// For a day with nothing on.
  final bool quiet;
  final Poster? picture;

  /// Whether its classes are in view. Null without any.
  final bool? open;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final head = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: quiet
                      ? context.type.body.copyWith(color: context.rc.ink2)
                      : context.type.lead,
                ),
                if (details.isNotEmpty)
                  Text(details.join(' · '), style: context.type.meta),
              ],
            ),
          ),
          if (picture case final picture? when PosterPiece.fits(context))
            PosterPiece(picture),
          if (open case final open?)
            Padding(
              padding: const EdgeInsets.only(left: RidgeSpace.s),
              child: AnimatedRotation(
                turns: open ? .5 : 0,
                duration: context.reduceMotion
                    ? Duration.zero
                    : RidgeMotion.standard,
                child: Icon(
                  PhosphorIconsRegular.caretDown,
                  size: 18,
                  color: context.rc.ink3,
                ),
              ),
            ),
        ],
      ),
    );
    if (onTap == null) return MergeSemantics(child: head);
    return Semantics(
      container: true,
      expanded: open,
      child: RidgePress(depth: .985, onTap: onTap, child: head),
    );
  }
}
