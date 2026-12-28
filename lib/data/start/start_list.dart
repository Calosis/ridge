import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../personal/personal_calendar.dart';
import 'start_task.dart';
import 'start_who.dart';

/// Which year the start on [day] belongs to. In the second half of a year it is
/// the next one.
int startYear(DateTime day) => day.month > 6 ? day.year + 1 : day.year;

/// Who the student is this year and what they have ticked, on this phone only.
///
/// It belongs to one year: the next one starts with an empty list. Every
/// account has a list of its own, and so has a visitor, in the same spaces as
/// the student's own calendar. A list that was made before signing in goes on
/// with the account, unless the account has one already.
class StartList extends ChangeNotifier {
  StartList(this.preferences, this._personal) {
    _space = _personal.space;
    _saved = _read(_space);
    _personal.addListener(_moved);
  }

  final SharedPreferences preferences;
  final PersonalCalendar _personal;
  late String _space;
  late _Saved _saved;

  static String keyOf(String space) => 'start.list.$space';

  /// Null before they have said it for [year].
  StartWho? who(int year) => _of(year).who;
  Set<StartTask> done(int year) => _of(year).done;

  /// What this student has no use for, such as a parking disc.
  Set<StartTask> skipped(int year) => _of(year).skipped;

  /// Whether they put the whole list away.
  bool isAway(int year) => _of(year).away;

  Future<void> setWho(int year, StartWho who) =>
      _save(_of(year).copyWith(who: who, away: false));

  Future<void> tick(int year, StartTask task, {required bool done}) {
    final now = _of(year);
    return _save(
      now.copyWith(
        done: done ? {...now.done, task} : ({...now.done}..remove(task)),
        skipped: {...now.skipped}..remove(task),
      ),
    );
  }

  Future<void> skip(int year, StartTask task, {required bool skipped}) {
    final now = _of(year);
    return _save(
      now.copyWith(
        skipped: skipped
            ? {...now.skipped, task}
            : ({...now.skipped}..remove(task)),
        done: {...now.done}..remove(task),
      ),
    );
  }

  Future<void> putAway(int year, {required bool away}) =>
      _save(_of(year).copyWith(away: away));

  _Saved _of(int year) => _saved.year == year ? _saved : _Saved(year);

  Future<void> _save(_Saved saved) async {
    _saved = saved;
    notifyListeners();
    await preferences.setString(keyOf(_space), jsonEncode(saved.toJson()));
  }

  /// Whether [account], a `StudentPortal.personId`, has a list here, in words
  /// that fit after "your". Null is whoever uses Ridge now.
  Future<List<String>> find([String? account]) async => [
    if (preferences.containsKey(_keyFor(account)))
      'list for the start of the year',
  ];

  /// Forgets the list of [account], and nobody else's.
  Future<void> delete([String? account]) async {
    final key = _keyFor(account);
    if (!await preferences.remove(key)) {
      throw StateError('The start list is still on this phone');
    }
    if (key == keyOf(_space)) {
      _saved = _read(_space);
      notifyListeners();
    }
  }

  String _keyFor(String? account) =>
      keyOf(account == null ? _space : PersonalCalendar.spaceOf(account));

  void _moved() {
    if (_personal.space == _space) return;
    final before = _saved;
    final visited = _space;
    _space = _personal.space;
    _saved = _read(_space);
    if (visited == PersonalCalendar.visitor &&
        before.who != null &&
        _saved.year < before.year) {
      // A visitor began, and turns out to be this student.
      _saved = before;
      preferences
        ..setString(keyOf(_space), jsonEncode(before.toJson()))
        ..remove(keyOf(visited));
    }
    notifyListeners();
  }

  _Saved _read(String space) {
    try {
      final text = preferences.getString(keyOf(space));
      return text == null ? const _Saved(0) : _Saved.fromJson(jsonDecode(text));
    } catch (_) {
      return const _Saved(0);
    }
  }

  @override
  void dispose() {
    _personal.removeListener(_moved);
    super.dispose();
  }
}

@immutable
class _Saved {
  const _Saved(
    this.year, {
    this.who,
    this.done = const {},
    this.skipped = const {},
    this.away = false,
  });

  final int year;
  final StartWho? who;
  final Set<StartTask> done;
  final Set<StartTask> skipped;
  final bool away;

  _Saved copyWith({
    StartWho? who,
    Set<StartTask>? done,
    Set<StartTask>? skipped,
    bool? away,
  }) => _Saved(
    year,
    who: who ?? this.who,
    done: Set.unmodifiable(done ?? this.done),
    skipped: Set.unmodifiable(skipped ?? this.skipped),
    away: away ?? this.away,
  );

  Map<String, Object?> toJson() => {
    'year': year,
    'who': ?who?.toJson(),
    'done': [for (final task in done) task.name],
    'skipped': [for (final task in skipped) task.name],
    if (away) 'away': true,
  };

  factory _Saved.fromJson(Object? json) {
    if (json is! Map || json['year'] is! int) return const _Saved(0);
    Set<StartTask> tasks(Object? names) => {
      if (names is List)
        for (final task in StartTask.values)
          if (names.contains(task.name)) task,
    };
    return _Saved(
      json['year'] as int,
      who: StartWho.fromJson(json['who']),
      done: tasks(json['done']),
      skipped: tasks(json['skipped']),
      away: json['away'] == true,
    );
  }
}
