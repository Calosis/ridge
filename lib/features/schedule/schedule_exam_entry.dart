import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../exams/exam_widgets.dart';

/// The way to the exam timetable, with what is in it: "3 exams, first in
/// 12 days". A problem with those exams is told here and nowhere else.
///
/// For most of the year there is no exam ahead, and nothing to say here. Hub
/// and Search lead to Exams all year.
class ScheduleExamEntry extends StatelessWidget {
  const ScheduleExamEntry({
    super.key,
    required this.sync,
    required this.onOpen,
  });

  final ExamSync sync;
  final VoidCallback onOpen;

  /// [now] is campus time.
  static bool isNeeded(ExamSync sync, DateTime now) => examsAhead(sync, now);

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final now = ClockScope.now(context);
    final portal = sync.portal;
    final ahead = upcomingExams(
      portal.examEvents,
      now.subtract(const Duration(hours: 2)),
    );
    final warning = examTimetableNote(sync, now);
    final title = ahead.length == 1 ? '1 exam' : '${ahead.length} exams';
    final detail = _first(ahead.first, ahead.length, now);
    final tone = c.course(ahead.first.courseCode);
    return RidgeCard(
      key: const ValueKey('calendar-all-exams'),
      padding: const EdgeInsets.fromLTRB(12, 9, 14, 9),
      onTap: onOpen,
      child: Row(
        children: [
          RidgeGlyph(PhosphorIconsDuotone.exam, color: tone, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 7,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(title, style: context.type.label),
                    Text(detail, style: context.type.meta),
                  ],
                ),
                if (warning != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: QuietWarning(warning),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(PhosphorIconsRegular.caretRight, size: 16, color: c.ink3),
        ],
      ),
    );
  }

  static String _first(StudentEvent exam, int count, DateTime now) {
    final countdown = examCountdown(exam, now);
    if (countdown == 'In progress') return 'On now';

    final when = countdown[0].toLowerCase() + countdown.substring(1);
    return count == 1 ? '${countdown[0]}${when.substring(1)}' : 'First $when';
  }
}
