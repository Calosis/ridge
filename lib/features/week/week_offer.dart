import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/calendar_reminders.dart';
import '../../core/campus_clock.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// Offers the notification on Sunday, until the student has said yes or no.
/// After that it is a setting under Reminders, and nobody asks again.
class WeekOffer extends StatefulWidget {
  const WeekOffer(this.reminders, {super.key});

  final CalendarReminders reminders;

  static bool isOpen(CalendarReminders reminders) =>
      reminders.week != null && !reminders.weekAnswered;

  @override
  State<WeekOffer> createState() => _WeekOfferState();
}

class _WeekOfferState extends State<WeekOffer> {
  bool _asking = false;

  Future<void> _answer(int? hour) async {
    if (_asking) return;
    setState(() => _asking = true);
    final reminders = widget.reminders;
    try {
      await reminders.setWeekHour(hour);
    } on PlatformException {
      // Told below: it did not go on.
    } on MissingPluginException {
      // The same, on a platform without notifications.
    }
    if (!mounted) return;

    setState(() => _asking = false);
    showRidgeToast(
      context,
      hour == null
          ? 'You can still turn it on under Reminders'
          : reminders.weekHour == null
          ? reminders.error ?? 'Notifications don’t work on this phone.'
          : 'You’ll hear about the next week on Sunday at $hour:00',
    );
  }

  @override
  Widget build(BuildContext context) => RidgeCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Hear this on Sunday evening', style: context.type.lead),
        const SizedBox(height: RidgeSpace.xs),
        Text(
          'One notification at $defaultWeekHour:00 with the week ahead. '
          'It stays quiet when nothing is on.',
          style: context.type.body.copyWith(color: context.rc.ink2),
        ),
        const SizedBox(height: RidgeSpace.m),
        Wrap(
          spacing: RidgeSpace.s,
          runSpacing: RidgeSpace.s,
          children: [
            RidgeButton(
              label: 'Turn on',
              small: true,
              onPressed: _asking ? null : () => _answer(defaultWeekHour),
            ),
            RidgeButton(
              label: 'No thanks',
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: _asking ? null : () => _answer(null),
            ),
          ],
        ),
      ],
    ),
  );
}

/// "Sunday, 18:00".
String weekHourWords(int hour) => '${campusDays.last}, $hour:00';
