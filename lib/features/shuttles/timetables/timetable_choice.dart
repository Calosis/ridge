import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/shuttles/shuttle_timetable.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';

/// Which published table applies to a day. Automatic is right almost always;
/// this is for one-off holidays and special timetables.
Future<void> showTimetableChoice(
  BuildContext context, {
  required String day,
  required List<Timetable> tables,
  required String? selected,
  required bool holiday,
  required ValueChanged<bool> onHoliday,
  required ValueChanged<String?> onTable,
}) => showRidgeSheet<void>(
  context,
  title: 'Timetable for this day',
  subtitle: day,
  builder: (_) => _TimetableChoice(
    tables: tables,
    selected: selected,
    holiday: holiday,
    onHoliday: onHoliday,
    onTable: onTable,
  ),
);

class _TimetableChoice extends StatefulWidget {
  const _TimetableChoice({
    required this.tables,
    required this.selected,
    required this.holiday,
    required this.onHoliday,
    required this.onTable,
  });

  final List<Timetable> tables;
  final String? selected;
  final bool holiday;
  final ValueChanged<bool> onHoliday;
  final ValueChanged<String?> onTable;

  @override
  State<_TimetableChoice> createState() => _TimetableChoiceState();
}

class _TimetableChoiceState extends State<_TimetableChoice> {
  late bool holiday = widget.holiday;
  late String? selected = widget.selected;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (gid, label) in [
        (null, 'Automatic'),
        for (final table in widget.tables) (table.gid, table.label),
      ])
        Semantics(
          container: true,
          selected: selected == gid,
          child: RidgePress(
            haptic: true,
            depth: .985,
            onTap: () {
              widget.onTable(gid);
              Navigator.pop(context);
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 50),
              child: Row(
                children: [
                  Expanded(child: Text(label, style: context.type.lead)),
                  if (selected == gid)
                    Icon(
                      PhosphorIconsBold.check,
                      size: 18,
                      color: context.rc.link,
                    ),
                ],
              ),
            ),
          ),
        ),
      const Divider(height: 25),
      MergeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Public holiday', style: context.type.lead),
                  Text(
                    'Ridge turns this on for public holidays. If it missed '
                    'one, turn it on here.',
                    style: context.type.meta,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Switch(
              value: holiday,
              onChanged: (value) {
                setState(() {
                  holiday = value;
                  selected = null;
                });
                widget.onHoliday(value);
              },
            ),
          ],
        ),
      ),
      const SizedBox(height: RidgeSpace.l),
      Text(
        'Ridge shows times after midnight on the day in UCT’s timetable. UCT’s '
        'notes may say something else.',
        style: context.type.meta,
      ),
    ],
  );
}
