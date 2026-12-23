import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/personal/personal_calendar.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_select.dart';
import 'clash_check.dart';
import 'entry_draft.dart';
import 'item_editing.dart';
import 'item_editor.dart';
import 'personal_detail.dart';
import 'personal_words.dart';
import 'task_draft.dart';
import 'tasks_page.dart';

export 'clash_check.dart' show UctEvents;

/// Adds an entry, or a task, to the student's own calendar.
///
/// [start] and [end] are campus wall-clock times, such as an empty slot that
/// was tapped; [day] is enough when only the day is known. [events] saves
/// asking UCT again for what the calling page has loaded. [place] and
/// [weekdays] fill in what is already known of something that comes back every
/// week, such as a practice.
///
/// Completes with the first occurrence of a new entry. Null after a task, or
/// when nothing was added.
Future<PersonalOccurrence?> addPersonalItem(
  BuildContext context,
  CampusStore store, {
  DateTime? start,
  DateTime? end,
  DateTime? day,
  bool task = false,
  String title = '',
  String place = '',
  Set<int> weekdays = const {},
  UctEvents? events,
}) => _edit(
  context,
  ItemEditing(
    store: store,
    entry: EntryDraft(
      now: ClockScope.now(context),
      start: start,
      end: end,
      day: day,
      title: title,
      place: place,
      weekdays: weekdays,
    ),
    task: TaskDraft(dueDay: day ?? start, title: title),
    clashes: ClashCheck(store, known: events),
    isTask: task,
  ),
);

/// Changes [occurrence]. Asks which days that is for when it repeats, and
/// completes with the occurrence as it is now. Null when nothing changed.
Future<PersonalOccurrence?> editPersonalEntry(
  BuildContext context,
  CampusStore store,
  PersonalOccurrence occurrence, {
  UctEvents? events,
}) => _edit(
  context,
  ItemEditing(
    store: store,
    entry: EntryDraft.of(occurrence),
    task: TaskDraft(),
    clashes: ClashCheck(store, known: events),
  ),
);

/// Changes a task. Deleting it is in the same sheet.
Future<void> editPersonalTask(
  BuildContext context,
  CampusStore store,
  PersonalTask task,
) => _edit(
  context,
  ItemEditing(
    store: store,
    entry: EntryDraft(now: ClockScope.now(context)),
    task: TaskDraft.of(task),
    clashes: ClashCheck(store),
    isTask: true,
  ),
);

/// Opens an entry or a task by its id: `PersonalOccurrence.id` or
/// `PersonalTask.id`. Says so when it is no longer there, as after a tap on an
/// older notification.
Future<void> openPersonalItem(
  BuildContext context,
  CampusStore store,
  String id, {
  UctEvents? events,
}) async {
  final calendar = store.personal;
  if (calendar.task(id) case final task?) {
    return editPersonalTask(context, store, task);
  }
  final occurrence = calendar.occurrence(id);
  if (occurrence == null) {
    showRidgeToast(context, 'That is no longer in your calendar');
    return;
  }
  await showRidgeSheet<void>(
    context,
    title: occurrence.title,
    subtitle: PersonalDetail.subtitleOf(occurrence),
    builder: (sheet) => PersonalDetail(
      id: occurrence.id,
      store: store,
      events: events,
      titled: false,
      leave: () {
        Navigator.pop(sheet);
        return context;
      },
    ),
  );
}

/// The student's tasks, beside what Amathuba says is due.
Future<void> openTasks(BuildContext context, CampusStore store) =>
    ridgePush<void>(context, TasksPage(store: store));

/// Which days of a repeat something is for. Null when the student thinks
/// better of it.
Future<PersonalScope?> choosePersonalScope(
  BuildContext context,
  PersonalOccurrence occurrence, {
  required String title,
}) => showRidgeOptions<PersonalScope>(
  context,
  title: title,
  options: [
    RidgeOption(
      PersonalScope.onlyThis,
      'Only ${dayWords(occurrence.day, ClockScope.now(context))}',
    ),
    const RidgeOption(
      PersonalScope.thisAndFollowing,
      'This day and all that follow',
    ),
  ],
);

/// How a sheet was left. Without a [change] the student wants the task gone.
typedef _Left = ({PersonalChange? change, String id});

Future<PersonalOccurrence?> _edit(
  BuildContext context,
  ItemEditing editing,
) async {
  editing.clashes.wake();
  final left = await showRidgeSheet<_Left>(
    context,
    title: editing.isNew
        ? 'Add your own'
        : editing.isTask
        ? 'Change task'
        : 'Change entry',
    actions: [
      if (editing.task.original case final task?)
        Builder(
          builder: (sheet) => RidgeRoundButton(
            icon: PhosphorIconsRegular.trash,
            label: 'Delete task',
            size: 36,
            background: Colors.transparent,
            onTap: () =>
                Navigator.pop<_Left>(sheet, (change: null, id: task.id)),
          ),
        ),
    ],
    builder: (_) => ItemEditor(editing: editing),
    footer: (_) => _SaveBar(editing: editing),
  );
  editing.clashes.rest();
  if (!context.mounted) return null;

  if (left == null) {
    // Closed by a swipe, perhaps. What was typed is one tap away.
    if (editing.isTouched) {
      showRidgeToast(
        context,
        editing.isNew ? 'Not added' : 'Not changed',
        action: 'Keep editing',
        onAction: () {
          if (context.mounted) _edit(context, editing);
        },
      );
    }
    return null;
  }

  final calendar = editing.store.personal;
  final change = left.change;
  if (change == null) {
    await deletePersonal(context, () => calendar.removeTasks([left.id]));
    return null;
  }

  final occurrence = editing.isTask ? null : calendar.occurrence(left.id);
  showRidgeToast(
    context,
    !editing.isNew
        ? 'Changed'
        : occurrence == null
        ? 'Task added'
        : 'Added ${dayInSentence(occurrence.day, ClockScope.now(context))}',
    action: 'Undo',
    onAction: () => undoPersonalChange(context, change),
  );
  return occurrence;
}

/// Takes [change] back, and says so when the phone refuses.
Future<void> undoPersonalChange(
  BuildContext context,
  PersonalChange change,
) async {
  try {
    await change.undo();
  } on PersonalSaveException catch (error) {
    if (context.mounted) showRidgeToast(context, error.message);
  }
}

/// Runs a deletion and offers it back.
Future<void> deletePersonal(
  BuildContext context,
  Future<PersonalChange> Function() remove,
) async {
  try {
    final change = await remove();
    if (!context.mounted) return;
    showRidgeToast(
      context,
      'Deleted',
      action: 'Undo',
      onAction: () => undoPersonalChange(context, change),
    );
  } on PersonalSaveException catch (error) {
    if (context.mounted) showRidgeToast(context, error.message);
  }
}

class _SaveBar extends StatelessWidget {
  const _SaveBar({required this.editing});

  final ItemEditing editing;

  Future<void> _save(BuildContext context) async {
    final original = editing.entry.original;
    var scope = PersonalScope.onlyThis;
    if (!editing.isTask && original != null && original.repeats) {
      if (editing.entry.changesRepeat) {
        scope = PersonalScope.thisAndFollowing;
      } else {
        final choice = await choosePersonalScope(
          context,
          original,
          title: 'Change which days?',
        );
        if (choice == null) return;
        scope = choice;
      }
    }
    final saved = await editing.save(scope: scope);
    if (saved != null && context.mounted) {
      Navigator.pop<_Left>(context, (change: saved.change, id: saved.id));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: editing,
    builder: (context, _) => RidgeButton(
      label: saveWords(editing),
      loading: editing.saving,
      expand: true,
      onPressed: () => _save(context),
    ),
  );
}
