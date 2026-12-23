import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/portal/student_models.dart' show clockTime;
import '../../theme/ridge_theme.dart';
import 'ridge_buttons.dart';
import 'ridge_cover.dart';
import 'ridge_figures.dart';
import 'ridge_press.dart';

/// Where a class or exam stands relative to now.
enum RidgeClassPhase { upcoming, now, past }

RidgeClassPhase ridgeClassPhase(DateTime start, DateTime? end, DateTime now) {
  if (now.isBefore(start)) return RidgeClassPhase.upcoming;
  if (now.isBefore(end ?? start.add(const Duration(minutes: 45)))) {
    return RidgeClassPhase.now;
  }
  return RidgeClassPhase.past;
}

/// "In 25 min", "22 min left", "In 3 hr". Null when a clock time says it better.
String? ridgeCountdown(DateTime start, DateTime? end, DateTime now) {
  String span(Duration d) {
    final minutes = d.inMinutes + (d.inSeconds % 60 > 0 ? 1 : 0);
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60, rest = minutes % 60;
    return rest == 0 || hours >= 3 ? '$hours hr' : '$hours hr $rest min';
  }

  return switch (ridgeClassPhase(start, end, now)) {
    RidgeClassPhase.upcoming =>
      start.difference(now) > const Duration(hours: 12)
          ? null
          : 'In ${span(start.difference(now))}',
    RidgeClassPhase.now =>
      end == null ? 'Now' : '${span(end.difference(now))} left',
    RidgeClassPhase.past => null,
  };
}

/// The sheet of paper under one thing in a day. It is painted all over while
/// that is on, and nothing else in the day is.
class RidgeDaySheet extends StatelessWidget {
  const RidgeDaySheet({
    super.key,
    required this.child,
    this.paint,
    this.seed = '',
    this.drawn = false,
    this.selected = false,
    this.foot,
    this.onTap,
  });

  final Widget child;

  /// Set while it is on. [child] then stands on [RidgePaint.solid].
  final RidgePaint? paint;

  /// Picks the stretch of the ridge under the paint, such as a course code.
  final String seed;

  /// For what the student added: a pencil line around it, where UCT's own has
  /// a plain edge.
  final bool drawn;

  /// Open beside the day.
  final bool selected;

  /// Stays on paper under a painted [child].
  final Widget? foot;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final paint = this.paint;
    final shape = ridgeShape(
      RidgeRadius.card,
      side: drawn || selected
          ? BorderSide.none
          : BorderSide(color: c.line.withValues(alpha: .6)),
    );
    final face = paint == null
        ? child
        // The ridge runs on below the paint, where [foot] may be.
        : ClipRect(
            child: CustomPaint(
              painter: RidgeCutPaper(paint.solid, RidgeCover.cropFor(seed)),
              child: child,
            ),
          );
    final sheet = DecoratedBox(
      decoration: ShapeDecoration(
        color: c.surface,
        shape: shape,
        shadows: context.isNight || drawn
            ? const []
            : [
                BoxShadow(
                  color: c.shadow.withValues(alpha: .05),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: CustomPaint(
        foregroundPainter: drawn || selected
            ? _EdgePainter(
                color: selected ? c.primary : c.ink3,
                width: selected ? 2 : 1.4,
                dashed: !selected,
              )
            : null,
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.card)),
          child: foot == null
              ? face
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [face, foot!],
                ),
        ),
      ),
    );
    if (onTap == null) return sheet;
    return Semantics(
      container: true,
      selected: selected ? true : null,
      child: RidgePress(
        onTap: onTap,
        depth: .98,
        focusRadius: RidgeRadius.card,
        child: sheet,
      ),
    );
  }
}

class _EdgePainter extends CustomPainter {
  const _EdgePainter({
    required this.color,
    required this.width,
    required this.dashed,
  });

  final Color color;
  final double width;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = ridgeShape(RidgeRadius.card)
        .getOuterPath((Offset.zero & size).deflate(width / 2));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = color;
    if (!dashed) {
      canvas.drawPath(edge, line);
      return;
    }
    for (final part in edge.computeMetrics()) {
      // Whole strokes only, so that the line closes.
      final strokes = (part.length / 9).round();
      final step = part.length / strokes;
      for (var i = 0; i < strokes; i++) {
        canvas.drawPath(part.extractPath(i * step, (i + .55) * step), line);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EdgePainter old) =>
      old.color != color || old.width != width || old.dashed != dashed;
}

/// A class, exam or event as one object: when, then what and where.
///
/// It is paper, with the course's colour on its [mark] alone. While it is on,
/// the whole card is painted, and the sun travels from the start time to the
/// end time. Pass campus times (SAST) for [start], [end] and [now].
class RidgeClassCard extends StatelessWidget {
  const RidgeClassCard({
    super.key,
    required this.title,
    required this.start,
    required this.now,
    required this.paint,
    this.end,
    this.detail,
    this.venue,
    this.venueFallback = 'No venue listed',
    this.eyebrow,
    this.mark,
    this.drawn = false,
    this.footer,
    this.onTap,
    this.onVenue,
  });

  final String title;

  /// Course code and kind, such as "CSC2002S · Lecture".
  final String? detail;
  final DateTime start;
  final DateTime? end;
  final DateTime now;
  final RidgePaint paint;
  final String? venue;

  /// Said when there is no [venue]. Null leaves the line out.
  final String? venueFallback;

  /// Replaces the countdown, for example with an exam date.
  final String? eyebrow;

  /// A `RidgeCourseMark`, usually. A painted card is mark enough and hides it.
  final Widget? mark;

  /// See [RidgeDaySheet.drawn]. Such a card is never painted.
  final bool drawn;

  /// Extra facts under the venue, such as a seat number. Always on paper.
  final Widget? footer;
  final VoidCallback? onTap;

  /// Shows the directions button.
  final VoidCallback? onVenue;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final phase = ridgeClassPhase(start, end, now);
    final past = phase == RidgeClassPhase.past;
    final live = phase == RidgeClassPhase.now;
    final painted = live && !drawn;
    final status = eyebrow ?? ridgeCountdown(start, end, now);
    final ink = painted
        ? paint.onSolid
        : past
        ? c.ink2
        : c.ink;
    final quiet = painted
        ? paint.onSolid2
        : past
        ? c.ink3
        : c.ink2;
    final place = venue?.trim() ?? '';
    final where = place.isEmpty ? venueFallback : place;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (status != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        children: [
                          if (live) ...[
                            const RidgeNowDot(),
                            const SizedBox(width: 7),
                          ],
                          Expanded(
                            child: Text(
                              live && eyebrow == null
                                  ? 'Now · $status'
                                  : status,
                              style: context.type.label.copyWith(color: quiet),
                            ),
                          ),
                        ],
                      ),
                    ),
                  RidgeDayTimes(
                    start: start,
                    end: end,
                    now: now,
                    ink: ink,
                    quiet: quiet,
                  ),
                ],
              ),
            ),
            if (mark != null && !painted) ...[
              const SizedBox(width: RidgeSpace.m),
              mark!,
            ],
          ],
        ),
        const SizedBox(height: RidgeSpace.s),
        Text(
          title,
          maxLines: 5,
          overflow: TextOverflow.ellipsis,
          style: context.type.heading.copyWith(color: ink),
        ),
        if (detail != null) ...[
          const SizedBox(height: 3),
          Text(detail!, style: context.type.code.copyWith(color: quiet)),
        ],
        if (where != null) ...[
          const SizedBox(height: RidgeSpace.m),
          Row(
            children: [
              Icon(
                place.isEmpty
                    ? PhosphorIconsRegular.mapPin
                    : PhosphorIconsFill.mapPin,
                size: 17,
                color: quiet,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  where,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: place.isEmpty
                      ? context.type.meta.copyWith(color: quiet)
                      : context.type.label.copyWith(color: ink),
                ),
              ),
              if (place.isNotEmpty && onVenue != null && !past) ...[
                const SizedBox(width: 10),
                RidgeRoundButton(
                  icon: PhosphorIconsRegular.personSimpleWalk,
                  label: 'Find $place',
                  color: painted ? paint.onSolid : c.link,
                  background: painted
                      ? paint.onSolid.withValues(alpha: .16)
                      : context.isNight
                      ? c.line
                      : c.sunk,
                  onTap: onVenue,
                ),
              ],
            ],
          ),
        ],
        if (footer != null && !painted) ...[
          const SizedBox(height: 10),
          footer!,
        ],
      ],
    );
    return RidgeDaySheet(
      paint: painted ? paint : null,
      seed: detail ?? title,
      drawn: drawn,
      foot: painted && footer != null
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 14, 14),
              child: footer,
            )
          : null,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 15),
        child: body,
      ),
    );
  }
}

/// "10:00 to 10:45", with the start large enough to scan for. While it is on,
/// the sun is on its way from one to the other.
class RidgeDayTimes extends StatelessWidget {
  const RidgeDayTimes({
    super.key,
    required this.start,
    required this.end,
    required this.now,
    required this.ink,
    required this.quiet,
    this.size = 27,
  });

  /// Campus times.
  final DateTime start;
  final DateTime? end;
  final DateTime now;
  final Color ink;
  final Color quiet;
  final double size;

  @override
  Widget build(BuildContext context) {
    final end = this.end;
    // Every time is as wide as the other, so both shrink alike.
    final from = context.type.figure(size, tabular: true).copyWith(color: ink);
    if (end == null || !end.isAfter(start)) {
      return Text(clockTime(start), style: from);
    }
    final said = '${clockTime(start)} to ${clockTime(end)}';
    if (ridgeClassPhase(start, end, now) != RidgeClassPhase.now) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(
              text: '${clockTime(start)} ',
              children: [
                TextSpan(
                  text: 'to ${clockTime(end)}',
                  style: context.type
                      .figure(size * .6, tabular: true)
                      .copyWith(color: quiet),
                ),
              ],
            ),
            semanticsLabel: said,
            maxLines: 1,
            softWrap: false,
            style: from,
          ),
        ),
      );
    }
    final progress =
        now.difference(start).inSeconds / end.difference(start).inSeconds;
    return Semantics(
      label: said,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          // Times shrink before they push each other out, and the sun's way
          // takes all that is left.
          Widget time(DateTime at) => ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * .38),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(clockTime(at), style: from),
            ),
          );
          return Row(
            spacing: RidgeSpace.m,
            children: [
              time(start),
              Expanded(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: progress),
                  duration: context.reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 900),
                  curve: RidgeMotion.enter,
                  builder: (context, t, _) => CustomPaint(
                    size: const Size(double.infinity, 22),
                    painter: _WayPainter(
                      progress: t,
                      color: ink,
                      sun: context.rc.sun,
                    ),
                  ),
                ),
              ),
              time(end),
            ],
          );
        },
      ),
    );
  }
}

class _WayPainter extends CustomPainter {
  const _WayPainter({
    required this.progress,
    required this.color,
    required this.sun,
  });

  final double progress;
  final Color color;
  final Color sun;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final x = size.width * progress.clamp(0, 1);
    final line = Paint()
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    final at = Offset(x.clamp(6, size.width - 6), y);
    canvas
      ..drawLine(
        Offset(0, y),
        Offset(size.width, y),
        line..color = color.withValues(alpha: .3),
      )
      ..drawLine(
        Offset(0, y),
        Offset(x, y),
        line..color = color.withValues(alpha: .85),
      )
      ..drawCircle(at, 11, Paint()..color = sun.withValues(alpha: .28))
      ..drawCircle(at, 6.5, Paint()..color = sun);
  }

  @override
  bool shouldRepaint(covariant _WayPainter old) =>
      old.progress != progress || old.color != color || old.sun != sun;
}
