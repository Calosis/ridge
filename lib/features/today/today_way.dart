import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/campus_clock.dart' show campusMonths;
import '../../data/campus_info/academic_dates.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/landscape/mountain_relief.dart';
import '../../ui/ridge_components.dart';
import 'tiles/tile_frame.dart';

/// "until lectures start": what [date] means to somebody who is waiting.
String wayWords(AcademicDate date) => switch (date.kind) {
  AcademicKind.quarter => 'until lectures start',
  AcademicKind.vacation => 'until the vacation',
  AcademicKind.registration => 'until registration',
  AcademicKind.lecturesEnd => 'until lectures end',
  AcademicKind.consolidation => 'until the study days',
  AcademicKind.exams => 'until exams start',
  AcademicKind.supplementary => 'until supplementary exams',
  AcademicKind.results => 'until results',
  AcademicKind.graduation => 'until graduation',
  AcademicKind.shortTerm || AcademicKind.holiday => 'until ${date.name}',
};

/// "25 Dec".
String wayDate(DateTime day) =>
    '${day.day} ${campusMonths[day.month - 1].substring(0, 3)}';

/// A stop on the way, by its share of it, and when that is: "Results 12 Jan".
typedef WayStop = ({double at, String label, String date});

/// A name in the row under the mountain, and where its mark is on the line.
typedef WayName = ({String words, double left, double right, double mark});

/// The names that have room in one row between [from] and [to]. Where two would
/// meet, the more important one stays: today, then the goal, then what is on
/// the way. A mark without its name says nothing, so it goes as well.
///
/// A stop has its date if that costs no other stop its name.
List<WayName> wayNames({
  required double? today,
  required String goal,
  required List<WayStop> stops,
  required double Function(double share) x,
  required double from,
  required double to,
  required double Function(String words) measure,
}) {
  const between = 14.0;
  List<WayName> row({required bool dates}) {
    final names = <WayName>[];
    bool add(double share, String words) {
      final width = measure(words);
      if (words.isEmpty || width > to - from) return false;
      final mark = x(share);
      final middle = (mark - width / 2).clamp(from, to - width).toDouble();
      // A name may make room for its neighbour while its mark is still over it.
      for (final left in [
        middle,
        for (final other in names) ...[
          other.left - between - width,
          other.right + between,
        ],
      ]) {
        final right = left + width;
        if (left < from || right > to) continue;
        if (left != middle && (mark < left + 3 || mark > right - 3)) continue;
        if (names.every(
          (other) =>
              (right + between <= other.left ||
                  left >= other.right + between) &&
              // Closer than this, two marks are one blot.
              (mark - other.mark).abs() >= 20,
        )) {
          names.add((words: words, left: left, right: right, mark: mark));
          return true;
        }
      }
      return false;
    }

    add(1, goal);
    if (today != null && !add(today, 'Today')) {
      names.clear();
      add(today, 'Today');
    }
    for (final stop in stops) {
      if (dates && add(stop.at, '${stop.label} ${stop.date}')) continue;
      add(stop.at, stop.label);
    }
    return names;
  }

  final dated = row(dates: true), bare = row(dates: false);
  return bare.length > dated.length ? bare : dated;
}

/// The days to the next thing that matters, as a walk over the mountain. The
/// sun is today; the ridge behind it is what lies behind.
class TodayWay extends StatelessWidget {
  const TodayWay({
    super.key,
    this.days,
    required this.words,
    required this.detail,
    required this.onTap,
    this.gone,
    this.stops = const [],
    this.goal = '',
  });

  /// Null when there is no date to count to.
  final int? days;

  /// After "days": "until lectures start".
  final String words;
  final String detail;

  /// How much of the way is over. Null when nobody knows where it began.
  final double? gone;
  final List<WayStop> stops;

  /// What is at the end of the ridge.
  final String goal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final paint = c.paint(RidgeHue.atlantic);
    final scaler = MediaQuery.textScalerOf(context);
    final large = scaler.scale(1) > 1.3;
    final days = this.days;
    final title = days == null ? words : '${days == 1 ? 'day' : 'days'} $words';
    final figure = days == null
        ? const SizedBox.shrink()
        : TileDrawing(
            duration: const Duration(milliseconds: 1100),
            builder: (context, drawn) => Text(
              '${(days * drawn).round()}',
              style: context.type
                  .figure(54, tabular: true)
                  .copyWith(color: paint.onSolid),
              textScaler: scaler.clamp(maxScaleFactor: 1.4),
            ),
          );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: context.type.lead.copyWith(color: paint.onSolid)),
        Text(detail, style: context.type.meta.copyWith(color: paint.onSolid2)),
      ],
    );
    final face = context.type.micro.copyWith(color: paint.onSolid2);
    final names = goal.isEmpty ? 0.0 : scaler.scale(face.fontSize!) * 1.35;
    return RidgePress(
      onTap: onTap,
      depth: .985,
      focusRadius: RidgeRadius.card,
      label: '${days == null ? '' : '$days '}$title. $detail',
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.card)),
        child: ColoredBox(
          color: paint.solid,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  RidgeSpace.l,
                  RidgeSpace.m,
                  RidgeSpace.l,
                  0,
                ),
                child: large
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [figure, text],
                      )
                    : Row(
                        children: [
                          if (days != null) ...[
                            figure,
                            const SizedBox(width: 14),
                          ],
                          Expanded(child: text),
                        ],
                      ),
              ),
              LayoutBuilder(
                builder: (context, box) => SizedBox(
                  height: _WayPainter.heightOf(box.maxWidth, names),
                  child: TileDrawing(
                    duration: const Duration(milliseconds: 1400),
                    builder: (context, drawn) => CustomPaint(
                      painter: _WayPainter(
                        gone: gone == null ? null : gone! * drawn,
                        today: gone ?? 0,
                        stops: stops,
                        goal: goal,
                        face: paint,
                        sun: c.sun,
                        names: names,
                        style: face,
                        scaler: scaler,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Three zones that never touch: room for the sun under the words, the
/// mountain, and one row of names.
class _WayPainter extends CustomPainter {
  const _WayPainter({
    required this.gone,
    required this.today,
    required this.stops,
    required this.goal,
    required this.face,
    required this.sun,
    required this.names,
    required this.style,
    required this.scaler,
  });

  /// Where the sun is on its way to [today].
  final double? gone;
  final double today;
  final List<WayStop> stops;
  final String goal;
  final RidgePaint face;
  final Color sun;

  /// The height of the row with the names. None without a goal.
  final double names;
  final TextStyle style;
  final TextScaler scaler;

  static const _margin = RidgeSpace.l;

  /// The glow of the sun, over the highest point of the line.
  static const _glow = 12.0, _over = _glow + 3, _under = 9.0, _edge = 13.0;

  static double _mountain(double width) => (width * .205).clamp(60, 96);

  static double heightOf(double width, double names) =>
      _over + _mountain(width) + (names == 0 ? 0 : _under + names + _edge);

  @override
  void paint(Canvas canvas, Size size) {
    const top = _over;
    final foot = top + _mountain(size.width);
    final place = Matrix4.translationValues(0, top, 0)
      ..scaleByDouble(
        size.width / MountainRelief.width,
        (foot - top) / MountainRelief.height,
        1,
        1,
      );
    final relief = MountainRelief.on(face.solid);
    double x(double share) => _margin + (size.width - _margin * 2) * share;
    final gone = this.gone;
    void mountain(ui.Picture picture, double from, double to) => canvas
      ..save()
      ..clipRect(Rect.fromLTRB(from, 0, to, foot))
      ..transform(place.storage)
      ..drawPicture(picture)
      ..restore();
    // What lies behind the student has had the sun on it.
    final here = gone == null ? 0.0 : x(gone);
    if (here > 0) mountain(relief.bright, 0, here);
    mountain(relief.quiet, here, size.width);

    final line = MountainRelief.skyline.transform(place.storage);
    final way = line.computeMetrics().first;
    // The days run from left to right, however steep the mountain is.
    double along(double x) {
      var from = 0.0, to = way.length;
      while (to - from > .5) {
        final middle = (from + to) / 2;
        way.getTangentForOffset(middle)!.position.dx < x
            ? from = middle
            : to = middle;
      }
      return from;
    }

    Offset on(double x) => way.getTangentForOffset(along(x))!.position;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      line,
      stroke
        ..strokeWidth = 1.4
        ..color = face.onSolid.withValues(alpha: .42),
    );
    if (names > 0) _names(canvas, size, x, on, foot);
    if (gone == null) return;

    canvas.drawPath(
      way.extractPath(0, along(here)),
      stroke
        ..strokeWidth = 2.6
        ..color = face.onSolid,
    );
    canvas
      ..drawCircle(on(here), _glow, Paint()..color = sun.withValues(alpha: .24))
      ..drawCircle(on(here), 7, Paint()..color = sun);
  }

  /// Each name under its place on the line, with a mark that leads to it. The
  /// sun is the mark of today.
  void _names(
    Canvas canvas,
    Size size,
    double Function(double share) x,
    Offset Function(double x) on,
    double foot,
  ) {
    TextPainter label(String words) => TextPainter(
      text: TextSpan(text: words, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final row = wayNames(
      today: gone == null ? null : today,
      goal: goal,
      stops: stops,
      x: x,
      from: _margin,
      to: size.width - _margin,
      measure: (words) {
        final painter = label(words);
        final width = painter.width;
        painter.dispose();
        return width;
      },
    );
    for (final name in row) {
      final words = label(name.words);
      words.paint(canvas, Offset(name.left, foot + _under));
      words.dispose();
      final at = on(name.mark);
      canvas.drawLine(
        at,
        Offset(at.dx, foot + _under - 3),
        Paint()
          ..strokeWidth = 1.2
          ..color = face.onSolid.withValues(alpha: .34),
      );
      if (name.words == 'Today') continue;
      final open = name.words == goal;
      if (open) canvas.drawCircle(at, 4, Paint()..color = face.solid);
      canvas.drawCircle(
        at,
        open ? 4 : 3.6,
        Paint()
          ..style = open ? PaintingStyle.stroke : PaintingStyle.fill
          ..strokeWidth = 1.8
          ..color = face.onSolid,
      );
    }
  }

  @override
  bool shouldRepaint(_WayPainter old) =>
      old.gone != gone ||
      old.stops != stops ||
      old.goal != goal ||
      old.face.solid != face.solid ||
      old.names != names ||
      old.scaler != scaler;
}
