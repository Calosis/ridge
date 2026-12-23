import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../schedule/event_span.dart';
import '../schedule/find_venue.dart';
import 'exam_cards.dart';
import 'exam_dates.dart';
import 'exam_detail_sheet.dart';

/// The next exam, as the ticket you would hold at the door: how long until it
/// on the painted half, then when, where and which seat on the stub.
class ExamTicket extends StatelessWidget {
  const ExamTicket({super.key, required this.event, this.store, this.note});

  final StudentEvent event;

  /// What UCT moved.
  final String? note;
  final CampusStore? store;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final now = ClockScope.now(context);
    final info = ExamDetails(event);
    final paint = c.coursePaint(event.courseCode);
    final end = event.end;
    final campus = store;
    final hasVenue = info.venue.isNotEmpty;
    return RidgePress(
      depth: .985,
      focusRadius: RidgeRadius.card,
      onTap: () => showExamDetail(context, event, store: store),
      child: CustomPaint(
        painter: _TicketShadow(
          context.isNight ? null : c.shadow.withValues(alpha: .07),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipPath(
              clipper: const _TicketHalf(top: true),
              child: RidgeCover(
                paint: paint,
                seed: event.courseCode,
                radius: 0,
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: _Countdown(event: event, info: info, paint: paint),
              ),
            ),
            CustomPaint(
              painter: _StubPainter(
                fill: c.surface,
                line: c.line.withValues(alpha: .7),
                perforation: c.line,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(examDate(event, full: true), style: context.type.lead),
                    const SizedBox(height: 8),
                    EventSpan(
                      start: uctTime(event.start!),
                      end: end == null ? null : uctTime(end),
                      now: now,
                      paint: paint,
                    ),
                    const SizedBox(height: 20),
                    ExamPlace(
                      info: info,
                      onVenue: campus == null || !hasVenue
                          ? null
                          : () => findVenue(context, campus, info.venue),
                    ),
                    if (note case final note?)
                      Padding(
                        padding: const EdgeInsets.only(top: RidgeSpace.m),
                        child: QuietWarning(note),
                      ),
                    if (campus != null && hasVenue) ...[
                      const SizedBox(height: RidgeSpace.l),
                      RidgeButton(
                        label: 'Find the venue',
                        icon: PhosphorIconsRegular.personSimpleWalk,
                        expand: true,
                        onPressed: () => findVenue(context, campus, info.venue),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({
    required this.event,
    required this.info,
    required this.paint,
  });

  final StudentEvent event;
  final ExamDetails info;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final start = uctTime(event.start!);
    final end = event.end;
    final countdown = examCountdown(event, now);
    final clock = ridgeCountdown(start, end == null ? null : uctTime(end), now);
    final days = DateTime.utc(
      start.year,
      start.month,
      start.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    final (figure, unit) = switch (countdown) {
      'In progress' => ('Now', clock == 'Now' ? null : clock),
      'Today' => ('Today', clock == null ? null : _lower(clock)),
      'Tomorrow' => ('Tomorrow', null),
      _ => ('$days', 'days to go'),
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 168),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                info.subject.isEmpty ? 'Exam' : info.subject,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: context.type.heading.copyWith(color: paint.onSolid),
              ),
              if (examReference(info) case final reference?) ...[
                const SizedBox(height: 3),
                Text(
                  reference,
                  style: context.type.code.copyWith(color: paint.onSolid2),
                ),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.l),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 9,
              children: [
                Text(
                  figure,
                  style: RidgeType.figure(
                    days > 1 ? 64 : 44,
                    color: paint.onSolid,
                  ),
                ),
                if (unit != null)
                  Padding(
                    padding: EdgeInsets.only(bottom: days > 1 ? 9 : 5),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (countdown == 'In progress') ...[
                          const RidgeNowDot(),
                          const SizedBox(width: 7),
                        ],
                        Flexible(
                          child: Text(
                            unit,
                            style: context.type.lead.copyWith(
                              color: paint.onSolid,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _lower(String text) =>
      text[0].toLowerCase() + text.substring(1);
}

/// One half of the ticket. A notch is bitten out of both sides where they meet.
Path _half(Size size, {required bool top}) {
  const notch = Radius.circular(9); // design: the punched hole of a ticket
  const corner = Radius.circular(RidgeRadius.card);
  final w = size.width, h = size.height;
  if (top) {
    return Path()
      ..moveTo(0, corner.y)
      ..arcToPoint(Offset(corner.x, 0), radius: corner)
      ..lineTo(w - corner.x, 0)
      ..arcToPoint(Offset(w, corner.y), radius: corner)
      ..lineTo(w, h - notch.y)
      ..arcToPoint(Offset(w - notch.x, h), radius: notch, clockwise: false)
      ..lineTo(notch.x, h)
      ..arcToPoint(Offset(0, h - notch.y), radius: notch, clockwise: false)
      ..close();
  }
  return Path()
    ..moveTo(notch.x, 0)
    ..lineTo(w - notch.x, 0)
    ..arcToPoint(Offset(w, notch.y), radius: notch, clockwise: false)
    ..lineTo(w, h - corner.y)
    ..arcToPoint(Offset(w - corner.x, h), radius: corner)
    ..lineTo(corner.x, h)
    ..arcToPoint(Offset(0, h - corner.y), radius: corner)
    ..lineTo(0, notch.y)
    ..arcToPoint(Offset(notch.x, 0), radius: notch, clockwise: false)
    ..close();
}

class _TicketHalf extends CustomClipper<Path> {
  const _TicketHalf({required this.top});

  final bool top;

  @override
  Path getClip(Size size) => _half(size, top: top);

  @override
  bool shouldReclip(covariant _TicketHalf old) => old.top != top;
}

class _StubPainter extends CustomPainter {
  const _StubPainter({
    required this.fill,
    required this.line,
    required this.perforation,
  });

  final Color fill;
  final Color line;
  final Color perforation;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _half(size, top: false);
    canvas
      ..drawPath(path, Paint()..color = fill)
      ..drawPath(
        path,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke,
      );
    final dash = Paint()
      ..color = perforation
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var x = 18.0; x < size.width - 18; x += 9) {
      canvas.drawLine(Offset(x, 1), Offset(x + 4, 1), dash);
    }
  }

  @override
  bool shouldRepaint(covariant _StubPainter old) =>
      old.fill != fill || old.line != line || old.perforation != perforation;
}

class _TicketShadow extends CustomPainter {
  const _TicketShadow(this.color);

  final Color? color;

  @override
  void paint(Canvas canvas, Size size) {
    if (color case final color?) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).shift(const Offset(0, 6)),
          const Radius.circular(RidgeRadius.card),
        ),
        Paint()
          ..color = color
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TicketShadow old) => old.color != color;
}
