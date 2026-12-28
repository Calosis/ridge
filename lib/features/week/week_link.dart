import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../core/calendar_reminders.dart';
import '../../data/schedule/campus_briefing.dart';
import '../../data/schedule/schedule_calendar.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../schedule/schedule_agenda.dart' show dateOnly;
import 'week_page.dart';

/// Leads from a day in Schedule to the week it is in. That is there for this
/// week and the next, so other days have nothing here.
class WeekLink extends StatelessWidget {
  const WeekLink(
    this.day, {
    super.key,
    required this.now,
    required this.store,
    required this.briefing,
    this.reminders,
  });

  /// A campus date.
  final DateTime day;

  /// Campus time.
  final DateTime now;
  final CampusStore store;
  final CampusBriefing briefing;
  final CalendarReminders? reminders;

  @override
  Widget build(BuildContext context) {
    final monday = ScheduleCalendar.weekOf(day);
    final weeks =
        monday.difference(ScheduleCalendar.weekOf(dateOnly(now))).inDays ~/ 7;
    if (weeks != 0 && weeks != 1 || day.isBefore(dateOnly(now))) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: RidgeSpace.m),
      child: Align(
        child: RidgeButton(
          label: weeks == 0 ? 'This week at a glance' : 'Next week at a glance',
          variant: RidgeButtonStyle.quiet,
          small: true,
          onPressed: () => openWeekAhead(
            context,
            store: store,
            briefing: briefing,
            reminders: reminders,
            monday: monday,
          ),
        ),
      ),
    );
  }
}
