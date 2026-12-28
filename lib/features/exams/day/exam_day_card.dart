import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../app/campus_store.dart';
import '../../../data/exams/exam_day.dart';
import '../../../data/shuttles/shuttle_departures.dart' show shuttleFreshness;
import '../../../data/portal/student_models.dart' show clockTime;
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_navigation.dart';
import '../../schedule/find_venue.dart';
import '../exam_cards.dart' show QuietWarning;
import '../exam_stage.dart' show examNote;
import 'exam_day_facts.dart';
import 'exam_day_page.dart';
import 'exam_day_parts.dart';
import 'exam_day_scene.dart';

/// The first thing on Home on the day of an exam, and from the evening before:
/// when, where, which seat and when to leave. The rest is on [ExamDayPage].
class ExamDayCard extends StatelessWidget {
  const ExamDayCard({super.key, required this.day, required this.store});

  final ExamDay day;
  final CampusStore store;

  static const _inside = 20.0, _top = 16.0;

  @override
  Widget build(BuildContext context) {
    final c = context.rc, type = context.type;
    final paper = day.lead, now = day.now;
    final trip = ExamTrip.of(store, paper, now);
    final onPaper = examWordsOnPaper(context);
    final note = paper.isOwn
        ? null
        : examNote(store.examSync, paper.event, now);
    final way = switch (trip.way) {
      final way? => examWayWords(way),
      null => null,
    };
    void open() =>
        ridgePush<void>(context, ExamDayPage(store: store, day: day.day));

    return RidgeCard(
      padding: EdgeInsets.zero,
      onTap: open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final scale = ExamDayScene.scaleFor(box.maxWidth);
              final narrow = box.maxWidth < 330;
              // As much wall as the words need, over the desks.
              final wall =
                  _top +
                  _When.heightOf(context, narrow ? 44 : 52) +
                  RidgeSpace.s;
              return SizedBox(
                height: onPaper
                    ? 116
                    : math.max(
                        ExamDayScene.heightOf(scale) + _top,
                        wall + ExamDayScene.desksOf(scale),
                      ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ExamDayScene(
                      paper: paper,
                      ground: c.surface,
                      scale: onPaper ? .72 : scale,
                      calm: onPaper
                          ? Size.zero
                          : Size(narrow ? 204 : 232, wall),
                    ),
                    if (!onPaper)
                      Positioned(
                        left: _inside,
                        top: _top,
                        child: _When(
                          day: day,
                          paper: paper,
                          size: narrow ? 44 : 52,
                          ink: ExamDayScene.ink(context, paper),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(_inside, 18, _inside, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (onPaper) ...[
                  _When(day: day, paper: paper, ink: c.ink),
                  const SizedBox(height: RidgeSpace.l),
                ],
                ExamDayName(paper),
                const SizedBox(height: RidgeSpace.l),
                ExamDayPlace(
                  paper,
                  after: paper.hasVenue && paper.isOwn
                      ? RidgeRoundButton(
                          icon: PhosphorIconsRegular.personSimpleWalk,
                          label: 'Find ${paper.info.venue}',
                          color: c.link,
                          background: context.isNight ? c.line : c.sunk,
                          onTap: () =>
                              findVenue(context, store, paper.info.venue),
                        )
                      : null,
                ),
                if (paper.waitsForSeat) ...[
                  const SizedBox(height: RidgeSpace.m),
                  Text(
                    'No seat from UCT yet. Pull down to look again.',
                    style: type.meta,
                  ),
                ],
                if (note != null) ...[
                  const SizedBox(height: RidgeSpace.m),
                  QuietWarning(note),
                ],
                for (final later in day.later) ...[
                  const SizedBox(height: RidgeSpace.m),
                  Text(
                    'After that ${later.info.subject} at '
                    '${clockTime(later.start)}',
                    style: type.meta,
                  ),
                ],
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: c.line.withValues(alpha: .7)),
          Padding(
            padding: const EdgeInsets.fromLTRB(_inside, 14, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: way == null
                      ? Text(
                          paper.begunBy(now)
                              ? 'Everything about today'
                              : trip.located
                              ? 'The way there and what to bring'
                              : paper.isAtUct
                              ? 'What to bring, and the hours'
                              : 'More about the day',
                          style: type.lead,
                        )
                      : MergeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(way.title, style: type.heading),
                              const SizedBox(height: 2),
                              Text(way.detail, style: type.meta),
                              if (oldTimes(trip.way!, now)
                                  case (:final readAt)?)
                                Text(
                                  shuttleFreshness(readAt, now),
                                  style: type.meta,
                                ),
                            ],
                          ),
                        ),
                ),
                const SizedBox(width: RidgeSpace.m),
                Icon(PhosphorIconsRegular.caretRight, size: 16, color: c.ink3),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The one answer on the wall.
class _When extends StatelessWidget {
  const _When({
    required this.day,
    required this.paper,
    required this.ink,
    this.size = 52,
  });

  final ExamDay day;
  final ExamPaper paper;
  final Color ink;
  final double size;

  /// Its two lines with a time of [size].
  static double heightOf(BuildContext context, double size) =>
      MediaQuery.textScalerOf(context).scale(26 + size * 1.12);

  @override
  Widget build(BuildContext context) {
    final type = context.type, end = paper.end;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            examDayStatus(day, paper),
            style: type.lead.copyWith(color: ink),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: RidgeSpace.s,
            children: [
              // A time stays in one piece, also with the largest text.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  clockTime(paper.start),
                  style: type.figure(size).copyWith(color: ink),
                ),
              ),
              if (end != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'to ${clockTime(end)}',
                    style: type.lead.copyWith(color: ink),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
