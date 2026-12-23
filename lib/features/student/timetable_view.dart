import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/student_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import 'service_states.dart';

DateTime weekOf(DateTime day) => DateTime.utc(
  day.year,
  day.month,
  day.day,
).subtract(Duration(days: day.weekday - 1));

/// "16 – 22 November", or "30 November – 6 December".
String weekLabel(DateTime monday) {
  final sunday = monday.add(const Duration(days: 6));
  final end = '${sunday.day} ${campusMonths[sunday.month - 1]}';
  return monday.month == sunday.month
      ? '${monday.day} – $end'
      : '${monday.day} ${campusMonths[monday.month - 1]} – $end';
}

/// Moves a week at a time. The way back appears once it is needed.
class WeekBar extends StatelessWidget {
  const WeekBar({
    super.key,
    required this.week,
    required this.current,
    required this.onChanged,
  });

  final DateTime week;
  final DateTime current;

  /// Null while a week is loading.
  final ValueChanged<DateTime>? onChanged;

  @override
  Widget build(BuildContext context) {
    void move(int weeks) => onChanged!(week.add(Duration(days: 7 * weeks)));
    // On a wide screen the arrows would be far from the week they change.
    final near = !context.window.compact;
    final label = Semantics(
      liveRegion: true,
      // One line: the bar it stands in has a fixed height.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(weekLabel(week), style: context.type.lead),
      ),
    );
    return Row(
      children: [
        if (!near) ...[
          Expanded(child: label),
          const SizedBox(width: RidgeSpace.m),
        ],
        if (week != current && !near) _today(),
        RidgeRoundButton(
          icon: PhosphorIconsRegular.caretLeft,
          label: 'Previous week',
          onTap: onChanged == null ? null : () => move(-1),
        ),
        const SizedBox(width: RidgeSpace.s),
        RidgeRoundButton(
          icon: PhosphorIconsRegular.caretRight,
          label: 'Next week',
          onTap: onChanged == null ? null : () => move(1),
        ),
        if (near) ...[
          const SizedBox(width: RidgeSpace.l),
          Flexible(child: label),
          if (week != current) _today(),
        ],
      ],
    );
  }

  Widget _today() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: RidgeSpace.m),
    child: RidgeButton(
      label: 'This week',
      variant: RidgeButtonStyle.quiet,
      small: true,
      onPressed: onChanged == null ? null : () => onChanged!(current),
    ),
  );
}

List<Widget> timetableContent(
  BuildContext context,
  CalendarFeed feed,
  DateTime now, {
  VoidCallback? onRetry,
}) {
  final days = <(String, List<StudentEvent>)>[];
  for (final event in feed.events) {
    final start = event.start;
    final day = start == null ? 'No date' : _day(uctTime(start), now);
    if (days.lastOrNull?.$1 != day) days.add((day, []));
    days.last.$2.add(event);
  }
  return [
    if (gapWords(feed) case final gap?)
      ServiceNote(
        RidgeNote(
          gap,
          action: onRetry == null ? null : 'Try again',
          onAction: onRetry,
        ),
      ),
    if (feed.events.isEmpty && feed.errors.isEmpty)
      const RidgeEmpty(
        title: 'Nothing this week',
        message: 'UCT lists no classes or events for these seven days.',
      ),
    // Rows of days, so that the week still reads in order across columns.
    if (days.isNotEmpty)
      RidgeColumns(
        minWidth: 300,
        gap: RidgeSpace.xl,
        runGap: 20,
        stretch: false,
        children: [
          for (final (day, events) in days)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RidgeSection(day, first: true),
                LayoutBuilder(
                  builder: (context, box) {
                    // Very large text: the time goes above the title.
                    final above =
                        box.maxWidth /
                            MediaQuery.textScalerOf(context).scale(1) <
                        225;
                    return RidgeGroup(
                      inset: above ? 34 : 90,
                      children: [
                        for (final event in events)
                          _EventRow(event: event, now: now, above: above),
                      ],
                    );
                  },
                ),
              ],
            ),
        ],
      ),
  ];
}

String _day(DateTime day, DateTime now) =>
    day.year == now.year && day.month == now.month && day.day == now.day
    ? 'Today'
    : campusDate(day).replaceFirst(',', '');

class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.event,
    required this.now,
    required this.above,
  });

  final StudentEvent event;
  final DateTime now;

  /// Puts the time over the title instead of in its own column.
  final bool above;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final start = event.start, end = event.end;
    final live =
        start != null &&
        !event.allDay &&
        ridgeClassPhase(
              uctTime(start),
              end == null ? null : uctTime(end),
              now,
            ) ==
            RidgeClassPhase.now;
    final where = [
      if (event.location.isNotEmpty) event.location,
      if (event.courseCode.isNotEmpty) event.courseCode,
    ].join(' · ');
    final time = Text(
      event.allDay
          ? 'All day'
          : start == null
          ? 'No time'
          : [
              hhmm(start),
              if (end != null) hhmm(end),
            ].join(above ? ' – ' : '\n'),
      style: context.type.code.copyWith(color: c.ink),
    );
    return RidgePress(
      depth: .985,
      onTap: () => _showEvent(context, event),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
        child: Row(
          children: [
            if (!above)
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48),
                child: time,
              ),
            Padding(
              padding: EdgeInsets.only(
                left: above ? 0 : RidgeSpace.s,
                right: RidgeSpace.m,
              ),
              child: RidgeCourseMark(
                event.courseCode.isEmpty ? event.title : event.courseCode,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (above) time,
                  Text(
                    event.title.isEmpty ? 'Event' : event.title,
                    maxLines: above ? 4 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.lead,
                  ),
                  if (where.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        where,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.type.meta,
                      ),
                    ),
                ],
              ),
            ),
            if (live)
              const Padding(
                padding: EdgeInsets.only(left: RidgeSpace.m),
                child: RidgeTag('Now', now: true),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showEvent(BuildContext context, StudentEvent event) {
  final start = event.start, end = event.end;
  final meeting = Uri.tryParse(event.meeting)?.scheme == 'https';
  final map = Uri.tryParse(event.locationUrl)?.scheme == 'https';
  return showRidgeSheet<void>(
    context,
    title: event.title.isEmpty ? 'Event' : event.title,
    subtitle: [
      if (event.courseCode.isNotEmpty) event.courseCode,
      event.calendar,
    ].join(' · '),
    footer: !meeting && !map
        ? null
        : (context) => Column(
            mainAxisSize: MainAxisSize.min,
            spacing: RidgeSpace.s,
            children: [
              if (meeting)
                RidgeButton(
                  label: 'Join online',
                  icon: PhosphorIconsRegular.videoCamera,
                  expand: true,
                  onPressed: () => openLink(context, event.meeting),
                ),
              if (map)
                RidgeButton(
                  label: 'Open UCT’s venue page',
                  icon: PhosphorIconsRegular.mapPin,
                  variant: meeting
                      ? RidgeButtonStyle.outline
                      : RidgeButtonStyle.primary,
                  expand: true,
                  onPressed: () => openLink(context, event.locationUrl),
                ),
            ],
          ),
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (icon, text) in [
          if (start != null)
            (
              PhosphorIconsRegular.clock,
              '${campusDate(uctTime(start))}, '
                  '${event.allDay
                      ? 'all day'
                      : end == null
                      ? hhmm(start)
                      : '${hhmm(start)} to ${hhmm(end)}'}',
            ),
          (PhosphorIconsRegular.mapPin, event.location),
          (PhosphorIconsRegular.chalkboardTeacher, event.teacher),
          (PhosphorIconsRegular.textAlignLeft, event.subtitle),
          (PhosphorIconsRegular.textAlignLeft, event.details),
        ])
          if (text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: RidgeSpace.m),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(icon, size: 19, color: context.rc.ink2),
                  ),
                  const SizedBox(width: RidgeSpace.m),
                  Expanded(child: Text(text, style: context.type.body)),
                ],
              ),
            ),
      ],
    ),
  );
}
