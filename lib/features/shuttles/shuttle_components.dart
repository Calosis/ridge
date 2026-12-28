import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart' show campusDays, campusMonths;
import '../../data/portal/student_models.dart' show clockTime;
import '../../data/shuttles/shuttle_departures.dart';
import '../../data/shuttles/shuttle_stops.dart';
import '../../data/shuttles/shuttle_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'jammie_notes.dart';
import 'next_jammie.dart';

/// A route's pigment: one of the theme's hues, or two of them mixed, and then
/// perhaps deepened. Listed by route number, with N last.
///
/// UCT publishes more routes than the theme has hues, and most of them share
/// the campus stops, so every number up to 17 gets a pigment of its own.
const _pigments = <({RidgeHue hue, RidgeHue? mix, double deep})>[
  (hue: RidgeHue.atlantic, mix: null, deep: 0),
  (hue: RidgeHue.protea, mix: null, deep: 0),
  (hue: RidgeHue.fynbos, mix: null, deep: 0),
  (hue: RidgeHue.erica, mix: null, deep: 0),
  (hue: RidgeHue.kelp, mix: null, deep: 0),
  (hue: RidgeHue.disa, mix: null, deep: 0),
  (hue: RidgeHue.restio, mix: null, deep: 0),
  (hue: RidgeHue.fynbos, mix: null, deep: .35),
  (hue: RidgeHue.protea, mix: RidgeHue.erica, deep: 0),
  (hue: RidgeHue.disa, mix: null, deep: .35),
  (hue: RidgeHue.erica, mix: null, deep: .35),
  (hue: RidgeHue.restio, mix: null, deep: .35),
  (hue: RidgeHue.protea, mix: null, deep: .35),
  (hue: RidgeHue.atlantic, mix: RidgeHue.disa, deep: 0),
  (hue: RidgeHue.protea, mix: RidgeHue.restio, deep: 0),
  (hue: RidgeHue.fynbos, mix: RidgeHue.erica, deep: 0),
  (hue: RidgeHue.erica, mix: RidgeHue.restio, deep: .35),
  (hue: RidgeHue.protea, mix: RidgeHue.disa, deep: .5),
];

/// The paint of route [number], the same on every screen. A joint route such as
/// "10 / 17" goes by its first number.
RidgePaint jammiePaintIn(RidgeColors c, String number) {
  final digits = RegExp(r'\d+').firstMatch(number)?[0];
  final pigment = digits == null
      ? _pigments.last
      : _pigments[(int.parse(digits) - 1) % (_pigments.length - 1)];
  final base = c.paint(pigment.hue);
  final mix = pigment.mix == null ? base : c.paint(pigment.mix!);
  final tone = Color.lerp(
    Color.lerp(base.tone, mix.tone, .5),
    c.ink,
    pigment.deep,
  )!;
  return RidgePaint(
    solid: Color.lerp(
      Color.lerp(base.solid, mix.solid, .5),
      Colors.black,
      pigment.deep,
    )!,
    tone: tone,
    wash: c.washOf(tone),
  );
}

RidgePaint jammiePaint(BuildContext context, String number) =>
    jammiePaintIn(context.rc, number);

/// "Due now", "6 min", "1 hr 20 min".
String jammieWait(int minutes) => minutes <= 0
    ? 'Due now'
    : minutes < 60
    ? '$minutes min'
    : minutes % 60 == 0
    ? '${minutes ~/ 60} hr'
    : '${minutes ~/ 60} hr ${minutes % 60} min';

/// "Today", "Tomorrow" or the weekday, for a day within the coming week.
String jammieDayName(DateTime day, DateTime now) =>
    switch (shuttleDay(day).difference(shuttleDay(now)).inDays) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => campusDays[day.weekday - 1],
    };

/// A route's number in its own pigment.
class ShuttleRouteBadge extends StatelessWidget {
  const ShuttleRouteBadge(
    this.number, {
    super.key,
    this.size = 38,
    this.onPaint = false,
  });

  final String number;
  final double size;

  /// Sits on a cover that is already in the route's pigment.
  final bool onPaint;

  @override
  Widget build(BuildContext context) {
    final paint = jammiePaint(context, number);
    return Container(
      width: size * 1.1,
      height: size,
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: size * .12),
      decoration: ShapeDecoration(
        color: onPaint ? paint.onSolid : paint.solid,
        shape: ridgeShape(size * .3),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          number.replaceAll(' ', ''),
          semanticsLabel: number.contains('/')
              ? 'Routes ${number.split('/').map((part) => part.trim()).join(' and ')}'
              : 'Route $number',
          textScaler: TextScaler.noScaling,
          style: RidgeType.figure(
            size * .52,
            color: onPaint ? paint.solid : paint.onSolid,
          ),
        ),
      ),
    );
  }
}

/// Text that rolls to its next value, such as a countdown each minute.
class JammieTicker extends StatelessWidget {
  const JammieTicker(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => ClipRect(
    clipper: const _TickerWindow(),
    child: AnimatedSwitcher(
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.emphasized,
      switchInCurve: RidgeMotion.enter,
      switchOutCurve: RidgeMotion.curve,
      transitionBuilder: (child, animation) {
        final arriving = child.key == ValueKey(text);
        return SlideTransition(
          position: Tween(
            begin: Offset(0, arriving ? .8 : -.8),
            end: Offset.zero,
          ).animate(animation),
          child: FadeTransition(opacity: animation, child: child),
        );
      },
      child: Text(text, key: ValueKey(text), style: style),
    ),
  );
}

/// The line the text rolls through, with room for letters that hang below a
/// tight line height.
class _TickerWindow extends CustomClipper<Rect> {
  const _TickerWindow();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-2, size.height * -.1, size.width + 2, size.height * 1.25);

  @override
  bool shouldReclip(_TickerWindow oldClipper) => false;
}

/// When to be at the stop, by how [early] UCT asks passengers to be there. That
/// comes from UCT's page, see [jammieEarly]; without it, and once that
/// moment has passed, this only says what the timetable does.
String jammieBeThere(DateTime at, DateTime now, {Duration? early}) {
  final minutes = shuttleMinute(at).difference(shuttleMinute(now)).inMinutes;
  if (minutes < 1) return 'Leaves now by the timetable';
  if (early != null && minutes >= early.inMinutes) return jammieBeBy(at, early);
  if (minutes < 60) return 'Leaves in $minutes min by the timetable';
  return 'By UCT’s timetable';
}

String jammieBeBy(DateTime at, Duration early) {
  final by = at.subtract(early);
  return 'Be at the stop by ${clockTime(by)}'
      '${shuttleDay(by) == shuttleDay(at) ? '' : ' the day before'}';
}

/// The published time and how long that is from now, on paint. The biggest
/// thing on any Jammie screen.
class DepartureFigure extends StatelessWidget {
  const DepartureFigure({
    super.key,
    required this.trip,
    required this.now,
    required this.paint,
    this.size = 62,
  });

  final double size;

  final JammieTrip trip;
  final DateTime now;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) {
    final ahead = shuttleDay(trip.at).difference(shuttleDay(now)).inDays;
    final wait = switch (ahead) {
      0 => jammieWait(jammieMinutes(trip.at, now)),
      < 7 => jammieDayName(trip.at, now),
      _ => '${trip.at.day} ${campusMonths[trip.at.month - 1]}',
    };
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          flex: 3,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: JammieTicker(
              trip.time,
              style: RidgeType.figure(size, color: paint.onSolid),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          flex: 2,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: JammieWaitTile(wait, live: ahead == 0, paint: paint),
          ),
        ),
      ],
    );
  }
}

/// The next bus as one object in its route's pigment: where it goes, when it
/// leaves, and the stops it calls at.
class NextBusCover extends StatelessWidget {
  const NextBusCover({
    super.key,
    required this.trip,
    required this.now,
    this.onTap,
  });

  final JammieTrip trip;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final paint = jammiePaint(context, trip.numbers);
    return AnimatedSwitcher(
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.emphasized,
      switchInCurve: RidgeMotion.enter,
      switchOutCurve: const Interval(.4, 1),
      // Fills the height it is given, so it ends level with what is beside it.
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.passthrough, children: [...previous, ?current]),
      child: RidgeCover(
        key: ValueKey((trip.route.id, trip.at, trip.stopId, trip.destination)),
        paint: paint,
        seed: trip.numbers,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ShuttleRouteBadge(trip.numbers, onPaint: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    jammieHeading(trip),
                    // Big enough already, and a place name must not break.
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.4),
                    style: context.type.heading.copyWith(color: paint.onSolid),
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 8),
                  Icon(
                    PhosphorIconsBold.caretRight,
                    size: 15,
                    color: paint.onSolid2,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 18),
            DepartureFigure(trip: trip, now: now, paint: paint),
            const SizedBox(height: 6),
            Text(
              jammieBeThere(
                trip.at,
                now,
                early: JammieAdviceScope.early(context),
              ),
              style: context.type.meta.copyWith(color: paint.onSolid2),
            ),
            const SizedBox(height: 20),
            _CoverLine(trip: trip, paint: paint),
          ],
        ),
      ),
    );
  }
}

/// How long until a bus. In the sun while it counts down today.
class JammieWaitTile extends StatelessWidget {
  const JammieWaitTile(
    this.label, {
    super.key,
    this.live = true,
    this.paint,
    this.size = 21,
  });

  final String label;
  final bool live;
  final double size;

  /// The cover it sits on. Needed when not [live].
  final RidgePaint? paint;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: size * .6, vertical: size * .42),
    decoration: ShapeDecoration(
      color: live ? context.rc.sun : Colors.black.withValues(alpha: .2),
      shape: ridgeShape(RidgeRadius.tile),
    ),
    child: JammieTicker(
      label,
      style: RidgeType.figure(
        size,
        color: live ? context.rc.onSun : paint?.onSolid ?? context.rc.ink,
        tabular: true,
      ),
    ),
  );
}

/// The rest of the trip as a line across the cover: the student's stop, what
/// comes between, and where it ends.
class _CoverLine extends StatelessWidget {
  const _CoverLine({required this.trip, required this.paint});

  final JammieTrip trip;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) {
    final between = trip.via;
    final last = trip.arrival;
    // Part of the cover, and read with it.
    return Column(
      children: [
        RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
            duration: const Duration(milliseconds: 800),
            curve: RidgeMotion.curve,
            builder: (context, progress, _) => CustomPaint(
              size: const Size(double.infinity, 18),
              painter: _CoverLinePainter(
                between: between.length,
                open: last == null,
                progress: progress,
                line: paint.onSolid,
                hole: paint.solid,
              ),
            ),
          ),
        ),
        const SizedBox(height: 7),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                trip.goesOnTo.isNotEmpty && last == null
                    ? jammieUntimed(trip.goesOnTo, trip.nextRound)
                    : jammieWay(trip),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: context.type.meta.copyWith(color: paint.onSolid2),
              ),
            ),
            if (last != null) ...[
              const SizedBox(width: 16),
              Text(
                last.time,
                semanticsLabel: '${last.name} at ${last.time}',
                style: context.type.code.copyWith(
                  color: paint.onSolid,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _CoverLinePainter extends CustomPainter {
  const _CoverLinePainter({
    required this.between,
    required this.open,
    required this.progress,
    required this.line,
    required this.hole,
  });

  final int between;

  /// The sheet does not say where the trip goes from here.
  final bool open;
  final double progress;
  final Color line;
  final Color hole;

  @override
  void paint(Canvas canvas, Size size) {
    const start = 9.0;
    final y = size.height / 2;
    final end = size.width - 6;
    final reach = start + (end - start) * progress;
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    if (open) {
      for (var x = start + 18; x < reach; x += 13) {
        canvas.drawCircle(Offset(x, y), 2.2, Paint()..color = line);
      }
    } else {
      canvas.drawLine(Offset(start, y), Offset(reach, y), stroke);
      for (var i = 1; i <= between; i++) {
        final x = start + (end - start) * i / (between + 1);
        if (x <= reach) {
          canvas
            ..drawCircle(Offset(x, y), 5.5, Paint()..color = line)
            ..drawCircle(Offset(x, y), 2.6, Paint()..color = hole);
        }
      }
      if (progress == 1) {
        canvas.drawCircle(Offset(end - 1, y), 7, Paint()..color = line);
      }
    }
    canvas
      ..drawCircle(Offset(start, y), 9, Paint()..color = line)
      ..drawCircle(Offset(start, y), 4.5, Paint()..color = hole);
  }

  @override
  bool shouldRepaint(covariant _CoverLinePainter old) =>
      old.progress != progress ||
      old.between != between ||
      old.open != open ||
      old.line != line ||
      old.hole != hole;
}

/// How wide [text] is on one line.
double textWidth(
  BuildContext context,
  String text,
  TextStyle style, {
  TextScaler? scaler,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: scaler ?? MediaQuery.textScalerOf(context),
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// One stop on a [TransitLine].
class LineStop {
  const LineStop({
    required this.name,
    this.time,
    this.note,
    this.mark = false,
    this.end = false,
    this.ahead = true,
    this.onTap,
    this.tapLabel,
  }) : assert(time != null || note != null, 'A stop without a time says why');

  final String name;

  /// Null when the timetable gives none for this trip. Its place stays empty,
  /// and the [note] says so.
  final String? time;
  final String? note;

  /// The student's own stop.
  final bool mark;

  /// The last stop on the trip.
  final bool end;

  /// False for stops the bus has called at before the student gets on.
  final bool ahead;
  final VoidCallback? onTap;
  final String? tapLabel;
}

/// A trip drawn as a vertical line of stops, in the route's pigment.
class TransitLine extends StatelessWidget {
  const TransitLine({super.key, required this.stops, required this.paint});

  final List<LineStop> stops;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return LayoutBuilder(
      builder: (context, box) {
        final timeWidth = _timeWidth(context, box.maxWidth);
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: RidgeMotion.curve,
          builder: (context, progress, _) => Column(
            children: [
              for (final (index, stop) in stops.indexed)
                _row(context, c, index, stop, timeWidth, progress),
            ],
          ),
        );
      },
    );
  }

  Widget _row(
    BuildContext context,
    RidgeColors c,
    int index,
    LineStop stop,
    double? timeWidth,
    double progress,
  ) {
    final quiet = !stop.ahead;
    final time = stop.time == null
        ? null
        : Text(
            stop.time!,
            softWrap: false,
            style: stop.mark
                ? RidgeType.figure(19, color: c.ink, tabular: true)
                : context.type.code.copyWith(color: quiet ? c.ink3 : c.ink),
          );
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: stop.mark ? 58 : 46),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (timeWidth != null)
              SizedBox(
                width: timeWidth,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: time,
                ),
              ),
            SizedBox(
              width: _railWidth(context),
              child: CustomPaint(
                painter: _LinePainter(
                  first: index == 0,
                  last: index == stops.length - 1,
                  mark: stop.mark,
                  end: stop.end,
                  // The line above belongs to where the bus came from.
                  above: index > 0 && stops[index - 1].ahead
                      ? paint.tone
                      : c.line,
                  below: stop.ahead ? paint.tone : c.line,
                  hole: c.surface,
                  progress: (progress * stops.length - index).clamp(0, 1),
                ),
              ),
            ),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (timeWidth == null) ?time,
                      Text(
                        stop.name,
                        style: stop.mark || stop.end
                            ? context.type.lead
                            : context.type.body.copyWith(
                                color: quiet ? c.ink3 : c.ink,
                              ),
                      ),
                      if (stop.note != null)
                        Text(
                          stop.note!,
                          style: context.type.meta.copyWith(
                            color: stop.mark ? paint.tone : null,
                            fontWeight: stop.mark ? FontWeight.w600 : null,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (stop.onTap == null) return MergeSemantics(child: row);
    return RidgePress(
      onTap: stop.onTap,
      label: stop.tapLabel,
      haptic: true,
      depth: .985,
      child: row,
    );
  }
}

/// Large text needs the room for stop names.
double _railWidth(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) > 20 ? 32 : 40;

/// The column of times beside the line. Null where large text leaves too little
/// room for the longest words in the names of stops: then each time stands
/// above its stop.
double? _timeWidth(BuildContext context, double width) {
  final time = math.max(
    56.0,
    // fact: only its width is measured, which is that of every time
    textWidth(context, '00:00', RidgeType.figure(19, tabular: true)),
  );
  // About as long as they get. The same for a [TransitGap], so that both keep
  // to one rail.
  final word = textWidth(context, 'Observatory', context.type.lead);
  return width - time - _railWidth(context) < word ? null : time;
}

/// What happens between two buses, on the same rail as [TransitLine] but
/// dotted: a walk or a change.
class TransitGap extends StatelessWidget {
  const TransitGap({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: _timeWidth(context, box.maxWidth) ?? 0),
          SizedBox(
            width: _railWidth(context),
            child: CustomPaint(
              painter: DottedPainter(context.rc.ink3, vertical: true),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              // Read between the two buses, where it stands.
              child: Semantics(container: true, child: child),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Evenly spaced dots along the middle: the parts of a trip without a bus.
class DottedPainter extends CustomPainter {
  const DottedPainter(this.color, {this.vertical = false});

  final Color color;
  final bool vertical;

  @override
  void paint(Canvas canvas, Size size) {
    final length = vertical ? size.height : size.width;
    final count = (length / 8).floor();
    if (count < 1) return;

    final step = length / count;
    final paint = Paint()..color = color;
    for (var i = 0; i < count; i++) {
      final along = step * (i + .5);
      canvas.drawCircle(
        vertical
            ? Offset(size.width / 2, along)
            : Offset(along, size.height / 2),
        1.7,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant DottedPainter old) =>
      old.color != color || old.vertical != vertical;
}

/// Between rows on one card.
class JammieRule extends StatelessWidget {
  const JammieRule({super.key});

  @override
  Widget build(BuildContext context) => Divider(
    indent: RidgeSpace.l,
    endIndent: RidgeSpace.l,
    color: context.rc.line.withValues(alpha: .7),
  );
}

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.first,
    required this.last,
    required this.mark,
    required this.end,
    required this.above,
    required this.below,
    required this.hole,
    required this.progress,
  });

  final bool first;
  final bool last;
  final bool mark;
  final bool end;
  final Color above;
  final Color below;
  final Color hole;

  /// How far the line has been drawn through this row.
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress == 0) return;

    final center = size.center(Offset.zero);
    final reach = size.height * progress;
    final stroke = Paint()..strokeWidth = 5;
    if (!first) {
      canvas.drawLine(
        Offset(center.dx, 0),
        Offset(center.dx, reach.clamp(0, center.dy)),
        stroke..color = above,
      );
    }
    if (!last && reach > center.dy) {
      canvas.drawLine(center, Offset(center.dx, reach), stroke..color = below);
    }
    if (reach < center.dy) return;

    final node = Paint()..color = below;
    if (mark) {
      canvas
        ..drawCircle(center, 11, node)
        ..drawCircle(center, 5.5, Paint()..color = hole);
    } else if (end) {
      canvas.drawCircle(center, 8, node);
    } else {
      canvas
        ..drawCircle(center, 6.5, node)
        ..drawCircle(center, 3.2, Paint()..color = hole);
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      old.progress != progress ||
      old.first != first ||
      old.last != last ||
      old.mark != mark ||
      old.end != end ||
      old.above != above ||
      old.below != below ||
      old.hole != hole;
}

/// A link in the text of a page. The arrow is for what is outside Ridge, such
/// as walking directions in another app.
class JammieLink extends StatelessWidget {
  const JammieLink(
    this.label, {
    super.key,
    required this.onTap,
    this.icon = PhosphorIconsRegular.arrowUpRight,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgePress(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: context.rc.link),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              style: context.type.label.copyWith(color: context.rc.link),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A page action. Over a painted header it takes the paint's colours.
class JammieAction extends StatelessWidget {
  const JammieAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.paint,
  });

  final IconData icon;
  final String label;
  final RidgePaint? paint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final paint = this.paint;
    if (paint == null) {
      return RidgeRoundButton(icon: icon, label: label, onTap: onTap);
    }
    return RidgeRoundButton(
      icon: icon,
      label: label,
      color: paint.onSolid.withValues(alpha: onTap == null ? .45 : 1),
      background: Colors.white.withValues(alpha: onTap == null ? .08 : .16),
      onTap: onTap,
    );
  }
}

/// The narrowest column that still holds a departure row.
const jammieColumn = 285.0;

/// Whether a page's [RidgeColumns] of [jammieColumn] stand side by side here.
bool jammieSideBySide(BuildContext context) {
  final room =
      MediaQuery.sizeOf(context).width -
      ridgeGutters(context, max: RidgeSpace.maxWide).horizontal;
  final scale = (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1, 1.8);
  return room >= jammieColumn * scale * 2 + RidgeSpace.xl;
}

/// What nobody knows on a public holiday about [routes], see [jammieUnlisted].
String jammieUnsaid(List<ShuttleRoute> routes) =>
    'UCT doesn’t say whether ${jammieRouteNames(routes)} '
    '${routes.length == 1 ? 'runs' : 'run'} on public holidays.';

/// "Route 1" or "Routes 1, 5 and 9B".
String jammieRouteNames(List<ShuttleRoute> routes) {
  final numbers = routes.map((route) => route.number.replaceAll(' ', ''));
  return routes.length == 1
      ? 'Route ${numbers.single}'
      : 'Routes ${numbers.take(routes.length - 1).join(', ')} and ${numbers.last}';
}

/// "To Upper Campus North", or "Route 5" when UCT's timetable does not say. The
/// route's name is a place as well, often one that the bus has come from.
String jammieHeading(JammieTrip trip) => switch (trip.destination) {
  final destination? => 'To $destination',
  null => jammieRouteNames(trip.routes),
};

/// The way there: "via Mowbray", or that UCT does not time it.
String jammieWay(JammieTrip trip) {
  if (trip.destination == null) {
    return 'UCT gives no times after ${shuttleStopName(trip.stopId)}';
  }
  if (!trip.arrivalTimed) return 'No arrival time';

  final via = trip.via.map((call) => call.name).join(', ');
  final on = shuttlePlaceName(trip.goesOnTo);
  return '${via.isEmpty ? 'Direct' : 'via $via'}'
      '${on == null ? '' : ', then $on'}';
}

/// Nobody knows when the bus is at the stop it goes on to, only when it leaves
/// there again.
String jammieUntimed(Set<String> to, ({String? stopId, DateTime at})? next) {
  final stopId = to.length > 1 ? next?.stopId : null;
  return [
    'No arrival time from UCT.',
    if (next != null)
      'It leaves ${stopId == null ? 'there' : shuttleStopName(stopId)} again '
          'at ${clockTime(next.at)}.',
  ].join(' ');
}

/// "Leaves 12:20, arrives 12:45".
String jammieReachTimes(JammieReach stop) =>
    'Leaves ${stop.trip.time}, '
    '${stop.at == null ? 'no arrival time' : 'arrives ${clockTime(stop.at!)}'}';
