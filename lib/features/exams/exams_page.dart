import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_refresh.dart';
import '../services/uct_web_page.dart';
import '../student/student_login_page.dart';
import 'exam_widgets.dart';

class ExamsPage extends StatelessWidget {
  const ExamsPage({super.key, required this.sync, this.store});

  final ExamSync sync;
  final CampusStore? store;

  Future<void> _continue(BuildContext context) async {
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

  Future<void> _connect(BuildContext context, {bool official = false}) async {
    if (!sync.portal.authenticated) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => StudentLoginPage(portal: sync.portal),
        ),
      );
    }
    if (!context.mounted || !sync.portal.authenticated) return;
    if (!official && !sync.needsInteraction) await sync.refresh();
    if (context.mounted && (official || sync.needsInteraction)) {
      await _continue(context);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([sync, sync.portal]),
    builder: (context, _) {
      final c = context.rc;
      final now = ClockScope.now(context);
      final instant = now.subtract(const Duration(hours: 2));
      final portal = sync.portal;
      final future = upcomingExams(portal.examEvents, instant);
      final past =
          portal.examEvents
              .where(
                (e) => e.start != null && !(e.end ?? e.start)!.isAfter(instant),
              )
              .toList()
            ..sort((a, b) => b.start!.compareTo(a.start!));
      final needsConnection = !portal.authenticated || sync.needsInteraction;
      return Scaffold(
        appBar: AppBar(title: const Text('Exam timetable')),
        body: RidgeRefresh(
          onRefresh: sync.refresh,
          refreshing: sync.loading,
          refreshLabel: portal.examsUpdated == null
              ? 'Loading exams'
              : 'Refreshing exams',
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            children: [
              Text(
                '${future.isNotEmpty
                    ? uctTime(future.first.start!).year
                    : past.isNotEmpty
                    ? uctTime(past.first.start!).year
                    : now.year} · UCT EXAMINATIONS',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 1,
                  color: c.ink2,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Your exam plan.',
                style: RidgeType.display(36, color: c.ink),
              ),
              const SizedBox(height: 24),
              ExamSyncPanel(sync: sync),
              const SizedBox(height: 10),
              RidgeButton(
                label: !portal.authenticated
                    ? 'Sign in with UCT'
                    : sync.needsInteraction
                    ? 'Continue with UCT'
                    : 'Refresh timetable',
                icon: needsConnection
                    ? Icons.link_rounded
                    : Icons.refresh_rounded,
                onPressed: sync.loading || sync.interactive
                    ? null
                    : needsConnection || portal.examsUpdated == null
                    ? () => _connect(context)
                    : sync.refresh,
              ),
              const SizedBox(height: 28),
              if (future.isNotEmpty) ...[
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    Text(
                      'Coming up',
                      style: RidgeType.display(25, color: c.ink),
                    ),
                    Text(
                      '${future.length} remaining',
                      style: TextStyle(fontSize: 12, color: c.ink2),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                for (var i = 0; i < future.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: RidgeEntrance(
                      order: i,
                      child: ExamAgendaCard(
                        event: future[i],
                        onTap: () =>
                            showExamDetail(context, future[i], store: store),
                      ),
                    ),
                  ),
              ] else if (portal.examsUpdated != null)
                RidgeCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.task_alt, color: c.fynbos, size: 28),
                      const SizedBox(height: 16),
                      Text(
                        past.isEmpty
                            ? 'No exams published yet.'
                            : 'This cycle is complete.',
                        style: RidgeType.display(25, color: c.ink),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        past.isEmpty
                            ? 'Your exams will appear here when UCT publishes them.'
                            : 'Your published exams have finished. Previous exam dates are kept below for reference.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: c.ink2,
                        ),
                      ),
                    ],
                  ),
                ),
              if (past.isNotEmpty) ...[
                const SizedBox(height: 12),
                Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(top: 12),
                    title: Text(
                      'Past exams',
                      style: RidgeType.display(23, color: c.ink2),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${past.length}', style: TextStyle(color: c.ink2)),
                        const SizedBox(width: 8),
                        Icon(Icons.expand_more, color: c.ink2),
                      ],
                    ),
                    children: [
                      for (final exam in past)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: ExamAgendaCard(
                            event: exam,
                            past: true,
                            onTap: () =>
                                showExamDetail(context, exam, store: store),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 22),
              TextButton.icon(
                onPressed: () => _connect(context, official: true),
                icon: const Icon(Icons.open_in_new, size: 15),
                label: const Text('Official UCT timetable'),
              ),
              Text(
                'Dates, times and venues are supplied by UCT. Check for changes before exam day.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, height: 1.5, color: c.ink2),
              ),
            ],
          ),
        ),
      );
    },
  );
}
