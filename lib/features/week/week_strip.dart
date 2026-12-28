import 'package:material_ui/material_ui.dart';

import '../../core/campus_clock.dart';
import '../../core/week/week_ahead.dart';
import '../../data/personal/personal_models.dart' show campusDay;
import '../../features/schedule/schedule_agenda.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// The seven days in a row, each under its swell, with one word where a day
/// has something that must not be missed. A tap goes to that day below.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.week,
    required this.now,
    required this.onDay,
  });

  final WeekAhead week;

  /// Campus time.
  final DateTime now;
  final ValueChanged<DateTime> onDay;

  /// Left and right of the days, inside their sheet.
  static const inset = 6.0;

  /// Nothing with large text: seven columns would be cut, and the days below
  /// say the same.
  static double heightIn(BuildContext context, WeekAhead week) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final height = week.days.any((day) => wordFor(day) != null) ? 86.0 : 70.0;
    return scale > 1.25 ? 0 : height * (scale < 1 ? 1 : scale);
  }

  /// "Exam", "Test", "Due". Only the most pressing one fits.
  static String? wordFor(WeekDay day) => day.of(AgendaKind.exam).isNotEmpty
      ? 'Exam'
      : day.of(AgendaKind.test).isNotEmpty
      ? 'Test'
      : day.holiday != null
      ? 'Holiday'
      : day.due.isNotEmpty
      ? 'Due'
      : null;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final today = campusDay(now);
    return RidgeCard(
      padding: const EdgeInsets.symmetric(horizontal: inset, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final day in week.days)
            Expanded(
              child: Semantics(
                container: true,
                // What is over isn't below any more.
                button: !day.day.isBefore(today),
                label:
                    '${campusDate(day.day)}. ${day.agenda.summary}'
                    '${wordFor(day) == null ? '' : '. ${wordFor(day)}'}',
                excludeSemantics: true,
                onTap: day.day.isBefore(today) ? null : () => onDay(day.day),
                child: RidgePress(
                  onTap: day.day.isBefore(today) ? null : () => onDay(day.day),
                  child: Container(
                    decoration: day.day != today
                        ? null
                        : ShapeDecoration(
                            color: c.sun,
                            shape: ridgeShape(RidgeRadius.tile),
                          ),
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      children: [
                        Text(
                          campusDays[day.day.weekday - 1].substring(0, 3),
                          style: context.type.micro.copyWith(
                            color: day.day == today ? c.onSun : c.ink2,
                          ),
                        ),
                        Text(
                          '${day.day.day}',
                          style: context.type
                              .figure(22)
                              .copyWith(
                                color: day.day == today
                                    ? c.onSun
                                    : day.day.isBefore(today)
                                    ? c.ink3
                                    : c.ink,
                              ),
                        ),
                        const Spacer(),
                        if (wordFor(day) case final word?)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              word,
                              style: context.type.micro.copyWith(
                                color: day.day == today
                                    ? c.onSun
                                    : word == 'Holiday'
                                    ? c.ink2
                                    : c.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
