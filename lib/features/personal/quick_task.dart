import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/personal/personal_calendar.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_date_picker.dart';
import 'personal_sheets.dart';
import 'personal_words.dart';

/// Chooses the day something is due: none, one of the next two, or any other.
class DueChips extends StatelessWidget {
  const DueChips({super.key, required this.due, required this.onChanged});

  /// A campus date.
  final DateTime? due;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final today = campusDay(now);
    final days = [null, today, today.add(const Duration(days: 1))];
    final near = days.indexOf(due);
    return RidgeChipBar<int>(
      value: near < 0 ? days.length : near,
      values: {
        0: 'No date',
        1: 'Today',
        2: 'Tomorrow',
        3: near < 0 ? dayWords(due!, now) : 'Pick a day',
      },
      icons: const {3: PhosphorIconsRegular.calendarBlank},
      onChanged: (choice) async {
        if (choice < days.length) return onChanged(days[choice]);

        final day = await showScheduleDatePicker(
          context: context,
          initialDate: due ?? days.last!,
          today: now,
          confirmLabel: 'Due this day',
        );
        if (day != null) onChanged(campusDay(day));
      },
    );
  }
}

/// Writes down one task after another without leaving the list.
class QuickTask extends StatefulWidget {
  const QuickTask({super.key, required this.store});

  final CampusStore store;

  @override
  State<QuickTask> createState() => _QuickTaskState();
}

class _QuickTaskState extends State<QuickTask> {
  final text = TextEditingController();
  final focus = FocusNode();

  /// Kept for the next task: a list is often for one day.
  DateTime? due;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    text.addListener(_changed);
    focus.addListener(_changed);
  }

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  Future<void> _add() async {
    final title = text.text.trim();
    if (title.isEmpty || saving) return;

    saving = true;
    final calendar = widget.store.personal;
    try {
      await calendar.saveTask(
        PersonalTask(
          id: calendar.newId(),
          title: title,
          created: DateTime.now().toUtc(),
          dueDay: due,
        ),
      );
      if (!mounted) return;
      text.clear();
      focus.requestFocus();
    } on PersonalSaveException catch (error) {
      if (mounted) showRidgeToast(context, error.message);
    } finally {
      saving = false;
    }
  }

  Future<void> _more() async {
    focus.unfocus();
    await addPersonalItem(context, widget.store, day: due, task: true);
  }

  @override
  Widget build(BuildContext context) {
    final empty = text.text.trim().isEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeResize(
          duration: RidgeMotion.quick,
          alignment: Alignment.bottomCenter,
          child: !focus.hasFocus && empty
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: RidgeSpace.s),
                  child: DueChips(
                    due: due,
                    onChanged: (day) => setState(() => due = day),
                  ),
                ),
        ),
        Row(
          children: [
            Expanded(
              child: RidgeSearchField(
                hint: 'Add a task',
                icon: PhosphorIconsRegular.circle,
                controller: text,
                focusNode: focus,
                color: context.rc.surface,
                onSubmitted: (_) => _add(),
              ),
            ),
            const SizedBox(width: RidgeSpace.s),
            RidgeRoundButton(
              icon: empty
                  ? PhosphorIconsRegular.calendarPlus
                  : PhosphorIconsBold.arrowUp,
              label: empty ? 'Add with a time or reminder' : 'Add task',
              onTap: empty ? _more : _add,
            ),
          ],
        ),
      ],
    );
  }
}
