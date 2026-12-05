import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_navigation.dart';
import '../campus/campus_explorer.dart';
import '../campus/live_campus_page.dart';
import 'exam_completion.dart';
import 'exam_dates.dart';
import 'exam_metadata.dart';

Future<void> showExamDetail(
  BuildContext context,
  StudentEvent event, {
  CampusStore? store,
}) {
  final instant = ClockScope.now(context).subtract(const Duration(hours: 2));
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) =>
        ExamDetailSheet(event: event, instant: instant, store: store),
  );
}

class ExamDetailSheet extends StatelessWidget {
  const ExamDetailSheet({
    super.key,
    required this.event,
    this.instant,
    this.store,
  });

  final StudentEvent event;
  final DateTime? instant;
  final CampusStore? store;

  void _openVenue(BuildContext context, CampusStore store, String venue) {
    final place = CampusExplorer(store.content).matchVenue(venue);
    ridgePush<void>(
      context,
      Scaffold(
        appBar: AppBar(title: const Text('Campus map')),
        body: LiveCampusPage(
          store: store,
          initialPosition: place?.id,
          initialSearch: place == null ? venue : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final info = ExamDetails(event);
    final campus = store;
    final seat = info.seat;
    final paper = info.paper;
    final canOpenVenue = campus != null && info.venue.isNotEmpty;
    final viewedAt =
        instant ?? ClockScope.now(context).subtract(const Duration(hours: 2));
    final complete = isExamComplete(event, viewedAt);
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: FittedBox(
                      alignment: AlignmentDirectional.centerStart,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        event.courseCode.isEmpty
                            ? 'Examination'
                            : event.courseCode,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 30,
                          height: 1.1,
                          letterSpacing: -.7,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Close exam details',
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close, size: 20, color: c.ink2),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              info.subject,
              style: TextStyle(fontSize: 16, height: 1.4, color: c.ink2),
            ),
            if (paper != null || complete) ...[
              const SizedBox(height: 9),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (paper != null) ExamPaperLabel(paper: paper),
                  if (complete)
                    ExamMeta(
                      icon: Icons.check,
                      text: 'Completed',
                      iconColor: c.fynbos,
                      weight: FontWeight.w600,
                    ),
                ],
              ),
            ],
            ExamCompletionMoment(event: event, instant: viewedAt),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: ShapeDecoration(
                color: c.sunk.withValues(alpha: .6),
                shape: ridgeShape(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${examDate(event)} ${uctTime(event.start!).year}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 28,
                    runSpacing: 16,
                    children: [
                      _ExamTime(label: 'Starts', value: hhmm(event.start!)),
                      if (event.end != null)
                        _ExamTime(label: 'Finishes', value: hhmm(event.end!)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'South Africa Standard Time · ${examDuration(info.totalMinutes)} total',
                    style: TextStyle(fontSize: 11, height: 1.5, color: c.ink2),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'WHERE TO BE',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                letterSpacing: 1,
                color: c.ink2,
              ),
            ),
            const SizedBox(height: 4),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: canOpenVenue
                  ? () => _openVenue(context, campus, info.venue)
                  : null,
              child: Semantics(
                hint: canOpenVenue ? 'Opens campus map' : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.place_outlined, size: 21, color: c.amber),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          info.venue.isEmpty
                              ? 'Venue not provided'
                              : info.venue,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: c.ink,
                          ),
                        ),
                      ),
                      if (canOpenVenue) ...[
                        const SizedBox(width: 8),
                        Icon(Icons.chevron_right, size: 20, color: c.ink2),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            if (seat == null)
              Text(
                'Seat not specified',
                style: TextStyle(fontSize: 13, color: c.ink2),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: c.fynbos.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.event_seat_outlined,
                            size: 19,
                            color: c.fynbos,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              'Your seat',
                              style: TextStyle(fontSize: 13, color: c.ink2),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: Text(
                        seat,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 22),
            Divider(color: c.line),
            const SizedBox(height: 16),
            Text(
              'YOUR EXAM TIME',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                letterSpacing: 1,
                color: c.ink2,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _DurationCell(
                    label: 'Reading',
                    value: examDuration(info.readingMinutes),
                    icon: Icons.menu_book_outlined,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _DurationCell(
                    label: 'Writing',
                    value: examDuration(info.writingMinutes),
                    icon: Icons.edit_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'From your official UCT examination timetable.',
              style: TextStyle(fontSize: 11, color: c.ink2),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExamTime extends StatelessWidget {
  const _ExamTime({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(fontSize: 11, color: context.rc.ink2)),
      const SizedBox(height: 5),
      Text(value, style: RidgeType.display(30, color: context.rc.ink)),
    ],
  );
}

class _DurationCell extends StatelessWidget {
  const _DurationCell({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: ShapeDecoration(
      color: context.rc.sunk.withValues(alpha: .5),
      shape: ridgeShape(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: context.rc.ink2),
        const SizedBox(height: 12),
        Text(
          value,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: context.rc.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 12, color: context.rc.ink2)),
      ],
    ),
  );
}
