import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../core/week/week_ahead.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../campus_info/date_leaf.dart';
import '../schedule/schedule_agenda.dart';

/// Some lines under the date that they belong to. The dates of a list stand in
/// one column.
class WeekDated extends StatelessWidget {
  const WeekDated({
    super.key,
    required this.day,
    required this.now,
    required this.children,
    this.first = false,
  });

  /// A campus date.
  final DateTime day;
  final DateTime now;
  final List<Widget> children;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final lines = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    final isToday = day == dateOnly(now);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: context.rc.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Semantics(
                      header: true,
                      child: Text(
                        '${isToday ? 'Today, ' : ''}${campusDate(day)}',
                        style: context.type.heading,
                      ),
                    ),
                  ),
                  lines,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    label: '${isToday ? 'Today, ' : ''}${campusDate(day)}',
                    excludeSemantics: true,
                    child: DateLeaf(
                      day,
                      isToday: isToday,
                      plain: true,
                      words: campusDays[day.weekday - 1].substring(0, 3),
                    ),
                  ),
                  const SizedBox(width: RidgeSpace.m),
                  Expanded(child: lines),
                ],
              ),
      ),
    );
  }
}

/// A quiet line without a date of its own. It keeps to the column of the words.
class WeekUndated extends StatelessWidget {
  const WeekUndated(this.words, {super.key, this.first = false});

  final String words;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      alignment: AlignmentDirectional.centerStart,
      padding: EdgeInsetsDirectional.only(
        start: large ? 0 : DateLeaf.widthIn(context) + RidgeSpace.m,
        top: 12,
        bottom: 12,
      ),
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: context.rc.line)),
      ),
      child: Text(
        words,
        style: context.type.body.copyWith(color: context.rc.ink2),
      ),
    );
  }
}

/// A test or an exam among the work of a week, in the measures of a task.
class WeekSitting extends StatelessWidget {
  const WeekSitting(this.event, {super.key, required this.onOpen});

  final StudentEvent event;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final venue = eventVenue(event);
    final time = event.allDay ? null : hhmm(event.start!);
    final title = eventTitle(event);
    return RidgePress(
      depth: .985,
      onTap: onOpen,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            height: 48,
            child: Align(
              alignment: const Alignment(-.2, 0),
              child: RidgeCourseMark(
                event.courseCode.isEmpty ? title : event.courseCode,
                size: 32,
              ),
            ),
          ),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.type.lead),
                    Text(
                      [
                        if (large) ?time,
                        ?eventReference(event) ??
                            (agendaKind(event) == AgendaKind.test
                                ? 'Test'
                                : null),
                        if (venue.isNotEmpty) venue,
                      ].join(' · '),
                      style: context.type.meta,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (time != null && !large) ...[
            const SizedBox(width: RidgeSpace.m),
            SizedBox(
              height: 48,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 3,
                children: [
                  Text(time, style: context.type.figure(17, tabular: true)),
                  Icon(
                    PhosphorIconsRegular.caretRight,
                    size: 15,
                    color: context.rc.ink3,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One thing in a day, as short as it gets: when, and what.
class WeekLine extends StatelessWidget {
  const WeekLine({
    super.key,
    this.when,
    required this.what,
    required this.onTap,
    this.detail = '',
    this.strong = false,
  });

  /// "17:30", "All day", "Due". Null for something that is about the day.
  final String? when;
  final String what, detail;

  /// A test, an exam or a deadline.
  final bool strong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final time = Text(
      when ?? '',
      style: context.type.label.copyWith(
        color: strong ? c.primary : c.ink2,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final words = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: what),
          if (detail.isNotEmpty)
            TextSpan(
              text: '  $detail',
              style: context.type.meta.copyWith(color: c.ink2),
            ),
        ],
      ),
      style: context.type.body.copyWith(color: c.ink),
    );
    return RidgePress(
      depth: .985,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: large
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [if (when != null) time, words],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    if (when != null) SizedBox(width: 54, child: time),
                    Expanded(child: words),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Opens [item], a class, a deadline or something of the student's own.
typedef OpenEvent = void Function(StudentEvent event);
typedef OpenDue = void Function(TaskItem item);
