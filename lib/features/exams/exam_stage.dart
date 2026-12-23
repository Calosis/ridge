import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/exams/exam_changes.dart';
import '../../data/exams/exam_outlook.dart';
import '../../data/exams/exam_release.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/live/live.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'exam_dates.dart';
import 'exam_season_words.dart';
import 'exam_sync_widgets.dart' show examTimetableNote;

/// The season of [exam], when UCT's own page says whether its timetable is
/// provisional or final. [now] is campus time.
ExamSeason? stagedSeason(LiveData live, StudentEvent exam, DateTime now) {
  final start = exam.start;
  if (start == null) return null;

  final season = live.examOutlook(now).seasonOf(uctTime(start));
  return season?.stage == ExamStage.provisional ||
          season?.stage == ExamStage.finalVersion
      ? season
      : null;
}

/// Says whether these dates can still change, before somebody books a flight.
/// Draws nothing while UCT does not say so.
class ExamStageNote extends StatefulWidget {
  const ExamStageNote({
    super.key,
    required this.store,
    required this.exam,
    this.small = false,
  });

  final CampusStore store;
  final StudentEvent exam;

  /// Only "Provisional", where the exam is one of many things.
  final bool small;

  @override
  State<ExamStageNote> createState() => _ExamStageNoteState();
}

class _ExamStageNoteState extends State<ExamStageNote> {
  LiveData get live => widget.store.live;

  @override
  void initState() {
    super.initState();
    live.examNotice.open();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: live.examChanges,
    builder: (context, _) {
      final now = ClockScope.now(context);
      final season = stagedSeason(live, widget.exam, now);
      final provisional = season?.stage == ExamStage.provisional;
      if (season == null || widget.small && !provisional) {
        return const SizedBox.shrink();
      }
      if (widget.small) {
        return const Padding(
          padding: EdgeInsets.only(top: 10),
          child: RidgeTag(
            'Provisional',
            icon: PhosphorIconsRegular.pencilSimple,
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: RidgeSpace.l),
        child: provisional
            ? RidgeNote(
                provisionalWarning(season, now),
                title: 'This timetable is provisional',
              )
            : Align(
                alignment: Alignment.centerLeft,
                child: RidgeTag(
                  'Final timetable',
                  icon: PhosphorIconsRegular.check,
                  color: context.rc.fynbos,
                ),
              ),
      );
    },
  );
}

/// The one line under [exam] where it stands among other things: what moved, or
/// else that its times may be old. [now] is campus time.
String? examNote(ExamSync sync, StudentEvent exam, DateTime now) =>
    changeWords(sync.changesOf(exam), now) ?? examTimetableNote(sync, now);

/// "Venue changed. It was Example Hall." Null when nothing did. [now] is campus
/// time.
String? changeWords(List<ExamChange> changes, DateTime now) {
  if (changes.isEmpty) return null;

  if (changes.length > 1) return '${changedParts(changes)} changed.';

  final change = changes.single;
  final before = switch (change.part) {
    ExamPart.day || ExamPart.time => switch (DateTime.tryParse(change.before)) {
      final at? => examMoment(at, withDay: change.part == ExamPart.day),
      null => '',
    },
    _ => change.before,
  };
  return before.isEmpty
      ? '${change.part.label} added.'
      : '${change.part.label} changed. It was $before.';
}
