import 'package:material_ui/material_ui.dart';

import '../../core/campus_clock.dart' show campusMonths;
import '../../data/campus_info/academic_dates.dart';
import '../../data/campus_info/campus_words.dart';
import '../../theme/ridge_theme.dart';

/// The colour that stands for a part of the academic year, here and in the
/// list of dates.
Color academicColor(BuildContext context, AcademicKind kind) {
  final c = context.rc;
  return switch (kind) {
    AcademicKind.exams ||
    AcademicKind.supplementary => c.paint(RidgeHue.disa).solid,
    // Thin lines and icons, which need the stronger tone at night.
    AcademicKind.vacation || AcademicKind.holiday => c.fynbos,
    _ => c.paint(RidgeHue.atlantic).solid,
  };
}

/// A calendar year as one band: quarters are blocks, vacations the gaps
/// between them, exams a second colour. Single days are too small to read at
/// this scale, so public holidays are only in the list.
class YearRibbon extends StatelessWidget {
  const YearRibbon({
    super.key,
    required this.year,
    required this.calendarYear,
    required this.now,
  });

  final AcademicYear year;
  final int calendarYear;
  final DateTime now;

  /// This year, or the next one once the last quarter is over.
  static int yearAt(AcademicYear year, DateTime now) {
    bool ahead(int of) => year.dates.any(
      (date) =>
          date.kind == AcademicKind.quarter &&
          date.first.year == of &&
          !date.last.add(const Duration(days: 1)).isBefore(now),
    );
    return !ahead(now.year) && ahead(now.year + 1) ? now.year + 1 : now.year;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final shown = [
      for (final date in year.dates)
        if (date.first.year == calendarYear || date.last.year == calendarYear)
          date,
    ];
    final spoken = [
      for (final date in shown)
        if (date.kind == AcademicKind.quarter ||
            date.kind == AcademicKind.exams)
          '${date.name} ${rangeWords(date.first, date.last, now)}',
    ].join('. ');
    final scaler = MediaQuery.textScalerOf(context);
    return Semantics(
      label: 'The academic year $calendarYear. $spoken',
      image: true,
      child: SizedBox(
        width: double.infinity,
        height: 58 + scaler.scale(15),
        child: CustomPaint(
          painter: _RibbonPainter(
            dates: shown,
            year: calendarYear,
            now: now,
            quarter: c.paint(RidgeHue.atlantic),
            exams: academicColor(context, AcademicKind.exams),
            line: c.line,
            sun: c.sun,
            ground: c.surface,
            number: context.type
                .figure(17)
                .copyWith(color: c.paint(RidgeHue.atlantic).onSolid),
            month: context.type.micro.copyWith(color: c.ink3),
            scaler: scaler,
          ),
        ),
      ),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  _RibbonPainter({
    required this.dates,
    required this.year,
    required this.now,
    required this.quarter,
    required this.exams,
    required this.line,
    required this.sun,
    required this.ground,
    required this.number,
    required this.month,
    required this.scaler,
  });

  final List<AcademicDate> dates;
  final int year;
  final DateTime now;
  final RidgePaint quarter;
  final Color exams, line, sun, ground;
  final TextStyle number, month;
  final TextScaler scaler;

  static const _top = 7.0, _height = 38.0;

  @override
  void paint(Canvas canvas, Size size) {
    final january = DateTime.utc(year);
    final days = DateTime.utc(year + 1).difference(january).inDays;
    double at(DateTime day) =>
        (day.difference(january).inHours / 24 / days).clamp(0, 1) * size.width;
    Rect band(AcademicDate date) => Rect.fromLTRB(
      at(date.first),
      _top,
      at(date.last.add(const Duration(days: 1))),
      _top + _height,
    );
    TextPainter text(String text, TextStyle style) => TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();

    // The path that the year follows between the quarters.
    const middle = _top + _height / 2;
    canvas.drawLine(
      const Offset(1, middle),
      Offset(size.width - 1, middle),
      Paint()
        ..color = line
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );

    final quarters = dates.where((date) => date.kind == AcademicKind.quarter);
    for (final date in quarters) {
      final block = RRect.fromRectAndRadius(
        band(date).deflate(.75),
        const Radius.circular(RidgeRadius.tag),
      );
      canvas
        ..drawRRect(block, Paint()..color = quarter.solid)
        ..save()
        ..clipRRect(block);
      for (final date in dates) {
        if (date.kind != AcademicKind.exams) continue;
        canvas.drawRect(band(date), Paint()..color = exams);
      }
      canvas.restore();
      final label = text(RegExp(r'\d').stringMatch(date.name) ?? '', number);
      if (label.width + 12 < block.width && label.height <= _height) {
        label.paint(canvas, Offset(block.left + 8, middle - label.height / 2));
      }
      label.dispose();
    }

    final width = size.width / 12;
    for (var i = 0; i < 12; i++) {
      final label = text(campusMonths[i].substring(0, 1), month);
      if (label.width <= width) {
        label.paint(
          canvas,
          Offset(i * width + (width - label.width) / 2, _top + _height + 9),
        );
      }
      label.dispose();
    }

    if (now.year != year) return;
    final x = at(now).clamp(4.0, size.width - 4);
    for (final (extra, color) in [(1.5, ground), (0.0, sun)]) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = 3 + extra * 2
        ..strokeCap = StrokeCap.round;
      canvas
        ..drawLine(Offset(x, 4), Offset(x, _top + _height + 2), paint)
        ..drawCircle(Offset(x, 4), 4 + extra, paint);
    }
  }

  @override
  bool shouldRepaint(_RibbonPainter old) => true;
}

/// What the colours of a [YearRibbon] mean.
class YearRibbonKey extends StatelessWidget {
  const YearRibbonKey({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Wrap(
      spacing: RidgeSpace.l,
      runSpacing: RidgeSpace.xs,
      children: [
        for (final (kind, name) in const [
          (AcademicKind.quarter, 'Quarters'),
          (AcademicKind.exams, 'Exams'),
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: ShapeDecoration(
                  color: academicColor(context, kind),
                  shape: ridgeShape(
                    3,
                  ), // design: a swatch of 10 px, like its block
                ),
              ),
              const SizedBox(width: 6),
              Flexible(child: Text(name, style: context.type.micro)),
            ],
          ),
      ],
    ),
  );
}
