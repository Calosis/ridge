import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/course_tools_api.dart';
import '../../../core/campus_clock.dart';
import '../../../data/amathuba/assignment_deadline.dart';
import '../../../data/portal/student_models.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';
import '../learning_course_components.dart';
import '../reading/lecturer_html.dart';
import 'activity_parts.dart';

/// Every answer about an assignment on one card: when it is due, how to hand it
/// in, what it counts out of, what Amathuba has received, and the mark.
class AssignmentStanding extends StatelessWidget {
  const AssignmentStanding({
    super.key,
    required this.assignment,
    required this.receipt,
    required this.submissions,
    required this.error,
    this.refused = false,
    required this.onRetry,
    this.handedIn = const [],
    this.marks = const [],
  });

  final AmathubaAssignment assignment;

  /// What was handed in, newest first.
  final List<Widget> handedIn;

  /// Released marks.
  final List<Widget> marks;

  /// Null while the first check is running.
  final AssignmentReceipt? receipt;
  final int submissions;
  final String? error;

  /// The [error] is that Amathuba does not let Ridge see it.
  final bool refused;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final now = ClockScope.now(context);
    final due = assignment.due;
    final close = assignment.close;
    final settled = receipt?.settled ?? false;
    final past = due != null && uctTime(due).isBefore(now);
    final closed = close != null && uctTime(close).isBefore(now);
    final closesWithDue =
        due != null && (close?.isAtSameMomentAs(due) ?? false);
    final late = past && close != null && !closed && !settled;
    final soon =
        due != null &&
        !past &&
        !settled &&
        uctTime(due).difference(now) < const Duration(days: 7);
    final dial = soon || late
        ? DeadlineDial(
            until: soon ? due : close!,
            now: now,
            window: soon ? const Duration(days: 7) : close!.difference(due),
            color: soon ? c.sun : c.amber,
          )
        : null;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (due != null) ...[
          Text(
            '${past ? 'Was due' : 'Due'}'
            '${!closesWithDue
                ? ''
                : closed
                ? ', and closed'
                : ', and closes'}',
            style: context.type.meta,
          ),
          const SizedBox(height: 3),
        ],
        Text(
          due == null ? 'No due date' : plainDeadline(due, now),
          // Large text wraps between words, never inside "Tomorrow".
          style: context.type
              .figure(largeText(context) ? 21 : 28)
              .copyWith(color: settled ? c.ink2 : c.ink),
        ),
        if (due != null) ...[
          const SizedBox(height: 5),
          Text(fullDeadline(due, now), style: context.type.meta),
        ],
      ],
    );
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(RidgeSpace.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (stacksDial(context)) ...[
                  if (dial != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: RidgeSpace.m),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: dial,
                      ),
                    ),
                  words,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: RidgeSpace.m,
                    children: [
                      Expanded(child: words),
                      ?dial,
                    ],
                  ),
                if (late)
                  Padding(
                    padding: const EdgeInsets.only(top: RidgeSpace.m),
                    child: ActivityFact(
                      'Overdue, but still open until '
                      '${inSentence(plainDeadline(close, now))}',
                      icon: PhosphorIconsFill.warning,
                      color: c.amber,
                      style: context.type.label,
                    ),
                  ),
                _Trail(
                  now: now,
                  handedIn: receipt?.state == ReceiptState.submitted
                      ? receipt?.date
                      : null,
                  live: !settled,
                  stops: [
                    if (assignment.start case final start?)
                      (uctTime(start).isAfter(now) ? 'Opens' : 'Opened', start),
                    if (due != null) ('Due', due),
                    if (close != null && !closesWithDue)
                      (closed ? 'Closed' : 'Closes', close),
                  ],
                ),
              ],
            ),
          ),
          Divider(color: c.line.withValues(alpha: .7)),
          Padding(
            padding: const EdgeInsets.all(RidgeSpace.l),
            child: _Terms([
              ('Hand in', assignment.group ? 'As a group' : 'On your own'),
              if (assignment.denominator case final outOf?)
                (
                  'Marked',
                  marks.isEmpty && settled
                      ? 'Out of ${markText(outOf)}, not released yet'
                      : 'Out of ${markText(outOf)}',
                ),
              if (lecturerHtmlIsEmpty(assignment.instructions) &&
                  assignment.files.isEmpty)
                ('Instructions', 'None on Amathuba'),
            ]),
          ),
          Divider(color: c.line.withValues(alpha: .7)),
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
                      submissions: submissions,
                      now: now,
                    ),
            ),
          ),
          // Outside the switch above, so that a file on its way down is not
          // interrupted when the status is checked again.
          ActivityReveal(
            visible: handedIn.isNotEmpty,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: handedIn,
            ),
          ),
          ActivityReveal(
            visible: marks.isNotEmpty,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final mark in marks) ...[
                  Divider(color: c.line.withValues(alpha: .7)),
                  Padding(
                    padding: const EdgeInsets.all(RidgeSpace.l),
                    child: mark,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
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

class _Status extends StatelessWidget {
  const _Status({
    required this.receipt,
    required this.submissions,
    required this.now,
  });

  final AssignmentReceipt receipt;
  final int submissions;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final date = receipt.date == null
        ? null
        : plainDeadline(receipt.date!, now);
    final handedIn = receipt.state == ReceiptState.submitted;
    final (title, detail) = switch (receipt.state) {
      ReceiptState.submitted => (
        'Handed in',
        [?date, if (submissions > 1) '$submissions submissions'].join(' · '),
      ),
      ReceiptState.completed => (
        'Completed',
        [?date, 'No submission on Amathuba'].join(' · '),
      ),
      _ => ('No submission on Amathuba', 'You don’t have a receipt yet.'),
    };
    final green = c.paint(RidgeHue.fynbos);
    return Row(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: context.reduceMotion ? 1 : .6, end: 1),
          duration: RidgeMotion.emphasized,
          curve: RidgeMotion.settle,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: handedIn ? green.solid : c.neutralFill,
            ),
            child: Icon(
              receipt.settled
                  ? PhosphorIconsBold.check
                  : PhosphorIconsBold.circleDashed,
              size: 18,
              color: handedIn ? green.onSolid : c.ink2,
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
      padding: const EdgeInsets.only(top: 18),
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
