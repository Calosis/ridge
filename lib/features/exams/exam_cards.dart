import 'package:material_ui/material_ui.dart';

import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'exam_dates.dart';
import 'exam_detail_sheet.dart';
import 'exam_metadata.dart';

class ExamAgendaCard extends StatelessWidget {
  const ExamAgendaCard({
    super.key,
    required this.event,
    this.onTap,
    this.past = false,
    this.instant,
  });

  final StudentEvent event;
  final VoidCallback? onTap;
  final bool past;
  final DateTime? instant;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final info = ExamDetails(event);
    final now = ClockScope.now(context);
    final complete = isExamComplete(
      event,
      instant ?? now.subtract(const Duration(hours: 2)),
    );
    final historical = past || complete;
    final statusColor = complete ? c.fynbos : c.ink2;
    return RidgeCard(
      key: ValueKey('exam-card-${event.courseCode}-${event.start}'),
      onTap: onTap ?? () => showExamDetail(context, event),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      complete
                          ? Icons.check_circle_outline_rounded
                          : past
                          ? Icons.history_rounded
                          : Icons.assignment_outlined,
                      size: 15,
                      color: statusColor,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        complete
                            ? 'COMPLETED'
                            : past
                            ? 'PAST EXAM'
                            : 'EXAM',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!historical) ...[
                const SizedBox(width: 12),
                Flexible(
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: c.sunk.withValues(alpha: .65),
                      shape: const StadiumBorder(),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Text(
                        examCountdown(event, now),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.courseCode.isEmpty
                          ? 'Examination'
                          : event.courseCode,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      info.subject,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: c.ink2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.north_east, size: 16, color: c.ink3),
            ],
          ),
          const SizedBox(height: 12),
          _ExamCardDetails(info: info),
        ],
      ),
    );
  }
}

class _ExamCardDetails extends StatelessWidget {
  const _ExamCardDetails({required this.info});

  final ExamDetails info;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final event = info.event;
    final end = event.end;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: c.atlantic.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  ExamMeta(
                    icon: Icons.calendar_today_outlined,
                    text: examDate(event, shortMonth: true),
                    color: c.ink,
                    iconColor: c.atlantic,
                    weight: FontWeight.w600,
                  ),
                  ExamMeta(
                    icon: Icons.schedule,
                    text:
                        '${hhmm(event.start!)}${end == null ? '' : '–${hhmm(end)}'}',
                    color: c.ink,
                    iconColor: c.atlantic,
                    weight: FontWeight.w700,
                  ),
                ],
              ),
            ),
            if (info.paper case final paper?) ExamPaperLabel(paper: paper),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 8,
          children: [
            ExamMeta(
              icon: Icons.place_outlined,
              text: info.venue.isEmpty ? 'Venue not provided' : info.venue,
              color: info.venue.isEmpty ? c.ink2 : c.ink,
              iconColor: info.venue.isEmpty ? c.ink2 : c.fynbos,
              weight: info.venue.isEmpty ? null : FontWeight.w600,
            ),
            ExamMeta(
              icon: Icons.event_seat_outlined,
              text: info.seat == null
                  ? 'Seat not specified'
                  : 'Seat ${info.seat}',
              color: info.seat == null ? c.ink2 : c.ink,
              iconColor: info.seat == null ? c.ink2 : c.fynbos,
              weight: info.seat == null ? null : FontWeight.w600,
            ),
          ],
        ),
      ],
    );
  }
}

class ExamHomeCard extends StatelessWidget {
  const ExamHomeCard({
    super.key,
    required this.event,
    required this.remaining,
    required this.onTap,
    this.warning,
  });

  final StudentEvent event;
  final int remaining;
  final VoidCallback onTap;
  final String? warning;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final info = ExamDetails(event);
    final countdown = examCountdown(event, ClockScope.now(context));
    return RidgeCard(
      key: const ValueKey('home-next-exam'),
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: c.amber.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.assignment_outlined,
                  size: 18,
                  color: c.amber,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  countdown == 'In progress' ? 'Exam in progress' : 'Next exam',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: c.ink2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: c.sunk.withValues(alpha: .65),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  countdown,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: c.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(event.courseCode, style: RidgeType.display(30, color: c.ink)),
          const SizedBox(height: 7),
          Text(
            info.subject,
            style: TextStyle(fontSize: 14, color: c.ink2, height: 1.45),
          ),
          const SizedBox(height: 20),
          _ExamCardDetails(info: info),
          const SizedBox(height: 18),
          Divider(height: 1, color: c.line.withValues(alpha: .7)),
          const SizedBox(height: 13),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  warning ??
                      '$remaining ${remaining == 1 ? 'exam' : 'exams'} ahead',
                  style: TextStyle(fontSize: 11.5, height: 1.4, color: c.ink2),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'View exams',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.arrow_forward, size: 15, color: c.ink),
            ],
          ),
        ],
      ),
    );
  }
}
