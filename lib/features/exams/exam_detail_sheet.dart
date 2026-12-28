import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../schedule/event_span.dart';
import '../schedule/find_venue.dart';
import '../study/study_entries.dart';
import 'day/exam_day_row.dart';
import 'exam_cards.dart';
import 'exam_completion.dart';
import 'exam_dates.dart';

Future<void> showExamDetail(
  BuildContext context,
  StudentEvent event, {
  CampusStore? store,
}) {
  final instant = ClockScope.now(context).subtract(const Duration(hours: 2));
  final info = ExamDetails(event);
  return showRidgeSheet<void>(
    context,
    title: info.subject.isEmpty ? 'Exam' : info.subject,
    subtitle: examReference(info),
    builder: (_) =>
        ExamDetailSheet(event: event, instant: instant, store: store),
    footer: store == null || info.venue.isEmpty
        ? null
        : (context) => RidgeButton(
            label: 'Find the venue',
            icon: PhosphorIconsRegular.personSimpleWalk,
            onPressed: () => findVenue(context, store, info.venue),
          ),
  );
}

/// The body of an exam's sheet: when, where, which seat, and how the time is
/// divided.
class ExamDetailSheet extends StatelessWidget {
  const ExamDetailSheet({
    super.key,
    required this.event,
    this.instant,
    this.store,
    this.celebrate = true,
    this.action,
  });

  /// Follows the venue where there is no footer.
  final Widget? action;

  /// Marks a finished exam the first time it is opened. Off where the details
  /// show without anyone having opened them.
  final bool celebrate;

  final StudentEvent event;
  final DateTime? instant;
  final CampusStore? store;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final info = ExamDetails(event);
    final paint = c.coursePaint(event.courseCode);
    final now = ClockScope.now(context);
    final viewedAt = instant ?? now.subtract(const Duration(hours: 2));
    final end = event.end;
    final campus = store;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (celebrate) ExamCompletionMoment(event: event, instant: viewedAt),
        Text(
          examStatus(event, now, dated: false),
          style: context.type.label.copyWith(
            color: isExamComplete(event, viewedAt) ? c.fynbos : paint.tone,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${examDate(event, full: true)} ${uctTime(event.start!).year}',
          style: context.type.lead,
        ),
        const SizedBox(height: RidgeSpace.m),
        EventSpan(
          start: uctTime(event.start!),
          end: end == null ? null : uctTime(end),
          now: now,
          paint: paint,
        ),
        const SizedBox(height: RidgeSpace.xl),
        ExamPlace(
          info: info,
          onVenue: campus == null || info.venue.isEmpty
              ? null
              : () => findVenue(context, campus, info.venue),
        ),
        if (action != null)
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.l),
            child: action,
          ),
        const SizedBox(height: RidgeSpace.xl),
        _ExamTime(info: info, paint: paint),
        if (campus != null && !isExamComplete(event, viewedAt)) ...[
          const SizedBox(height: RidgeSpace.xl),
          RidgeGroup(
            children: [
              ExamDayRow(store: campus, exam: event),
              if (StudyPlanRow.offers(event, now))
                StudyPlanRow(store: campus, exam: event),
            ],
          ),
        ],
      ],
    );
  }
}

/// Venue and seat side by side, the seat big enough for arm's length. They
/// stack when large text needs the width.
class ExamPlace extends StatelessWidget {
  const ExamPlace({super.key, required this.info, this.onVenue});

  final ExamDetails info;
  final VoidCallback? onVenue;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final seat = info.seat;
    final venue = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Venue', style: context.type.meta),
        const SizedBox(height: 3),
        // The labelled button does the same, so this is only a larger target.
        GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTap: onVenue,
          child: Text(
            info.venue.isEmpty ? 'No venue listed' : info.venue,
            style: info.venue.isEmpty
                ? context.type.body.copyWith(color: c.ink2)
                : context.type.lead,
          ),
        ),
      ],
    );
    final place = MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(seat == null ? 'Seat' : 'Your seat', style: context.type.meta),
          const SizedBox(height: 3),
          if (seat == null)
            Text(
              'No seat listed',
              style: context.type.body.copyWith(color: c.ink2),
            )
          else
            Text(seat, style: context.type.figure(46)),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final roomy = box.maxWidth / MediaQuery.textScalerOf(context).scale(1);
        if (roomy < 250) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: RidgeSpace.l,
            children: [venue, place],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: venue),
            const SizedBox(width: RidgeSpace.l),
            Flexible(flex: 2, child: place),
          ],
        );
      },
    );
  }
}

/// Reading and writing time to scale.
class _ExamTime extends StatelessWidget {
  const _ExamTime({required this.info, required this.paint});

  final ExamDetails info;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) {
    final reading = info.readingMinutes, writing = info.writingMinutes;
    final light = Color.alphaBlend(
      paint.tone.withValues(alpha: .38),
      context.isNight ? context.rc.raised : context.rc.surface,
    );
    Widget part(String label, int? minutes, Color color) => MergeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 7),
          Text(label, style: context.type.meta),
          const SizedBox(width: 6),
          Flexible(
            child: Text(examDuration(minutes), style: context.type.label),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MergeSemantics(
          child: Wrap(
            spacing: 6,
            children: [
              Text('Your time', style: context.type.label),
              Text(
                '${examDuration(info.totalMinutes)} in total',
                style: context.type.meta,
              ),
            ],
          ),
        ),
        if ((reading ?? 0) > 0 && (writing ?? 0) > 0) ...[
          const SizedBox(height: 10),
          Row(
            spacing: 3,
            children: [
              for (final (minutes, color) in [
                (reading!, light),
                (writing!, paint.tone),
              ])
                Expanded(
                  flex: minutes,
                  child: Container(
                    height: 10,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(RidgeRadius.tag),
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: RidgeSpace.xl,
          runSpacing: 6,
          children: [
            part('Reading', reading, light),
            part('Writing', writing, paint.tone),
          ],
        ),
      ],
    );
  }
}
