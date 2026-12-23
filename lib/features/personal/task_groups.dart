import '../../data/amathuba/amathuba_activity.dart';
import '../../data/personal/personal_models.dart';
import '../../data/portal/student_models.dart' show uctTime;

/// A task of the student's own, or coursework that stays Amathuba's.
class TaskItem {
  const TaskItem.task(PersonalTask this.task) : work = null;

  const TaskItem.work(AmathubaActivity this.work) : task = null;

  final PersonalTask? task;
  final AmathubaActivity? work;

  String get id => task?.id ?? work!.id;

  /// An instant. Null without a date.
  DateTime? get due => task != null ? task!.due : work!.due;

  /// A campus date. Null without one.
  DateTime? get day => switch (task) {
    final task? => task.dueDay,
    null => work!.due == null ? null : campusDay(uctTime(work!.due!)),
  };

  /// Minutes after midnight, when it is due at a time and not just on a day.
  int? get time {
    if (task case final task?) return task.dueTime;
    final due = work!.due == null ? null : uctTime(work!.due!);
    return due == null ? null : due.hour * 60 + due.minute;
  }
}

/// The task page as a diary: what is late, then day by day, then the rest.
class TaskDiary {
  const TaskDiary._(this.late, this.days, this.undated);

  /// [now] is campus time.
  ///
  /// Coursework that is past its date is left out: Amathuba does not always say
  /// whether it was handed in, so "late" could be wrong. [settling] are tasks
  /// that were ticked a moment ago and still show where they were.
  factory TaskDiary(
    DateTime now, {
    Iterable<PersonalTask> tasks = const [],
    Iterable<AmathubaActivity> work = const [],
    Set<String> settling = const {},
  }) {
    final instant = campusInstant(now);
    final items = [
      for (final task in tasks)
        if (!task.isDone || settling.contains(task.id)) TaskItem.task(task),
      for (final activity in work)
        if (!activity.completed && (activity.due?.isAfter(instant) ?? false))
          TaskItem.work(activity),
    ];
    final dated = items.where((item) => item.due != null).toList()
      ..sort((a, b) => a.due!.compareTo(b.due!));
    final days = <DateTime, List<TaskItem>>{};
    for (final item in dated) {
      if (item.due!.isAfter(instant)) (days[item.day!] ??= []).add(item);
    }
    return TaskDiary._(
      dated.where((item) => !item.due!.isAfter(instant)).toList(),
      days,
      items.where((item) => item.due == null).toList(),
    );
  }

  /// Only the student's own.
  final List<TaskItem> late;

  /// By campus date, the nearest first.
  final Map<DateTime, List<TaskItem>> days;
  final List<TaskItem> undated;

  bool get isEmpty => late.isEmpty && days.isEmpty && undated.isEmpty;
}
