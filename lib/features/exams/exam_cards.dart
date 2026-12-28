import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../schedule/find_venue.dart';
import 'exam_dates.dart';
import 'exam_stage.dart';
import 'exam_detail_sheet.dart';

/// An exam as one object, described the same way on Today, in the schedule and
/// in the exam timetable: when, then what, where and which seat.
class ExamCard extends StatelessWidget {
  const ExamCard({
    super.key,
    required this.event,
    this.store,
    this.note,
    this.dated = true,
    this.named = true,
    this.staged = true,
    this.roomy = false,
    this.onTap,
  });

  final StudentEvent event;

  /// Adds directions to the venue.
  final CampusStore? store;

  /// One quiet warning about these details, such as [examTimetableNote].
  final String? note;

  /// See [examStatus].
  final bool dated;
  final bool named;

  /// Says "Provisional" while UCT does. Off where the page says it once for
  /// all of them.
  final bool staged;

  /// See [RidgeClassCard.roomy].
  final bool roomy;

  /// Opens the exam's details when omitted.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final info = ExamDetails(event);
    final end = event.end;
    final over = !(end ?? event.start)!.isAfter(
      now.subtract(const Duration(hours: 2)),
    );
    final campus = store;
    return RidgeClassCard(
      key: ValueKey('exam-card-${event.courseCode}-${event.start}'),
      eyebrow: examStatus(event, now, dated: dated, named: named),
      title: info.subject.isEmpty ? 'Exam' : info.subject,
      detail: examReference(info),
      start: uctTime(event.start!),
      end: end == null ? null : uctTime(end),
      now: now,
      paint: context.rc.coursePaint(event.courseCode),
      mark: event.courseCode.isEmpty ? null : RidgeCourseMark(event.courseCode),
      venue: info.venue,
      venueFallback: 'No venue listed',
      roomy: roomy,
      onVenue: campus == null
          ? null
          : () => findVenue(context, campus, info.venue),
      onTap: onTap ?? () => showExamDetail(context, event, store: store),
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExamSeat(info.seat, color: over ? context.rc.ink3 : context.rc.ink2),
          if (campus != null && staged && !over)
            ExamStageNote(store: campus, exam: event, small: true),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: QuietWarning(note!),
            ),
        ],
      ),
    );
  }
}

/// "ABC1234S · Paper 1". Null when it would repeat the title or say nothing.
String? examReference(ExamDetails info) {
  final parts = [
    if (info.event.courseCode.isNotEmpty) info.event.courseCode,
    ?info.paper,
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// The seat number, large enough to read while looking for the desk.
class ExamSeat extends StatelessWidget {
  const ExamSeat(this.seat, {super.key, required this.color});

  final String? seat;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final seat = this.seat;
    return MergeSemantics(
      child: Row(
        children: [
          Icon(
            seat == null
                ? PhosphorIconsRegular.armchair
                : PhosphorIconsFill.armchair,
            size: 17,
            color: seat == null ? context.rc.ink3 : color,
          ),
          const SizedBox(width: 6),
          if (seat == null)
            Flexible(child: Text('No seat listed', style: context.type.meta))
          else ...[
            Text('Seat', style: context.type.label),
            const SizedBox(width: 8),
            Flexible(child: Text(seat, style: context.type.figure(28))),
          ],
        ],
      ),
    );
  }
}

/// One line that says the information next to it may be wrong.
class QuietWarning extends StatelessWidget {
  const QuietWarning(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Icon(
          PhosphorIconsFill.warning,
          size: 15,
          color: context.rc.amber,
        ),
      ),
      const SizedBox(width: 6),
      Flexible(child: Text(message, style: context.type.meta)),
    ],
  );
}
