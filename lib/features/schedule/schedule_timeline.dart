import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../data/exams/exam_details.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../exams/exam_widgets.dart';

class ScheduleTimeline extends StatelessWidget {
  const ScheduleTimeline({
    super.key,
    required this.events,
    required this.date,
    required this.now,
    this.store,
  });

  final List<StudentEvent> events;
  final DateTime date;
  final DateTime now;
  final CampusStore? store;

  static String? eventKind(StudentEvent event) {
    final code = RegExp(
      r'/([A-Z]+)\s*$',
      caseSensitive: false,
    ).firstMatch(event.title)?.group(1)?.toUpperCase();
    return switch (code ?? event.details.trim().toUpperCase()) {
      'LEC' => 'Lecture',
      'WKS' => 'Workshop',
      'TUT' => 'Tutorial',
      'PRA' || 'PRAC' => 'Practical',
      'LAB' => 'Lab',
      'SEM' => 'Seminar',
      'EXAM' => 'Exam',
      'TEST' => 'Test',
      _ => null,
    };
  }

  static String? duration(StudentEvent event) {
    if (event.start == null || event.end == null) return null;

    final minutes = event.end!.difference(event.start!).inMinutes;
    if (minutes <= 0) return null;

    final hours = minutes ~/ 60, rest = minutes % 60;
    return [if (hours > 0) '$hours hr', if (rest > 0) '$rest min'].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final sorted = events.where((e) => e.start != null).toList()
      ..sort((a, b) => a.start!.compareTo(b.start!));
    final railWidth = MediaQuery.textScalerOf(context)
        .scale(58)
        .clamp(58.0, 82.0);
    return Column(
      children: [
        for (var i = 0; i < sorted.length; i++) ...[
          RidgeEntrance(
            replay: date,
            order: i,
            child: _agendaRow(context, sorted[i], railWidth),
          ),
          if (i < sorted.length - 1)
            Divider(height: 1, color: context.rc.line.withValues(alpha: .65)),
        ],
      ],
    );
  }

  Widget _agendaRow(
    BuildContext context,
    StudentEvent event,
    double railWidth,
  ) {
    final c = context.rc;
    final kind = eventKind(event), length = duration(event);
    final title = kind != null && event.courseCode.isNotEmpty
        ? event.courseCode
        : event.title;
    final sameDate =
        date.year == now.year && date.month == now.month && date.day == now.day;
    final instant = now.subtract(const Duration(hours: 2));
    final happening =
        sameDate &&
        !instant.isBefore(event.start!) &&
        event.end != null &&
        instant.isBefore(event.end!);
    if (isExamEvent(event)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: ExamAgendaCard(
          event: event,
          onTap: () => _detail(context, event),
          past: !(event.end ?? event.start)!.isAfter(instant),
          instant: instant,
        ),
      );
    }

    return Material(
      key: ValueKey('schedule-row-${event.title}-${event.start}'),
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => _detail(context, event),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: railWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hhmm(event.start!),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      if (event.end != null &&
                          event.end!.isAfter(event.start!)) ...[
                        const SizedBox(height: 5),
                        Text(
                          hhmm(event.end!),
                          style: TextStyle(fontSize: 11, color: c.ink2),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: c.course(event.courseCode),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              title.isEmpty ? 'Calendar event' : title,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -.2,
                                color: c.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (kind != null || length != null || happening) ...[
                        const SizedBox(height: 5),
                        Padding(
                          padding: const EdgeInsets.only(left: 14),
                          child: Text(
                            [if (happening) 'Now', ?kind, ?length].join(' · '),
                            style: TextStyle(
                              fontSize: 12,
                              color: happening ? c.fynbos : c.ink2,
                            ),
                          ),
                        ),
                      ],
                      if (event.location.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.only(left: 14),
                          child: Text(
                            event.location,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              color: c.ink2,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _detail(BuildContext context, StudentEvent e) {
    if (isExamEvent(e)) {
      showExamDetail(context, e, store: store);
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  e.courseCode,
                  style: RidgeType.mono(color: context.rc.course(e.courseCode)),
                ),
                const SizedBox(height: 8),
                Text(e.title, style: RidgeType.display(28)),
                const SizedBox(height: 20),
                Text(
                  [
                    '${hhmm(e.start!)} – ${hhmm(e.end ?? e.start!)}',
                    if (e.location.isNotEmpty) e.location,
                  ].join(' · '),
                ),
                if (e.teacher.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(e.teacher),
                ],
                if (e.details.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(e.details),
                ],
                if (Uri.tryParse(e.meeting)?.scheme == 'https') ...[
                  const SizedBox(height: 20),
                  RidgeButton(
                    label: 'Join online',
                    onPressed: () => openLink(context, e.meeting),
                  ),
                ],
                if (Uri.tryParse(e.locationUrl)?.scheme == 'https') ...[
                  const SizedBox(height: 12),
                  RidgeButton(
                    label: 'Find this venue',
                    onPressed: () => openLink(context, e.locationUrl),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact date controls with native focus, ink, and tactile press feedback.
