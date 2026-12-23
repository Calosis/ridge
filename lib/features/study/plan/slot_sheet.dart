import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/study/study_planner.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../personal/personal_words.dart';

/// "10:00–11:00".
String slotTimes(StudySlot slot) {
  final from = slot.start.hour * 60 + slot.start.minute;
  return '${clockOf(from)}–${clockOf(from + slot.minutes)}';
}

/// The free times of one day, with the other days one tap away.
Future<StudySlot?> chooseSlot(
  BuildContext context, {
  required StudyPlanner planner,
  required DateTime day,
  required int minutes,
  required List<StudySlot> taken,
  StudySlot? moving,
}) => showRidgeSheet<StudySlot>(
  context,
  title: moving == null ? 'Add a session' : 'Move this session',
  subtitle: 'Times when nothing else is on',
  builder: (_) => _Slots(
    planner: planner,
    day: day,
    minutes: minutes,
    taken: taken,
    moving: moving,
  ),
);

class _Slots extends StatefulWidget {
  const _Slots({
    required this.planner,
    required this.day,
    required this.minutes,
    required this.taken,
    required this.moving,
  });

  final StudyPlanner planner;
  final DateTime day;
  final int minutes;
  final List<StudySlot> taken;
  final StudySlot? moving;

  @override
  State<_Slots> createState() => _SlotsState();
}

class _SlotsState extends State<_Slots> {
  late DateTime day = widget.day;

  static bool _within(StudySlot slot, DayPart part) {
    final from = slot.start.hour * 60 + slot.start.minute;
    return from >= part.from && from < part.to;
  }

  Widget _turn(IconData icon, String label, int to, List<DateTime> days) {
    final there = to >= 0 && to < days.length;
    return RidgeRoundButton(
      icon: icon,
      label: label,
      size: 40,
      color: there ? context.rc.ink : context.rc.ink3,
      background: context.rc.neutralFill,
      onTap: there ? () => setState(() => day = days[to]) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.planner.days, at = days.indexOf(day);
    final slots = widget.planner.free(
      day,
      minutes: widget.minutes,
      taken: widget.taken,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RidgeSpace.l,
      children: [
        Row(
          spacing: RidgeSpace.s,
          children: [
            Expanded(
              child: Text(
                dayWords(day, widget.planner.now),
                style: context.type.heading,
              ),
            ),
            _turn(PhosphorIconsBold.caretLeft, 'Day before', at - 1, days),
            _turn(PhosphorIconsBold.caretRight, 'Day after', at + 1, days),
          ],
        ),
        if (slots.isEmpty)
          Text(
            'No free ${widget.minutes} minutes between '
            '${clockOf(DayPart.morning.from)} and '
            '${clockOf(DayPart.evening.to)}.',
            style: context.type.body,
          ),
        for (final part in DayPart.values)
          if (slots.any((slot) => _within(slot, part)))
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: RidgeSpace.s,
              children: [
                Text(part.label, style: context.type.meta),
                Wrap(
                  spacing: RidgeSpace.s,
                  runSpacing: RidgeSpace.s,
                  children: [
                    for (final slot in slots)
                      if (_within(slot, part))
                        RidgeChip(
                          slotTimes(slot),
                          selected: slot == widget.moving,
                          onSelected: () => Navigator.pop(context, slot),
                        ),
                  ],
                ),
              ],
            ),
      ],
    );
  }
}
