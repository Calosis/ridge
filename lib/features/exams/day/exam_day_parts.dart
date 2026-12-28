import 'package:material_ui/material_ui.dart';

import '../../../core/campus_clock.dart';
import '../../../data/exams/exam_day.dart';
import '../../../data/exams/exam_way.dart';
import '../../../data/portal/student_models.dart' show clockTime;
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../exam_cards.dart' show examReference;
import 'exam_day_facts.dart';

/// "Exam tomorrow", "Exam today", "Exam now", or the day when it is further
/// away.
String examDayStatus(ExamDay day, ExamPaper paper) {
  if (day.isToday) {
    return paper.overBy(day.now)
        ? 'Exam over'
        : paper.begunBy(day.now)
        ? 'Exam now'
        : 'Exam today';
  }
  return switch (day.daysAway) {
    1 => 'Exam tomorrow',
    < 0 => 'Past exam',
    final days => 'Exam in $days days',
  };
}

/// "14:00 to 16:15".
String examHoursOf(ExamPaper paper) => [
  clockTime(paper.start),
  if (paper.end case final end?) clockTime(end),
].join(' to ');

/// Whether words on a picture have become too large for it, and go on paper.
bool examWordsOnPaper(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(20) > 20 * 1.3;

/// Names are large already. Any larger, and long words would break.
TextScaler _nameScaler(BuildContext context) =>
    MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6);

/// Which exam it is.
class ExamDayName extends StatelessWidget {
  const ExamDayName(this.paper, {super.key});

  final ExamPaper paper;

  @override
  Widget build(BuildContext context) {
    final code = paper.event.courseCode;
    final reference = [
      ?examReference(paper.info),
      if (paper.isOwn) 'Added by you',
    ].join(' · ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                paper.info.subject.isEmpty ? 'Exam' : paper.info.subject,
                maxLines: 4,
                textScaler: _nameScaler(context),
                overflow: TextOverflow.ellipsis,
                style: context.type.heading,
              ),
              if (reference.isNotEmpty) ...[
                const SizedBox(height: RidgeSpace.xs),
                Text(reference, style: context.type.code),
              ],
            ],
          ),
        ),
        // With large text the words need its room, and they say it too.
        if (code.isNotEmpty && !examWordsOnPaper(context)) ...[
          const SizedBox(width: RidgeSpace.m),
          RidgeCourseMark(code),
        ],
      ],
    );
  }
}

/// Where to go and which desk, to be read while walking.
class ExamDayPlace extends StatelessWidget {
  const ExamDayPlace(this.paper, {super.key, this.after});

  final ExamPaper paper;

  /// A button beside the venue.
  final Widget? after;

  @override
  Widget build(BuildContext context) {
    final type = context.type,
        quiet = type.lead.copyWith(color: context.rc.ink2);
    final seat = paper.info.seat;
    Widget part(String label, Widget child) => MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: type.meta),
          const SizedBox(height: RidgeSpace.xs),
          child,
        ],
      ),
    );
    final venue = part(
      'Venue',
      paper.info.venue.isEmpty
          ? Text('Not listed yet', style: quiet)
          : Text(
              paper.info.venue,
              textScaler: _nameScaler(context),
              style: type.heading,
            ),
    );
    if (paper.isOnline || paper.isOwn && seat == null) {
      return Row(
        children: [
          Expanded(child: venue),
          ?after,
        ],
      );
    }
    final desk = part(
      'Your seat',
      seat == null
          ? Text('Not listed yet', style: quiet)
          : FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(seat, style: type.figure(46)),
            ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(20) / 20;
        if (box.maxWidth / scale < 230) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RidgeSpace.l,
            children: [
              Row(
                children: [
                  Expanded(child: venue),
                  ?after,
                ],
              ),
              desk,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: venue),
            const SizedBox(width: RidgeSpace.l),
            Expanded(flex: 4, child: desk),
          ],
        );
      },
    );
  }
}

/// When to leave, in one line and what stands behind it.
({String title, String detail}) examWayWords(ExamWay way) {
  final from = way.from.name;
  final bus = way.journey;
  if (way.isInTime) {
    if (bus != null && way.isFromStop) {
      return (
        title: 'Be at $from by ${clockTime(way.leave)}',
        detail:
            'for ${busName(bus)} at ${clockTime(bus.departure)}, to be there '
            'by ${clockTime(way.aim)}',
      );
    }
    return (
      title: 'Leave by ${clockTime(way.leave)}',
      detail: bus == null
          ? 'to be there at ${clockTime(way.aim)}, on foot from $from'
          : 'to be there by ${clockTime(way.aim)}, with ${busName(bus)} from '
                '$from at ${clockTime(bus.departure)}',
    );
  }
  return bus == null
      ? (
          title: 'About ${way.walk} min on foot',
          detail: 'from $from, there at about ${clockTime(way.arrive)}',
        )
      : (
          title: 'Next ${busName(bus)} at ${clockTime(bus.departure)}',
          detail: 'from $from, there at about ${clockTime(way.arrive)}',
        );
}

/// One moment of the day. A null time stands under the one before.
typedef ExamMoment = ({DateTime at, String title, String? detail});

/// Moments in order, with their times in one straight column. What is over is
/// quieter.
class ExamMoments extends StatelessWidget {
  const ExamMoments(this.moments, {super.key});

  final List<ExamMoment> moments;

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final scaler = MediaQuery.textScalerOf(context);
    final c = context.rc;
    return LayoutBuilder(
      builder: (context, box) {
        final column = scaler.scale(62);
        // With large text the words need the whole width.
        final stacked = box.maxWidth - column < scaler.scale(150);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, moment) in moments.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : RidgeSpace.l),
                child: MergeSemantics(
                  child: _row(
                    context,
                    moment,
                    over: moment.at.isBefore(now) ? c.ink3 : null,
                    column: stacked ? null : column,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _row(
    BuildContext context,
    ExamMoment moment, {
    required Color? over,
    required double? column,
  }) {
    final type = context.type;
    final time = Text(
      clockTime(moment.at),
      style: type.figure(19, tabular: true).copyWith(color: over),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(moment.title, style: type.lead.copyWith(color: over)),
        if (moment.detail case final detail?) Text(detail, style: type.meta),
      ],
    );
    return column == null
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [time, words],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              SizedBox(width: column, child: time),
              Expanded(child: words),
            ],
          );
  }
}
