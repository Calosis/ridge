import 'package:material_ui/material_ui.dart';

import '../../core/campus_clock.dart';
import '../../data/exams/exam_sync.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../services/uct_web_page.dart';
import 'exam_dates.dart';

class StaleExamWarning extends StatelessWidget {
  const StaleExamWarning({super.key, required this.sync});

  final ExamSync sync;

  Future<void> _open(BuildContext context) async {
    final generation = sync.portal.generation;
    sync.beginInteraction();
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => UctWebPage(
            title: 'UCT examinations',
            url: examStudentUrl,
            onPageHtml: (source) {
              sync.importPage(source, generation);
            },
          ),
        ),
      );
    } finally {
      sync.endInteraction();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!examTimetableIsStale(
      sync.portal.examsUpdated,
      ClockScope.now(context).subtract(const Duration(hours: 2)),
    )) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Icon(Icons.warning_amber_rounded, color: context.rc.amber),
        const SizedBox(height: 6),
        const Text(staleExamTimetableWarning),
        TextButton.icon(
          onPressed: () => _open(context),
          icon: const Icon(Icons.open_in_new, size: 16),
          label: const Text('Official UCT timetable'),
        ),
      ],
    );
  }
}

class ExamSyncPanel extends StatelessWidget {
  const ExamSyncPanel({super.key, required this.sync});

  final ExamSync sync;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final now = ClockScope.now(context);
    final portal = sync.portal;
    final checked = portal.examsUpdated;
    final stale =
        checked != null &&
        now.subtract(const Duration(hours: 2)).difference(checked) >
            const Duration(minutes: 15);
    final (title, icon, color, detail) = switch (sync) {
      ExamSync(loading: true) => (
        'Checking for updates',
        Icons.sync_rounded,
        c.atlantic,
        null,
      ),
      _ when !portal.authenticated => (
        checked == null
            ? 'Connect your exam timetable'
            : 'Saved on this device',
        Icons.lock_outline_rounded,
        c.amber,
        'Sign in with UCT to check for updates.',
      ),
      ExamSync(needsInteraction: true) => (
        'UCT confirmation needed',
        Icons.info_outline_rounded,
        c.amber,
        'Confirm your connection with UCT to sync your exams.',
      ),
      ExamSync(error: final String error) => (
        'Exam updates need attention',
        Icons.warning_amber_rounded,
        c.amber,
        error,
      ),
      _ when checked == null => (
        'Timetable hasn’t been checked',
        Icons.assignment_outlined,
        c.atlantic,
        null,
      ),
      _ when stale => (
        'Check for exam updates',
        Icons.history_rounded,
        c.amber,
        null,
      ),
      _ => ('Up to date', Icons.check_rounded, c.fynbos, null),
    };

    return RidgeCard(
      key: const ValueKey('exam-connection-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              RidgeGlyph(icon, color: color, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    if (checked != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          examCheckedAt(checked, now),
                          style: TextStyle(fontSize: 12, color: c.ink2),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (detail != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                detail,
                style: TextStyle(fontSize: 12, height: 1.5, color: c.ink2),
              ),
            ),
          StaleExamWarning(sync: sync),
        ],
      ),
    );
  }
}
