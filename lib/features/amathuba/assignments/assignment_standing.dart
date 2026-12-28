import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/course_tools_api.dart';
import '../../../core/campus_clock.dart';
import '../../../data/amathuba/assignment_deadline.dart';
import '../../../data/portal/student_models.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';
import '../reading/lecturer_html.dart';
import 'activity_parts.dart';

/// What goes with the deadline, on one card: from when until when, how to hand
/// it in, what it counts out of, and whether Amathuba has something yet.
class AssignmentStanding extends StatelessWidget {
  const AssignmentStanding({
    super.key,
    required this.assignment,
    required this.receipt,
    required this.marked,
    required this.error,
    this.refused = false,
    required this.onRetry,
  });

  final AmathubaAssignment assignment;

  /// Null while the first check is running.
  final AssignmentReceipt? receipt;

  /// Whether a mark is released, which then stands on a card of its own.
  final bool marked;
  final String? error;

  /// The [error] is that Amathuba does not let Ridge see it.
  final bool refused;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final now = ClockScope.now(context);
    final start = assignment.start;
    final due = assignment.due;
    final close = assignment.close;
    final settled = receipt?.settled ?? false;
    final submitted = receipt?.state == ReceiptState.submitted;
    final past = due != null && uctTime(due).isBefore(now);
    final closed = close != null && uctTime(close).isBefore(now);
    final closesWithDue =
        due != null && (close?.isAtSameMomentAs(due) ?? false);
    final late = past && close != null && !closed && !settled;
    final waits = start != null && uctTime(start).isAfter(now);
    final line = Divider(color: c.line.withValues(alpha: .7));
    final stops = [
      if (start != null) (waits ? 'Opens' : 'Opened', start),
      if (due != null) ('Due', due),
      if (close != null && !closesWithDue)
        (closed ? 'Closed' : 'Closes', close),
    ];
    final says = [
      if (late)
        ActivityFact(
          'Overdue, but still open until '
          '${inSentence(plainDeadline(close, now))}',
          icon: PhosphorIconsFill.warning,
          color: c.amber,
          style: context.type.label,
        ),
      if (waits)
        ActivityFact(
          'Opens ${inSentence(plainDeadline(start, now))}',
          icon: PhosphorIconsBold.lockSimple,
          style: context.type.label,
        ),
      if (stops.length > 1)
        _Trail(
          now: now,
          handedIn: submitted ? receipt?.date : null,
          live: !settled,
          stops: stops,
        ),
    ];
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (says.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.all(RidgeSpace.l),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: says,
              ),
            ),
            line,
          ],
          Padding(
            padding: const EdgeInsets.all(RidgeSpace.l),
            child: _Terms([
              if (closesWithDue)
                (
                  closed ? 'Was due, and closed' : 'Due, and closes',
                  fullDeadline(due, now),
                )
              // The header says what became of it, not when it was due.
              else if (due != null && stops.length < 2 && (settled || marked))
                ('Due', fullDeadline(due, now)),
              ('Hand in', assignment.group ? 'As a group' : 'On your own'),
              if (assignment.denominator case final outOf? when !marked)
                (
                  'Marked',
                  settled
                      ? 'Out of ${markText(outOf)}, not released yet'
                      : 'Out of ${markText(outOf)}',
                ),
              if (lecturerHtmlIsEmpty(assignment.instructions) &&
                  assignment.files.isEmpty)
                ('Instructions', 'None on Amathuba'),
            ]),
          ),
          // What was handed in has a card of its own.
          ActivityReveal(
            visible: !submitted,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                line,
                Padding(
                  padding: const EdgeInsets.all(RidgeSpace.l),
                  child: ActivitySwitch(
                    value: (receipt?.state, error),
                    child: error != null
                        ? past || closed
                              ? Text(
                                  'Amathuba didn’t say what you handed in.',
                                  style: context.type.meta,
                                )
                              : refused
                              ? const _StatusRefused()
                              : _StatusFailed(message: error!, onRetry: onRetry)
                        : receipt == null
                        ? const _StatusLoading()
                        : _Status(
                            receipt: receipt!,
                            over: past && !late,
                            now: now,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What Amathuba has: how many files, and under the line the files themselves.
/// That it is handed in, and when, stands in the header over it.
class AssignmentReceiptCard extends StatelessWidget {
  const AssignmentReceiptCard({
    super.key,
    required this.dated,
    required this.submissions,
    required this.files,
    required this.handedIn,
  });

  /// Whether Amathuba said when.
  final bool dated;
  final int submissions, files;

  /// What was handed in, newest first.
  final List<Widget> handedIn;

  @override
  Widget build(BuildContext context) {
    final green = context.rc.paint(RidgeHue.fynbos);
    final more = [
      if (submissions > 1) 'In $submissions submissions',
      if (!dated) 'No submission date',
    ].join(' · ');
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(RidgeSpace.l),
            child: Row(
              children: [
                _Pop(
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: green.solid,
                    ),
                    child: Icon(
                      PhosphorIconsBold.check,
                      size: 18,
                      color: green.onSolid,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(switch (files) {
                        0 => 'Amathuba has it, without files',
                        1 => 'Amathuba has 1 file',
                        _ => 'Amathuba has $files files',
                      }, style: context.type.heading),
                      if (more.isNotEmpty) Text(more, style: context.type.meta),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (handedIn.isNotEmpty)
            ExcludeSemantics(
              child: CustomPaint(
                size: const Size(double.infinity, 1.5),
                painter: _Perforation(context.rc.line),
              ),
            ),
          ...handedIn,
        ],
      ),
    );
  }
}

/// Where a receipt would be torn off.
class _Perforation extends CustomPainter {
  const _Perforation(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (var x = 16.0; x < size.width - 16; x += 9) {
      path
        ..moveTo(x, size.height / 2)
        ..relativeLineTo(4.5, 0);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.5
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_Perforation old) => old.color != color;
}

/// Something that lands, once.
class _Pop extends StatelessWidget {
  const _Pop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: context.reduceMotion ? 1 : .6, end: 1),
    duration: RidgeMotion.emphasized,
    curve: RidgeMotion.settle,
    builder: (context, scale, child) =>
        Transform.scale(scale: scale, child: child),
    child: child,
  );
}

/// The conditions, side by side while they fit: "Hand in: As a group".
class _Terms extends StatelessWidget {
  const _Terms(this.terms);

  final List<(String, String)> terms;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 28,
    runSpacing: RidgeSpace.m,
    children: [
      for (final (label, value) in terms)
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: context.type.meta),
              Text(value, style: context.type.label),
            ],
          ),
        ),
    ],
  );
}

/// Nothing that Amathuba took, or something it only calls completed.
class _Status extends StatelessWidget {
  const _Status({required this.receipt, required this.over, required this.now});

  final AssignmentReceipt receipt;

  /// Nothing can be handed in any more, as far as Amathuba says.
  final bool over;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final date = receipt.date == null
        ? null
        : plainDeadline(receipt.date!, now);
    final completed = receipt.state == ReceiptState.completed;
    final (title, detail) = completed
        ? ('Completed', [?date, 'No submission on Amathuba'].join(' · '))
        : (
            'No submission on Amathuba',
            over ? '' : 'You don’t have a receipt yet.',
          );
    return Row(
      children: [
        _Pop(
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.neutralFill,
            ),
            child: Icon(
              completed
                  ? PhosphorIconsBold.check
                  : PhosphorIconsBold.circleDashed,
              size: 18,
              color: c.ink2,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: context.type.lead),
              if (detail.isNotEmpty) Text(detail, style: context.type.meta),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusFailed extends StatelessWidget {
  const _StatusFailed({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Ridge couldn’t check your submission', style: context.type.lead),
      const SizedBox(height: 3),
      Text(message, style: context.type.meta),
      const SizedBox(height: RidgeSpace.m),
      RidgeButton(
        label: 'Try again',
        variant: RidgeButtonStyle.tonal,
        small: true,
        onPressed: onRetry,
      ),
    ],
  );
}

class _StatusRefused extends StatelessWidget {
  const _StatusRefused();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Only Amathuba shows your submission', style: context.type.lead),
      const SizedBox(height: 3),
      Text(
        'Ridge isn’t allowed to see it. Open Assignments in Amathuba to check.',
        style: context.type.meta,
      ),
    ],
  );
}

class _StatusLoading extends StatelessWidget {
  const _StatusLoading();

  @override
  Widget build(BuildContext context) => const RidgeSkeleton(
    child: Row(
      children: [
        SkeletonBlock(width: 38, height: 38, radius: 19),
        SizedBox(width: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBlock(width: 96, height: 14),
            SizedBox(height: 8),
            SkeletonBlock(width: 168),
          ],
        ),
      ],
    ),
  );
}

/// The assignment's life from opening to closing, with today on it, or the
/// moment it was handed in.
class _Trail extends StatelessWidget {
  const _Trail({
    required this.stops,
    required this.now,
    required this.handedIn,
    required this.live,
  });

  final List<(String, DateTime)> stops;
  final DateTime now;
  final DateTime? handedIn;
  final bool live;

  /// Stops are evenly spaced; a moment sits in proportion between its two.
  double _position(DateTime moment) {
    final last = stops.length - 1;
    for (var i = 0; i < last; i++) {
      final from = uctTime(stops[i].$2), to = uctTime(stops[i + 1].$2);
      if (moment.isBefore(from)) return i / last;
      if (moment.isBefore(to)) {
        final span = to.difference(from).inSeconds;
        return (i + moment.difference(from).inSeconds / span) / last;
      }
    }
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    if (stops.length < 2) return const SizedBox.shrink();
    final reached = _position(now);
    final handed = handedIn == null ? null : _position(uctTime(handedIn!));
    // Break every date in the same place rather than wherever one runs out.
    final stacked =
        MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) <
        340;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Column(
        children: [
          ExcludeSemantics(
            child: RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: RidgeMotion.enter,
                builder: (context, t, _) => CustomPaint(
                  size: const Size(double.infinity, 18),
                  painter: _TrailPainter(
                    stops: stops.length,
                    reached: reached * t,
                    now: live && reached > 0 && reached < 1,
                    handedIn: handed,
                    appear: t,
                    colors: context.rc,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, (label, date)) in stops.indexed)
                Expanded(
                  child: _Stop(
                    label: label,
                    when:
                        '${shortDay(date, now)},${stacked ? '\n' : ' '}${hhmm(date)}',
                    place: i == 0
                        ? TextAlign.start
                        : i == stops.length - 1
                        ? TextAlign.end
                        : TextAlign.center,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stop extends StatelessWidget {
  const _Stop({required this.label, required this.when, required this.place});

  final String label;
  final String when;
  final TextAlign place;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: switch (place) {
      TextAlign.start => CrossAxisAlignment.start,
      TextAlign.end => CrossAxisAlignment.end,
      _ => CrossAxisAlignment.center,
    },
    children: [
      Text(label, style: context.type.micro),
      Text(when, textAlign: place, style: context.type.code),
    ],
  );
}

class _TrailPainter extends CustomPainter {
  const _TrailPainter({
    required this.stops,
    required this.reached,
    required this.now,
    required this.handedIn,
    required this.appear,
    required this.colors,
  });

  final int stops;
  final double reached;
  final bool now;
  final double? handedIn;
  final double appear;
  final RidgeColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 5.0;
    final width = size.width - inset * 2;
    Offset at(double t) => Offset(inset + width * t, size.height / 2);
    final line = Paint()
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(at(0), at(1), line..color = colors.line);
    if (reached > 0) {
      canvas.drawLine(at(0), at(reached), line..color = colors.ink3);
    }
    for (var i = 0; i < stops; i++) {
      final t = i / (stops - 1);
      canvas
        ..drawCircle(
          at(t),
          5,
          Paint()
            ..color = reached > 0 && reached >= t ? colors.ink3 : colors.line,
        )
        ..drawCircle(at(t), 2.4, Paint()..color = colors.surface);
    }
    if (now) {
      canvas
        ..drawCircle(
          at(reached),
          9,
          Paint()..color = colors.sun.withValues(alpha: .28 * appear),
        )
        ..drawCircle(at(reached), 5.5, Paint()..color = colors.sun);
    }
    if (handedIn case final handedIn?) {
      final centre = at(handedIn);
      final green = colors.paint(RidgeHue.fynbos);
      canvas
        ..drawCircle(centre, 9 * appear, Paint()..color = colors.surface)
        ..drawCircle(centre, 7.5 * appear, Paint()..color = green.solid);
      if (appear > .6) {
        canvas.drawPath(
          Path()
            ..moveTo(centre.dx - 3.2, centre.dy + .2)
            ..relativeLineTo(2.3, 2.3)
            ..relativeLineTo(4.1, -4.6),
          Paint()
            ..color = green.onSolid
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.7
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TrailPainter old) =>
      old.reached != reached ||
      old.appear != appear ||
      old.handedIn != handedIn ||
      old.now != now ||
      old.stops != stops ||
      old.colors != colors;
}
