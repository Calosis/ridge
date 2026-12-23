import 'package:flutter/foundation.dart';

import '../../data/personal/personal_models.dart';

/// An entry while it is being written. Every setter keeps the rest sensible,
/// so there is no wrong combination to explain to the student.
class EntryDraft extends ChangeNotifier {
  /// A new entry. [start] and [end] are campus times.
  EntryDraft({
    required DateTime now,
    DateTime? start,
    DateTime? end,
    DateTime? day,
    this._title = '',
    this._place = '',
    Set<int> weekdays = const {},
  }) : _original = null {
    final at = start ?? _nextSlot(now, day);
    _day = campusDay(at);
    _from = at.hour * 60 + at.minute;
    final length = end == null || !end.isAfter(at)
        ? 60
        // A gap of three hours is no reason for an entry of three hours.
        : end.difference(at).inMinutes.clamp(5, weekdays.isEmpty ? 120 : 1440);
    _to = _from + length;
    if (weekdays.isNotEmpty) {
      _repeat = WeeklyRepeat(weekdays: weekdays, until: _day.add(_usualRepeat));
    }
  }

  EntryDraft.of(PersonalOccurrence occurrence)
    : _original = occurrence,
      _title = occurrence.entry.title,
      _place = occurrence.entry.place {
    final entry = occurrence.entry;
    _kind = entry.kind;
    _day = occurrence.day;
    _allDay = entry.allDay;
    _from = entry.from ?? 9 * 60;
    _to = entry.to ?? 10 * 60;
    _placeId = entry.placeId;
    _courseCode = entry.courseCode;
    _hue = entry.hue;
    _note = entry.note;
    _remind = entry.remind;
    _repeat = entry.repeat;
  }

  /// The next full hour, or 09:00 on a day that is not today.
  static DateTime _nextSlot(DateTime now, DateTime? day) {
    final date = campusDay(day ?? now);
    if (date != campusDay(now)) return date.add(const Duration(hours: 9));

    final hour = now.minute == 0 ? now.hour : now.hour + 1;
    return date.add(Duration(hours: hour));
  }

  final PersonalOccurrence? _original;

  /// What is being changed. Null for a new entry.
  PersonalOccurrence? get original => _original;

  bool get isNew => _original == null;

  String _title;
  PersonalKind _kind = PersonalKind.event;
  late DateTime _day;
  bool _allDay = false;
  late int _from;
  late int _to;
  String _place;
  String? _placeId;
  String _courseCode = '';
  PersonalHue? _hue;
  String _note = '';
  int? _remind;
  WeeklyRepeat? _repeat;
  bool _touched = false;

  String get title => _title;
  PersonalKind get kind => _kind;
  DateTime get day => _day;
  bool get allDay => _allDay;
  int get from => _from;
  int get to => _to;
  Duration get length => Duration(minutes: _to - _from);
  bool get endsNextDay => !_allDay && _to > 1440;
  String get place => _place;
  String get courseCode => _courseCode;
  PersonalHue? get hue => _hue;
  String get note => _note;
  int? get remind => _remind;
  WeeklyRepeat? get repeat => _repeat;

  /// Whether anything would be lost by closing the sheet.
  bool get isTouched => _touched;

  /// Without a title, a shift is still a shift. An event needs one.
  bool get needsTitle => _title.trim().isEmpty && _kind == PersonalKind.event;

  void _set(VoidCallback change) {
    change();
    _touched = true;
    notifyListeners();
  }

  set title(String value) {
    if (value != _title) _set(() => _title = value);
  }

  set kind(PersonalKind value) => _set(() => _kind = value);

  set day(DateTime value) => _set(() {
    final before = _day;
    _day = campusDay(value);
    final repeat = _repeat;
    if (repeat == null) return;

    // "Every Thursday" moved to a Friday becomes "every Friday".
    final weekdays = {...repeat.weekdays};
    if (weekdays.remove(before.weekday)) weekdays.add(_day.weekday);
    final later = repeat.until.difference(before);
    _repeat = WeeklyRepeat(
      weekdays: weekdays,
      until: repeat.until.isBefore(_day) ? _day.add(later) : repeat.until,
    );
  });

  set allDay(bool value) => _set(() {
    if (value == _allDay) return;

    _allDay = value;
    // The two offer different moments for a reminder.
    if (_remind != null) _remind = value ? 1440 : 30;
  });

  /// Moves the whole entry. Its length stays.
  set from(int value) => _set(() {
    final length = _to - _from;
    _from = value;
    _to = value + length;
  });

  /// A finish before the start is on the next day.
  set to(int value) => _set(() {
    final time = value % 1440;
    _to = time > _from ? time : time + 1440;
  });

  void setPlace(String name, [String? id]) => _set(() {
    _place = name.trim();
    _placeId = _place.isEmpty ? null : id;
  });

  set courseCode(String value) =>
      _set(() => _courseCode = value.trim().toUpperCase());

  set hue(PersonalHue? value) => _set(() => _hue = value);

  set note(String value) {
    if (value != _note) _set(() => _note = value);
  }

  set remind(int? value) => _set(() => _remind = value);

  /// A term is about this long. The student sees the date and can change it.
  static const _usualRepeat = Duration(days: 7 * 11);

  void setRepeating(bool value) => _set(
    () => _repeat = value
        ? WeeklyRepeat(weekdays: {_day.weekday}, until: _day.add(_usualRepeat))
        : null,
  );

  /// The last weekday stays on: an entry that never happens helps nobody.
  void toggleWeekday(int weekday) {
    final repeat = _repeat;
    if (repeat == null) return;

    final weekdays = {...repeat.weekdays};
    if (!weekdays.remove(weekday)) weekdays.add(weekday);
    if (weekdays.isEmpty) return;
    _set(() {
      _repeat = repeat.copyWith(weekdays: weekdays);
      // Until this Sunday, but only on Mondays: reach the first Monday.
      if (preview.nextOn(_day) == null) {
        _repeat = _repeat!.copyWith(until: _day.add(const Duration(days: 7)));
      }
    });
  }

  set until(DateTime value) {
    final repeat = _repeat;
    if (repeat == null) return;

    _set(() {
      _repeat = repeat.copyWith(until: value);
      final first = _firstDay(repeat.weekdays);
      if (campusDay(value).isBefore(first)) {
        _repeat = repeat.copyWith(until: first);
      }
    });
  }

  DateTime _firstDay(Set<int> weekdays) {
    var day = _day;
    while (!weekdays.contains(day.weekday)) {
      day = day.add(const Duration(days: 1));
    }
    return day;
  }

  /// Whether a change of [repeat] makes "only this day" impossible.
  bool get changesRepeat {
    final before = _original?.entry.repeat, after = _repeat;
    if (before == null) return false;
    if (after == null) return true;
    if (before == after) return false;

    // Moving one Thursday to a Friday is not a change of the pattern.
    final moved = {...before.weekdays}
      ..remove(_original!.day.weekday)
      ..add(_day.weekday);
    return after.until != before.until ||
        !setEquals(
          after.weekdays,
          _day == _original.day ? before.weekdays : moved,
        );
  }

  /// The entry as it stands, for showing and for finding clashes.
  PersonalEntry get preview => _build(_original?.entry.id ?? 'new');

  /// How often it happens from the day in this draft on.
  List<DateTime> get days {
    final entry = preview;
    final days = <DateTime>[];
    var next = entry.nextOn(_day);
    while (next != null) {
      days.add(next.day);
      if (entry.repeat == null) break;
      next = entry.nextOn(next.day.add(const Duration(days: 1)));
    }
    return days;
  }

  /// The entry to save, beginning on the first day it happens.
  PersonalEntry build(String id, {required String fallbackTitle}) {
    final entry = _build(id);
    return entry.copyWith(
      title: entry.title.isEmpty ? fallbackTitle : entry.title,
      day: entry.nextOn(_day)?.day,
    );
  }

  PersonalEntry _build(String id) => PersonalEntry(
    id: id,
    title: _title.trim(),
    day: _day,
    from: _allDay ? null : _from,
    to: _allDay ? null : _to,
    kind: _kind,
    place: _place,
    placeId: _placeId,
    courseCode: _courseCode,
    hue: _hue,
    note: _note.trim(),
    remind: _remind,
    repeat: _repeat,
    // Other days that were deleted or changed stay that way.
    skipped: _original?.entry.skipped ?? const [],
    series: _original?.entry.series,
    link: _original?.entry.link,
  );
}
