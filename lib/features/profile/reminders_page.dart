import 'package:material_ui/material_ui.dart';

import '../../core/calendar_reminders.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_select.dart';

class RemindersPage extends StatelessWidget {
  const RemindersPage({super.key, required this.reminders});

  final CalendarReminders reminders;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([reminders, reminders.briefing]),
    builder: (context, _) {
      final calendars = {
        ...reminders.briefing.calendars,
        ...reminders.settings.keys,
        ...reminders.briefing.events.map((e) => e.calendar),
      };
      return RidgePage(
        title: 'Calendar reminders',
        children: [
          const RidgeNote(
            'Reminders use your synced UCT calendar. Open the app regularly to pick up timetable changes. Device battery settings may delay delivery.',
          ),
          if (reminders.error != null) RidgeNote(reminders.error!),
          if (reminders.briefing.loading) const Center(child: RidgeLoader()),
          if (calendars.isEmpty)
            RidgeNote(
              'No calendars loaded yet.',
              action: 'Refresh',
              onAction: reminders.briefing.refresh,
            ),
          for (final calendar in calendars)
            Padding(
              key: ValueKey(calendar),
              padding: const EdgeInsets.only(top: 16),
              child: RidgeCard(
                child: RidgeSelect<int>(
                  label: calendar,
                  icon: Icons.notifications_outlined,
                  value: reminders.settings[calendar] ?? -1,
                  options: [
                    for (final entry in reminderLeadTimes.entries)
                      RidgeOption(entry.key, entry.value),
                  ],
                  onChanged: (value) => reminders.setLead(calendar, value),
                ),
              ),
            ),
        ],
      );
    },
  );
}
