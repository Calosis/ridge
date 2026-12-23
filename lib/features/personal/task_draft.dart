import 'package:flutter/foundation.dart';

import '../../data/personal/personal_models.dart';

/// A task while it is being written.
class TaskDraft extends ChangeNotifier {
  TaskDraft({DateTime? dueDay, this._title = ''})
    : original = null,
      _dueDay = dueDay == null ? null : campusDay(dueDay);

  TaskDraft.of(PersonalTask task)
    : original = task,
      _title = task.title,
      _dueDay = task.dueDay,
      _dueTime = task.dueTime,
      _courseCode = task.courseCode,
      _remind = task.remind;

  /// What is being changed. Null for a new task.
  final PersonalTask? original;

  String _title;
  DateTime? _dueDay;
  int? _dueTime;
  String _courseCode = '';
  int? _remind;
  bool _touched = false;

  String get title => _title;
  DateTime? get dueDay => _dueDay;
  int? get dueTime => _dueTime;
  String get courseCode => _courseCode;
  int? get remind => _remind;
  bool get isTouched => _touched;
  bool get needsTitle => _title.trim().isEmpty;

  void _set(VoidCallback change) {
    change();
    _touched = true;
    notifyListeners();
  }

  set title(String value) {
    if (value != _title) _set(() => _title = value);
  }

  /// Without a day there is no time and nothing to be reminded of.
  set dueDay(DateTime? value) => _set(() {
    _dueDay = value == null ? null : campusDay(value);
    if (value == null) {
      _dueTime = null;
      _remind = null;
    }
  });

  set dueTime(int? value) => _set(() {
    // The two offer different moments for a reminder.
    if (_remind != null && (value == null) != (_dueTime == null)) {
      _remind = value == null ? 0 : 60;
    }
    _dueTime = value;
  });

  set courseCode(String value) =>
      _set(() => _courseCode = value.trim().toUpperCase());

  set remind(int? value) => _set(() => _remind = value);

  PersonalTask build(String id, DateTime created) => PersonalTask(
    id: original?.id ?? id,
    title: _title.trim(),
    created: original?.created ?? created,
    dueDay: _dueDay,
    dueTime: _dueTime,
    courseCode: _courseCode,
    remind: _remind,
    done: original?.done,
    link: original?.link,
  );
}
