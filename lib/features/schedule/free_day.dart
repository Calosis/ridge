import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../data/campus_info/academic_dates.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/landscape/posters/poster_painter.dart' show Poster;
import '../../ui/ridge_components.dart';
import '../campus_info/academic_pictures.dart';
import '../campus_info/date_leaf.dart';
import '../campus_info/poster_piece.dart';
import '../today/tiles/tile_frame.dart' show TileArrow, TileFrame;
import '../today/today_thread.dart' show addOwnLabel;
import 'free_day_facts.dart';
import 'schedule_agenda.dart';

/// A day without anything on it: why, until when, and what comes next. It
/// stands above the `FreeDayLand`.
class FreeDayCard extends StatelessWidget {
  const FreeDayCard({
    super.key,
    required this.facts,
    required this.now,
    required this.onDates,
    required this.onNext,
    this.onAdd,
  });

  final FreeDayFacts facts;

  /// Campus time.
  final DateTime now;

  /// Shows a date among UCT's published ones, with their source.
  final ValueChanged<AcademicDate> onDates;

  /// Goes to the day of the next event.
  final ValueChanged<DateTime> onNext;

  /// Puts something of the student's own on this day.
  final VoidCallback? onAdd;

  static const _edge = TileFrame.inside;

  @override
  Widget build(BuildContext context) {
    final special = facts.special;
    final poster = special == null ? null : posterOf(special);
    final link = special ?? facts.date;
    final rows = [
      if (facts.count case final count?) _Count(count, now: now),
      if (facts.event case final event?)
        _NextEvent(event, now: now, onTap: onNext),
      if (facts.date case final date?)
        _NextDate(date, now: now, above: poster, onTap: onDates),
    ];
    return RidgeCard(
      padding: const EdgeInsets.only(top: 17, bottom: _edge),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _edge),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(facts.title, style: context.type.heading),
                      ),
                      if (facts.line.isNotEmpty)
                        Text(facts.line, style: context.type.meta),
                    ],
                  ),
                ),
                if (poster != null && PosterPiece.fits(context))
                  ExcludeSemantics(child: PosterPiece(poster)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          for (final row in rows) ...[
            Divider(
              indent: _edge,
              endIndent: _edge,
              color: context.rc.line.withValues(alpha: .7),
            ),
            row,
          ],
          if (onAdd != null || link != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(_edge, RidgeSpace.s, _edge, 0),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: RidgeSpace.l,
                runSpacing: RidgeSpace.xs,
                children: [
                  if (onAdd != null)
                    RidgeButton(
                      label: addOwnLabel,
                      icon: PhosphorIconsBold.plus,
                      variant: RidgeButtonStyle.tonal,
                      small: true,
                      onPressed: onAdd,
                    ),
                  if (link != null)
                    RidgeButton(
                      label: 'Academic dates',
                      variant: RidgeButtonStyle.quiet,
                      small: true,
                      onPressed: () => onDates(link),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "42 days until lectures start". The words stand where those of a date do.
class _Count extends StatelessWidget {
  const _Count(this.count, {required this.now});

  final FreeDayCount count;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final figure = Text(
      '${count.days}',
      style: context.type.figure(40, tabular: true),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(count.words, style: context.type.lead),
        Text(dayName(count.date.first, now), style: context.type.meta),
      ],
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: FreeDayCard._edge,
          vertical: 8,
        ),
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [figure, words],
              )
            : Row(
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: DateLeaf.widthIn(context),
                    ),
                    child: Center(widthFactor: 1, child: figure),
                  ),
                  const SizedBox(width: RidgeSpace.m),
                  Expanded(child: words),
                ],
              ),
      ),
    );
  }
}

/// The next thing in the student's calendar, and the way to its day.
class _NextEvent extends StatelessWidget {
  const _NextEvent(this.event, {required this.now, required this.onTap});

  final StudentEvent event;
  final DateTime now;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final start = uctTime(event.start!);
    final weekday = campusDays[start.weekday - 1];
    final time = event.allDay ? '' : ' at ${hhmm(event.start!)}';
    final title = eventTitle(event);
    return _Next(
      day: start,
      title: title,
      when: '$weekday$time',
      full: '${dayName(start, now)}$time',
      onTap: () => onTap(start),
      children: [
        if (event.courseCode.isNotEmpty && PosterPiece.fits(context)) ...[
          const SizedBox(width: RidgeSpace.m),
          RidgeCourseMark(event.courseCode),
        ],
        const SizedBox(width: RidgeSpace.s),
        const TileArrow(),
      ],
    );
  }
}

/// What UCT's calendar has next, as it stands among the academic dates.
class _NextDate extends StatelessWidget {
  const _NextDate(
    this.date, {
    required this.now,
    required this.above,
    required this.onTap,
  });

  final AcademicDate date;
  final DateTime now;

  /// The picture at the top of the card. It isn't shown twice.
  final Poster? above;
  final ValueChanged<AcademicDate> onTap;

  @override
  Widget build(BuildContext context) {
    String weekday(DateTime day) => campusDays[day.weekday - 1];
    final AcademicDate(:first, :last) = date;
    final poster = posterOf(date);
    final shown = poster?.look(dark: false) == above?.look(dark: false);
    return _Next(
      day: first,
      title: date.name,
      when: date.isOneDay
          ? weekday(first)
          : '${weekday(first).substring(0, 3)} to '
                '${weekday(last).substring(0, 3)} ${dateName(last, last)}',
      full: date.isOneDay ? dayName(first, now) : rangeWords(first, last, now),
      // Whose results they are is only in UCT's own words.
      detail: date.kind == AcademicKind.results ? date.published : '',
      onTap: () => onTap(date),
      children: [
        if (poster != null && !shown && PosterPiece.fits(context))
          PosterPiece(poster),
      ],
    );
  }
}

/// A day ahead, and what is on it.
class _Next extends StatelessWidget {
  const _Next({
    required this.day,
    required this.title,
    required this.when,
    required this.full,
    this.detail = '',
    required this.onTap,
    required this.children,
  });

  final DateTime day;
  final String title;

  /// Next to the date itself, and in full where that is not shown.
  final String when, full;
  final String detail;
  final VoidCallback onTap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // Next to a leaf, large words would break in the middle.
    final leaf = PosterPiece.fits(context);
    return RidgePress(
      depth: .985,
      label: [title, full, if (detail.isNotEmpty) detail].join(', '),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: FreeDayCard._edge,
          vertical: 8,
        ),
        child: Row(
          children: [
            if (leaf) ...[
              DateLeaf(day, plain: true),
              const SizedBox(width: RidgeSpace.m),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.type.lead),
                  Text(leaf ? when : full, style: context.type.meta),
                  if (detail.isNotEmpty) Text(detail, style: context.type.meta),
                ],
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Nothing of the one kind that the student asked for.
class FilteredDay extends StatelessWidget {
  const FilteredDay({
    super.key,
    required this.filter,
    required this.hidden,
    required this.onClear,
  });

  final ScheduleFilter filter;

  /// Events on this day that the filter leaves out.
  final int hidden;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: RidgeEmpty(
      compact: true,
      title: 'No ${filter.label.toLowerCase()} on this day',
      message: switch (hidden) {
        0 => 'Nothing else on this day either.',
        1 => 'The filter is hiding 1 other thing.',
        _ => 'The filter is hiding $hidden other things.',
      },
      action: RidgeButton(
        label: 'Show everything',
        variant: RidgeButtonStyle.tonal,
        onPressed: onClear,
      ),
    ),
  );
}
