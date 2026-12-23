import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/exams/exam_watch.dart';
import '../../data/portal/student_models.dart' show hhmm, uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../student/alert_watch.dart';

/// "Remind me", with the day on which the next timetable is due.
///
/// Empty when nobody knows a day, and for students who have their exams.
class ExamReminderSwitch extends StatefulWidget {
  const ExamReminderSwitch({super.key, required this.watch});

  final ExamWatch watch;

  @override
  State<ExamReminderSwitch> createState() => _ExamReminderSwitchState();
}

class _ExamReminderSwitchState extends State<ExamReminderSwitch> {
  bool busy = false;
  bool refused = false;

  Future<void> _set(bool value) async {
    setState(() => busy = true);
    final done = await widget.watch.setReminding(value);
    if (!mounted) return;
    setState(() {
      busy = false;
      refused = !done;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.watch,
    builder: (context, _) {
      final watch = widget.watch;
      final at = watch.remindsAt;
      if (at == null || !watch.alerts.available) return const SizedBox.shrink();

      final now = ClockScope.now(context), when = uctTime(at);
      return Padding(
        padding: const EdgeInsets.only(top: RidgeSpace.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RidgeGroup(
              children: [
                RidgeSwitchRow(
                  title: 'Remind me',
                  subtitle:
                      'When it’s due, ${dateName(when, now)} at ${hhmm(at)}',
                  icon: PhosphorIconsDuotone.bellRinging,
                  value: watch.reminding,
                  onChanged: busy ? null : _set,
                ),
              ],
            ),
            if (refused)
              Padding(
                padding: const EdgeInsets.only(top: RidgeSpace.m),
                child: RidgeNote(
                  'Your phone doesn’t let Ridge show notifications.',
                  tone: RidgeTone.caution,
                  action: 'Open phone settings',
                  onAction: const AlertWatch().openSettings,
                ),
              ),
          ],
        ),
      );
    },
  );
}
