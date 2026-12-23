import 'package:material_ui/material_ui.dart';

import '../../../core/campus_clock.dart';
import '../../../data/study/focus_timer.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';

/// The study time of one week, course by course.
class FocusWeek extends StatelessWidget {
  const FocusWeek({super.key, required this.totals});

  final List<FocusTotal> totals;

  @override
  Widget build(BuildContext context) {
    final most = totals.isEmpty ? 1 : totals.first.minutes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RidgeSpace.l,
      children: [
        for (final total in totals)
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 7,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: RidgeSpace.m,
                  children: [
                    Text(
                      total.course.isNotEmpty
                          ? total.course
                          : total.title.isNotEmpty
                          ? total.title
                          : 'No course',
                      style: context.type.lead,
                    ),
                    Text(
                      studyTime(Duration(minutes: total.minutes)),
                      style: context.type.code,
                    ),
                  ],
                ),
                ExcludeSemantics(
                  child: RidgeBar(
                    progress: total.minutes / most,
                    height: 8,
                    color: context.rc.coursePaint(total.course).tone,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

String _week(DateTime monday, DateTime thisMonday) {
  if (monday == thisMonday) return 'This week';
  if (thisMonday.difference(monday).inDays == 7) return 'Last week';
  final sunday = monday.add(const Duration(days: 6));
  final from = monday.month == sunday.month
      ? '${monday.day}'
      : '${monday.day} ${campusMonths[monday.month - 1]}';
  return '$from to ${sunday.day} ${campusMonths[sunday.month - 1]}';
}

/// Every week that is remembered. Weeks without study time are not listed, and
/// nothing is compared.
Future<void> showFocusWeeks(
  BuildContext context,
  FocusLog log,
  DateTime thisMonday,
) => showRidgeSheet<void>(
  context,
  title: 'Your study time',
  subtitle: 'Kept on this phone for about a semester',
  builder: (context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, monday) in log.weeks.indexed) ...[
        RidgeSection(
          _week(monday, thisMonday),
          first: index == 0,
          trailing: Text(
            studyTime(Duration(minutes: log.minutes(monday))),
            style: context.type.meta,
          ),
        ),
        FocusWeek(totals: log.week(monday)),
      ],
    ],
  ),
);
