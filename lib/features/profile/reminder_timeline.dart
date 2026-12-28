import 'package:material_ui/material_ui.dart';

import '../../core/calendar_reminders.dart';
import '../../core/campus_clock.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'reminder_words.dart';

/// Every buzz still to come, on one line through the days.
class ReminderTimeline extends StatefulWidget {
  const ReminderTimeline(
    this.reminders, {
    super.key,
    required this.paint,
    this.later = 0,
    this.onOpen,
    this.onOpenWeek,
  });

  final List<PlannedReminder> reminders;

  /// The pigment of what a reminder is about.
  final RidgePaint Function(PlannedReminder reminder) paint;

  /// How many more there are than the phone can hold.
  final int later;

  /// Opens something the student added, by its id.
  final ValueChanged<String>? onOpen;

  /// Opens the week ahead.
  final VoidCallback? onOpenWeek;

  @override
  State<ReminderTimeline> createState() => _ReminderTimelineState();
}

class _ReminderTimelineState extends State<ReminderTimeline> {
  static const _preview = 5;

  bool all = false;

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    // One or two more fit in the space the button would take.
    final whole = all || widget.reminders.length <= _preview + 2;
    final shown = widget.reminders.take(whole ? 60 : _preview).toList();
    final more = widget.reminders.length - shown.length;
    String? day;
    final stops = <Widget>[];
    for (final (index, reminder) in shown.indexed) {
      final label = reminderDay(uctTime(reminder.at), now);
      if (label != day) {
        stops.add(_DayStop(label, key: ValueKey(label), first: index == 0));
        day = label;
      }
      stops.add(
        _ReminderStop(
          reminder,
          key: ValueKey(reminder.id),
          paint: widget.paint(reminder),
          onTap: reminder.source == ReminderSource.week
              ? widget.onOpenWeek
              : widget.onOpen == null || reminder.itemId.isEmpty
              ? null
              : () => widget.onOpen!(reminder.itemId),
          last: index == shown.length - 1 && more == 0,
        ),
      );
    }
    return RidgeCard(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RidgeResize(child: Column(children: stops)),
          if (more > 0)
            Padding(
              padding: EdgeInsets.only(left: _Rail.inset(context) + 22),
              child: RidgeButton(
                label: 'Show $more more',
                variant: RidgeButtonStyle.quiet,
                small: true,
                onPressed: () => setState(() => all = true),
              ),
            )
          else if (widget.later > 0)
            Padding(
              padding: EdgeInsets.only(
                left: _Rail.inset(context) + 22,
                top: RidgeSpace.s,
              ),
              child: Text(
                '${widget.later} more follow when you next open Ridge',
                style: context.type.meta,
              ),
            ),
        ],
      ),
    );
  }
}

class _DayStop extends StatelessWidget {
  const _DayStop(this.label, {super.key, required this.first});

  final String label;
  final bool first;

  @override
  Widget build(BuildContext context) => _Rail(
    from: first ? .5 : 0,
    child: Padding(
      padding: EdgeInsets.only(top: first ? 4 : 14, bottom: 6),
      child: Row(
        children: [
          SizedBox(width: _Rail.inset(context) + 22),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                label,
                style: context.type.label.copyWith(color: context.rc.ink2),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ReminderStop extends StatelessWidget {
  const _ReminderStop(
    this.reminder, {
    super.key,
    required this.paint,
    required this.last,
    this.onTap,
  });

  final PlannedReminder reminder;
  final RidgePaint paint;
  final VoidCallback? onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final stop = _Rail(
      node: paint.tone,
      // Drawn, not filled: the student added this one.
      drawn: const {
        ReminderSource.entry,
        ReminderSource.task,
      }.contains(reminder.source),
      to: last ? .5 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            SizedBox(
              width: _Rail.inset(context),
              child: _Turning(hhmm(reminder.at)),
            ),
            const SizedBox(width: 22),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reminder.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.lead,
                  ),
                  Text(
                    reminder.body,
                    // The week ahead says more than a time and a place.
                    maxLines: reminder.source == ReminderSource.week ? 4 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.meta,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return MergeSemantics(
      child: onTap == null
          ? stop
          : RidgePress(depth: .985, onTap: onTap, child: stop),
    );
  }
}

/// The time in the margin, which fades over when the lead time changes.
class _Turning extends StatelessWidget {
  const _Turning(this.time);

  final String time;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.centerLeft,
      children: [...previous, ?current],
    ),
    child: Text(
      time,
      key: ValueKey(time),
      maxLines: 1,
      softWrap: false,
      style: context.type.figure(18, tabular: true),
    ),
  );
}

/// The line that joins the days. A child draws its own stretch of it, so the
/// line has no gaps however tall the text gets.
class _Rail extends StatelessWidget {
  const _Rail({
    required this.child,
    this.node,
    this.drawn = false,
    this.from = 0,
    this.to = 1,
  });

  final Widget child;

  /// A reminder's pigment. Without one the line passes straight through.
  final Color? node;
  final bool drawn;

  /// The part of the height the line covers.
  final double from;
  final double to;

  /// Room for a time at the current text size.
  static double inset(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(18) * 2.75 + 4;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _RailPainter(
      x: inset(context) + 6,
      line: context.rc.line,
      paper: context.rc.surface,
      node: node,
      drawn: drawn,
      from: from,
      to: to,
    ),
    child: child,
  );
}

class _RailPainter extends CustomPainter {
  const _RailPainter({
    required this.x,
    required this.line,
    required this.paper,
    required this.node,
    required this.drawn,
    required this.from,
    required this.to,
  });

  final double x;
  final Color line;
  final Color paper;
  final Color? node;
  final bool drawn;
  final double from;
  final double to;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(x, size.height * from),
      Offset(x, size.height * to),
      Paint()
        ..color = line
        ..strokeWidth = 2,
    );
    if (node case final node?) {
      final center = Offset(x, size.height / 2);
      canvas
        ..drawCircle(center, 8.5, Paint()..color = paper)
        ..drawCircle(
          center,
          drawn ? 4.5 : 5.5,
          Paint()
            ..color = node
            ..style = drawn ? PaintingStyle.stroke : PaintingStyle.fill
            ..strokeWidth = 2,
        );
    }
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.x != x ||
      old.line != line ||
      old.paper != paper ||
      old.node != node ||
      old.drawn != drawn ||
      old.from != from ||
      old.to != to;
}
