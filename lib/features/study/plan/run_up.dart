import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../core/campus_clock.dart';
import '../../../data/personal/personal_models.dart';
import '../../../data/study/study_planner.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../personal/personal_look.dart';

/// The days up to the exam, a week to a row. Sessions in the calendar are
/// pencilled in, suggested ones are only outlined, and the exam is printed.
class RunUp extends StatelessWidget {
  const RunUp({
    super.key,
    required this.exam,
    required this.days,
    required this.planned,
    required this.proposed,
    required this.now,
    required this.paint,
    required this.onDay,
    this.notes = const {},
  });

  final StudyExam exam;

  /// Days that can still be planned.
  final List<DateTime> days;
  final List<PersonalOccurrence> planned;
  final List<StudySlot> proposed;

  /// Campus time.
  final DateTime now;
  final RidgePaint paint;
  final ValueChanged<DateTime> onDay;

  /// Something the student should know about a day, such as a public holiday.
  final Map<DateTime, String> notes;

  @override
  Widget build(BuildContext context) {
    final today = campusDay(now);
    final first = days.isEmpty ? today : days.first;
    var monday = first.subtract(Duration(days: first.weekday - 1));
    final weeks = <DateTime>[];
    while (!monday.isAfter(exam.day)) {
      weeks.add(monday);
      monday = monday.add(const Duration(days: 7));
    }
    final open = days.toSet();
    return Column(
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              for (final day in campusDays)
                Expanded(
                  child: Text(
                    day[0],
                    textAlign: TextAlign.center,
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.4),
                    style: context.type.micro,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: RidgeSpace.s),
        for (final monday in weeks)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: _day(
                        monday.add(Duration(days: i)),
                        today: today,
                        open: open,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _day(
    DateTime day, {
    required DateTime today,
    required Set<DateTime> open,
  }) => _Day(
    day: day,
    today: day == today,
    exam: day == exam.day,
    paint: paint,
    planned: planned.where((session) => session.day == day).length,
    proposed: proposed.where((slot) => slot.day == day).length,
    note: notes[day],
    onTap: open.contains(day) ? () => onDay(day) : null,
  );
}

class _Day extends StatelessWidget {
  const _Day({
    required this.day,
    required this.today,
    required this.exam,
    required this.paint,
    required this.planned,
    required this.proposed,
    required this.note,
    required this.onTap,
  });

  final DateTime day;
  final bool today;
  final bool exam;
  final RidgePaint paint;
  final int planned;
  final int proposed;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final name =
        '${campusDays[day.weekday - 1]} ${day.day} '
        '${campusMonths[day.month - 1]}';
    final said = [
      name,
      if (today) 'today',
      if (exam) 'the exam',
      if (planned > 0) '$planned in your calendar',
      if (proposed > 0) '$proposed suggested',
      ?note,
    ].join(', ');
    if (!exam && onTap == null) {
      return ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(top: 9),
          child: Align(
            alignment: Alignment.topCenter,
            child: _Number(day, c.ink3.withValues(alpha: .5)),
          ),
        ),
      );
    }

    final face = Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.fromLTRB(5, 8, 5, 6),
      decoration: ShapeDecoration(
        color: exam ? paint.solid : c.surface,
        shape: ridgeShape(
          RidgeRadius.tile,
          side: BorderSide(
            color: exam
                ? paint.solid
                : today
                ? c.ink2
                : c.line,
            width: today ? 1.5 : 1,
          ),
        ),
      ),
      child: Column(
        spacing: 5,
        children: [
          _Number(day, exam ? paint.onSolid : c.ink),
          if (exam)
            Icon(PhosphorIconsFill.flagPennant, size: 16, color: paint.onSolid)
          else ...[
            for (var i = 0; i < planned; i++)
              _Session(paint: paint, planned: true),
            for (var i = 0; i < proposed; i++)
              _Session(paint: paint, planned: false),
          ],
        ],
      ),
    );
    if (onTap == null) {
      return Semantics(
        container: true,
        label: said,
        child: ExcludeSemantics(child: face),
      );
    }
    return Semantics(
      container: true,
      hint: 'Add a session',
      child: RidgePress(
        label: said,
        onTap: onTap,
        depth: .94,
        focusRadius: RidgeRadius.tile,
        child: face,
      ),
    );
  }
}

/// Seven of them share the width, so they only grow as far as they fit.
class _Number extends StatelessWidget {
  const _Number(this.day, this.color);

  final DateTime day;
  final Color color;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      '${day.day}',
      maxLines: 1,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
      style: RidgeType.figure(15, color: color),
    ),
  );
}

class _Session extends StatelessWidget {
  const _Session({required this.paint, required this.planned});

  final RidgePaint paint;
  final bool planned;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 9,
    width: double.infinity,
    child: CustomPaint(painter: SessionMark(paint.tone, planned: planned)),
  );
}

/// One study session: pencilled in when it is in the calendar, an outline
/// while it is only an idea.
class SessionMark extends CustomPainter {
  const SessionMark(this.tone, {required this.planned});

  final Color tone;
  final bool planned;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.shortestSide / 3),
    );
    if (planned) {
      paintPencil(
        canvas,
        Path()..addRRect(shape),
        Paint()
          ..color = tone
          ..strokeWidth = 2.2,
        spacing: 4,
      );
    }
    canvas.drawRRect(
      shape.deflate(.6),
      Paint()
        ..color = planned ? tone : tone.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant SessionMark old) =>
      old.tone != tone || old.planned != planned;
}
