import 'package:material_ui/material_ui.dart';

import '../../core/calendar_reminders.dart';
import '../../core/campus_clock.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import 'reminder_words.dart';

/// The moment the next reminder arrives: the sky over campus at that time, the
/// clock on the lock screen, and the notification as it will read.
class ReminderScene extends StatelessWidget {
  const ReminderScene(this.reminder, {super.key});

  final PlannedReminder reminder;

  /// The near hill is paper, for a header that runs into its page. A card ends
  /// above it.
  static const _belowEdge = 36.0;

  /// The clock and the notification stand inside this.
  static const _inset = EdgeInsets.fromLTRB(14, 24, 14, 130);

  @override
  Widget build(BuildContext context) {
    final at = uctTime(reminder.at);
    final now = ClockScope.now(context);
    final campusLight = RidgeSkyScope.maybeOf(context)?.campusLight ?? true;
    final sky = (campusLight ? CampusSky.at(at) : CampusSky.brand)
        .forAppearance(Theme.of(context).brightness);
    final day = reminderDay(at, now);
    return Semantics(
      container: true,
      label:
          'Next reminder, ${day.toLowerCase()} at ${hhmm(reminder.at)}. '
          '${reminder.title}, ${reminder.body}',
      excludeSemantics: true,
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.sheet)),
        child: Stack(
          children: [
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, box) => OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: 0,
                  maxHeight: box.maxHeight + _belowEdge,
                  child: CampusLandscape(
                    date: at,
                    height: box.maxHeight + _belowEdge,
                    campusLight: campusLight,
                    // The sun does not hide behind the notification.
                    words: [_inset.deflateRect(Offset.zero & box.biggest)],
                    child: const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
            Padding(
              padding: _inset,
              child: Column(
                // As wide as the scene, so its middle is the scene's.
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Changing(
                    value: day,
                    child: Text(
                      day,
                      textAlign: TextAlign.center,
                      style: context.type.label.copyWith(color: sky.text),
                    ),
                  ),
                  const SizedBox(height: 2),
                  _Changing(
                    value: hhmm(reminder.at),
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: Text(
                        hhmm(reminder.at),
                        style: RidgeType.figure(
                          62,
                          color: sky.text,
                          tabular: true,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _Arriving(
                    // Another event lands again; a new lead time only moves
                    // the clock above it.
                    key: ValueKey(reminder.id),
                    child: Center(child: _Notification(reminder)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Text that slips upwards when it changes, like a clock turning over.
class _Changing extends StatelessWidget {
  const _Changing({required this.value, required this.child});

  final String value;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
    switchInCurve: RidgeMotion.enter,
    switchOutCurve: const Interval(.5, 1),
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .25),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    ),
    child: KeyedSubtree(key: ValueKey(value), child: child),
  );
}

/// Drops in once, a beat after the scene, and settles.
class _Arriving extends StatelessWidget {
  const _Arriving({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
    duration: const Duration(milliseconds: 950),
    child: child,
    builder: (context, t, child) {
      final landed = const Interval(
        .42,
        1,
        curve: RidgeMotion.settle,
      ).transform(t);
      return Opacity(
        opacity: const Interval(.42, .7).transform(t),
        child: Transform.translate(
          offset: Offset(0, -34 * (1 - landed)),
          child: Transform.scale(scale: .94 + .06 * landed, child: child),
        ),
      );
    },
  );
}

class _Notification extends StatelessWidget {
  const _Notification(this.reminder);

  final PlannedReminder reminder;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Container(
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.fromLTRB(13, 12, 15, 13),
      decoration: ShapeDecoration(
        color: c.raised.withValues(alpha: .96),
        shape: ridgeShape(RidgeRadius.card),
        shadows: [
          BoxShadow(
            color: c.shadow,
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            padding: const EdgeInsets.fromLTRB(5, 13, 5, 0),
            alignment: Alignment.topCenter,
            decoration: ShapeDecoration(
              color: c.primary,
              shape: ridgeShape(RidgeRadius.tile),
            ),
            child: SizedBox(
              width: 30,
              height: 11,
              child: RidgeLine(color: c.onPrimary),
            ),
          ),
          const SizedBox(width: 12),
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
                const SizedBox(height: 1),
                Text(
                  reminder.body,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.meta,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
