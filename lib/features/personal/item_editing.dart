import 'package:flutter/foundation.dart';

import '../../app/campus_store.dart';
import '../../core/calendar_reminders.dart';
import '../../core/campus_clock.dart';
import '../../data/personal/personal_calendar.dart';
import 'clash_check.dart';
import 'entry_draft.dart';
import 'personal_words.dart';
import 'task_draft.dart';

/// Everything one add or edit sheet holds. It outlives the sheet, so that a
/// sheet which was closed by accident can be opened again as it was.
class ItemEditing extends ChangeNotifier {
  ItemEditing({
    required this.store,
    required this.entry,
    required this.task,
    required this.clashes,
    this._isTask = false,
  }) {
    entry.addListener(_edited);
    task.addListener(_edited);
    clashes.addListener(notifyListeners);
  }

  final CampusStore store;
  final EntryDraft entry;
  final TaskDraft task;
  final ClashCheck clashes;

  bool _isTask;
  bool _saving = false;
  bool _asksTitle = false;
  bool _blocked = false;
  String? _problem;

  bool get isTask => _isTask;
  bool get isNew => entry.isNew && task.original == null;
  bool get saving => _saving;

  /// The student wanted to save, and only a title is missing.
  bool get asksTitle => _asksTitle;

  /// The phone does not show notifications, so a reminder would not arrive.
  bool get remindersBlocked => _blocked;

  /// Why it was not saved.
  String? get problem => _problem;

  bool get isTouched => isTask ? task.isTouched : entry.isTouched;

  void _edited() {
    if (_asksTitle && !(isTask ? task.needsTitle : entry.needsTitle)) {
      _asksTitle = false;
    }
    _problem = null;
    notifyListeners();
  }

  /// An event that turns out to be a task, or the other way round, keeps its
  /// name.
  set isTask(bool value) {
    if (value == _isTask) return;

    _isTask = value;
    _asksTitle = false;
    value ? task.title = entry.title : entry.title = task.title;
    notifyListeners();
  }

  /// The reminder is kept when the phone says no. It works from the moment the
  /// student allows it.
  Future<void> setReminder(int? lead) async {
    isTask ? task.remind = lead : entry.remind = lead;
    if (lead == null) {
      _blocked = false;
      return notifyListeners();
    }
    var allowed = true;
    try {
      allowed = await NotificationPermission.instance.request();
    } catch (_) {
      // Without an answer there is nothing to warn about.
    }
    _blocked = !allowed;
    notifyListeners();
  }

  /// Saves, and says what was saved. Null when it was not: the sheet then
  /// shows [asksTitle] or [problem].
  Future<({PersonalChange change, String id})?> save({
    PersonalScope scope = PersonalScope.onlyThis,
  }) async {
    if (_saving) return null;
    if (isTask ? task.needsTitle : entry.needsTitle) {
      _asksTitle = true;
      notifyListeners();
      return null;
    }

    _saving = true;
    _problem = null;
    notifyListeners();
    final calendar = store.personal;
    try {
      if (isTask) {
        final item = task.build(calendar.newId(), DateTime.now().toUtc());
        return (change: await calendar.saveTask(item), id: item.id);
      }
      final built = entry.build(
        entry.original?.entry.id ?? calendar.newId(),
        fallbackTitle: kindWords(entry.kind),
      );
      final original = entry.original;
      final change = original == null
          ? await calendar.saveEntry(built)
          : await calendar.changeOccurrence(original, built, scope: scope);
      return (
        change: change,
        id: '${change.entryId ?? built.id}@${dayKey(built.day)}',
      );
    } on PersonalSaveException catch (error) {
      _problem = error.message;
      return null;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    clashes.dispose();
    entry.dispose();
    task.dispose();
    super.dispose();
  }
}

/// What the button at the bottom of the sheet says.
String saveWords(ItemEditing editing) {
  if (!editing.isNew) return 'Save changes';
  if (editing.isTask) return 'Add task';

  final days = editing.entry.days;
  return days.length > 1
      ? 'Add all ${days.length}'
      : 'Add to ${campusDays[(days.firstOrNull ?? editing.entry.day).weekday - 1]}';
}
