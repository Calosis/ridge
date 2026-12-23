import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/portal/student_portal.dart';
import '../portal/student_models.dart' show StudentEvent, uctTime;
import 'class_venue.dart';
import 'personal_document.dart';
import 'personal_models.dart';

export 'class_venue.dart';
export 'personal_document.dart';
export 'personal_models.dart';

/// Which days of a repeating entry a change is for.
enum PersonalScope { onlyThis, thisAndFollowing }

/// Something on the phone kept a student's calendar from being read in full.
enum PersonalProblem {
  /// The latest copy was damaged. The one before it is shown.
  olderCopy,

  /// Some items were damaged. The others are shown.
  partlyRead,

  /// Nothing could be read.
  unreadable,

  /// Saved by a later version of Ridge, which this one must not overwrite.
  newerVersion,
}

/// The phone did not save a change. What was there before is still there.
class PersonalSaveException implements Exception {
  const PersonalSaveException(this.message);

  /// Says what happened and what to do, ready to show.
  final String message;

  @override
  String toString() => message;
}

/// A change that was made, and the way back.
class PersonalChange {
  const PersonalChange._(
    this._calendar,
    this._space,
    this._restore, {
    this.entryId,
  });

  /// Where [PersonalCalendar.changeOccurrence] put what was edited. One day of
  /// a repeat becomes an entry of its own, with a new id.
  final String? entryId;

  final PersonalCalendar _calendar;
  final String _space;
  final PersonalDocument Function(PersonalDocument) _restore;

  /// Puts back only what this change touched. Anything done since stays.
  Future<void> undo() => _calendar._change(_space, _restore);
}

/// A student's own entries and tasks, on this phone only.
///
/// Every account has a space of its own, and so has a visitor. When a UCT
/// session lapses, or the phone is offline, the space of the account stays
/// open: it is still the same student. Only [signedOut] closes it. A closed
/// space stays on the phone, unseen, until that account signs in again.
class PersonalCalendar extends ChangeNotifier {
  PersonalCalendar(
    this.preferences,
    this.portal, {
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random() {
    _space = preferences.getString(_spaceKey) ?? visitor;
    _read();
    portal.addListener(_sessionChanged);
    _sessionChanged();
  }

  static const visitor = 'visitor';
  static const _spaceKey = 'personal.space';
  static const _leftKey = 'personal.leftWithVisitor';

  final SharedPreferences preferences;
  final StudentPortal portal;
  final DateTime Function() _now;
  final Random _random;

  late String _space;
  PersonalDocument _document = const PersonalDocument();
  PersonalDocument? _visitorDocument;
  PersonalProblem? _problem;
  Future<void> _writes = Future.value();
  bool _lapsed = false;
  bool _confirmed = false;
  bool _disposed = false;

  /// Tells spaces apart without naming the student. [visitor] for a visitor.
  String get space => _space;

  bool get isVisitor => _space == visitor;

  /// The entries of an account are showing, but its UCT session is over.
  /// Signing out is still the way to hide them. A start without a signal is
  /// not a lapse.
  bool get lapsed => _lapsed;

  PersonalProblem? get problem => _problem;

  Iterable<PersonalEntry> get entries => _document.entries.values;

  /// Open and done, in the order they were added.
  Iterable<PersonalTask> get tasks => _document.tasks.values;

  /// Where the student says classes are, by id. The same object until one of
  /// them changes.
  Map<String, ClassVenue> get venues => _document.venues;

  bool get isEmpty => _document.isEmpty;

  PersonalEntry? entry(String id) => _document.entries[id];

  PersonalTask? task(String id) => _document.tasks[id];

  /// Finds an occurrence by its id, also from a link or a home-screen widget.
  /// Null when that day was deleted or moved. The id of an entry gives the
  /// next time it happens, or else the first.
  PersonalOccurrence? occurrence(String id) {
    final split = id.lastIndexOf('@');
    if (split < 0) {
      final found = entry(id);
      return found?.nextOn(campusDay(uctTime(_now()))) ??
          found?.nextOn(DateTime.utc(1));
    }

    final day = DateTime.tryParse('${id.substring(split + 1)}T00:00:00Z');
    final found = entry(id.substring(0, split));
    return day == null || found == null || !found.startsOn(day)
        ? null
        : PersonalOccurrence(found, day);
  }

  /// Everything that overlaps the instants [from] to [to], repeats included.
  /// All-day entries come first on their day, the rest by when they start.
  List<PersonalOccurrence> between(DateTime from, DateTime to) =>
      [for (final entry in entries) ...entry.between(from, to)]..sort((a, b) {
        final start = a.start.compareTo(b.start);
        if (start != 0) return start;
        if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
        return a.end.compareTo(b.end);
      });

  /// What is on during the campus date [day], also when it began the day
  /// before.
  List<PersonalOccurrence> on(DateTime day) {
    final start = campusInstant(campusDay(day));
    return between(start, start.add(const Duration(days: 1)));
  }

  /// Open tasks that are due before the instant [before], late ones included.
  List<PersonalTask> dueTasks(DateTime before) => [
    for (final task in tasks)
      if (!task.isDone && (task.due?.isBefore(before) ?? false)) task,
  ]..sort((a, b) => a.due!.compareTo(b.due!));

  /// An id for a new entry or task. Also good for many in a row.
  String newId() =>
      '${_now().microsecondsSinceEpoch.toRadixString(36)}'
      '${_random.nextInt(0x7fffffff).toRadixString(36)}';

  // Changes. All of them throw a [PersonalSaveException] when the phone does
  // not save them, and then nothing has changed.

  /// Adds entries, or replaces the ones with the same id, in one write.
  Future<PersonalChange> saveEntries(Iterable<PersonalEntry> entries) =>
      _replace(entries: {for (final entry in entries) entry.id: entry});

  Future<PersonalChange> saveEntry(PersonalEntry entry) => saveEntries([entry]);

  /// Saves [edited] over [occurrence], for that day alone or from then on.
  ///
  /// Days that were changed on their own before keep those changes.
  Future<PersonalChange> changeOccurrence(
    PersonalOccurrence occurrence,
    PersonalEntry edited, {
    PersonalScope scope = PersonalScope.onlyThis,
  }) {
    final entry = occurrence.entry;
    if (entry.repeat == null) {
      return _replace(
        entries: {entry.id: edited.copyWith(id: entry.id)},
        entryId: entry.id,
      );
    }
    if (scope == PersonalScope.onlyThis) {
      final own = edited.copyWith(
        id: newId(),
        repeat: null,
        skipped: const [],
        series: entry.id,
      );
      return _replace(
        entries: {entry.id: _without(entry, occurrence.day), own.id: own},
        entryId: own.id,
      );
    }

    final earlier = _endingBefore(entry, occurrence.day);
    if (earlier == null) {
      return _replace(
        entries: {
          entry.id: edited.copyWith(id: entry.id, skipped: entry.skipped),
        },
        entryId: entry.id,
      );
    }
    final later = edited.copyWith(
      id: newId(),
      skipped: entry.skipped.where((day) => day.isAfter(occurrence.day)),
      series: null,
    );
    return _replace(
      entries: {
        entry.id: earlier,
        later.id: later,
        for (final own in _changedDays(entry, occurrence.day))
          own.id: own.copyWith(series: later.id),
      },
      entryId: later.id,
    );
  }

  /// Takes away one day of a repeat, or that day and all that follow it.
  Future<PersonalChange> removeOccurrence(
    PersonalOccurrence occurrence, {
    PersonalScope scope = PersonalScope.onlyThis,
  }) {
    final entry = occurrence.entry;
    if (entry.repeat == null) return _replace(entries: {entry.id: null});
    if (scope == PersonalScope.onlyThis) {
      return _replace(entries: {entry.id: _without(entry, occurrence.day)});
    }
    return _replace(
      entries: {
        entry.id: _endingBefore(entry, occurrence.day),
        for (final own in _changedDays(entry, occurrence.day)) own.id: null,
      },
    );
  }

  /// Null when nothing of [entry] is left.
  static PersonalEntry? _without(PersonalEntry entry, DateTime day) {
    final rest = entry.copyWith(skipped: {...entry.skipped, day});
    return rest.nextOn(rest.day) == null ? null : rest;
  }

  static PersonalEntry? _endingBefore(PersonalEntry entry, DateTime day) {
    final rest = entry.copyWith(
      repeat: entry.repeat!.copyWith(
        until: day.subtract(const Duration(days: 1)),
      ),
      skipped: entry.skipped.where((skipped) => skipped.isBefore(day)),
    );
    return rest.nextOn(rest.day) == null ? null : rest;
  }

  Iterable<PersonalEntry> _changedDays(PersonalEntry entry, DateTime from) =>
      entries.where((own) => own.series == entry.id && !own.day.isBefore(from));

  Future<PersonalChange> saveTask(PersonalTask task) =>
      _replace(tasks: {task.id: task});

  Future<PersonalChange> removeTasks(Iterable<String> ids) =>
      _replace(tasks: {for (final id in ids) id: null});

  Future<PersonalChange> setTaskDone(String id, bool done) {
    final task = this.task(id);
    return _replace(
      tasks: {
        if (task != null && task.isDone != done)
          id: task.copyWith(done: done ? _now().toUtc() : null),
      },
    );
  }

  /// What the student wrote down for the class [event], also when UCT gives a
  /// venue by now. What is for that one day comes before what is for each week.
  ClassVenue? venueOf(StudentEvent event) {
    if (venues.isEmpty) return null;

    final key = ClassKey.of(event);
    if (key == null) return null;
    ClassVenue? weekly;
    for (final venue in venues.values) {
      if (!venue.matches(key)) continue;
      if (venue.day != null) return venue;
      weekly = venue;
    }
    return weekly;
  }

  /// Saves [venue] for its classes, in place of what they had. [instead] is the
  /// one it was made from, which ends where it was for one day only.
  ///
  /// What is left of earlier semesters goes at the same time.
  Future<PersonalChange> placeClass(ClassVenue venue, {ClassVenue? instead}) {
    final term = ClassKey.termOf(campusDay(uctTime(_now())));
    ClassVenue? rest(ClassVenue other) {
      if (other.term.compareTo(term) < 0) return null;
      if (!other.isLike(venue)) return other;
      if (other.day != null) {
        return other.id == instead?.id ||
                other.day == venue.day && venue.slots.containsAll(other.slots)
            ? null
            : other;
      }
      return venue.day == null ? other.without(venue.slots) : other;
    }

    return _replace(
      venues: {
        for (final other in venues.values)
          if (rest(other) case final left when !identical(left, other))
            other.id: left,
        venue.id: venue,
      },
    );
  }

  Future<PersonalChange> removeVenue(ClassVenue venue) =>
      _replace(venues: {venue.id: null});

  /// UCT gives [given] for a class with [venue] by now, and the student knows.
  /// [keep] says which of the two counts from here on. Null leaves that as it
  /// is.
  Future<PersonalChange?> answerVenue(
    ClassVenue venue,
    String given, {
    bool? keep,
  }) async {
    final now = venues[venue.id];
    if (now == null || keep == null && now.knowsOf(given)) return null;
    return _replace(venues: {venue.id: now.answered(given, keep: keep)});
  }

  Future<PersonalChange> _replace({
    Map<String, PersonalEntry?> entries = const {},
    Map<String, PersonalTask?> tasks = const {},
    Map<String, ClassVenue?> venues = const {},
    String? entryId,
  }) async {
    final space = _space;
    var before = const PersonalDocument();
    await _change(space, (document) {
      before = document;
      return document.change(entries: entries, tasks: tasks, venues: venues);
    });
    return PersonalChange._(
      this,
      space,
      (document) => document.change(
        entries: {for (final id in entries.keys) id: before.entries[id]},
        tasks: {for (final id in tasks.keys) id: before.tasks[id]},
        venues: {for (final id in venues.keys) id: before.venues[id]},
      ),
      entryId: entryId,
    );
  }

  /// Work on what is saved runs one after the other.
  Future<void> _queue(Future<void> Function() work) {
    final done = _writes.then((_) => work());
    _writes = done.then((_) {}, onError: (_) {});
    return done;
  }

  /// Nothing changes on screen before it is on the phone.
  Future<void> _change(
    String space,
    PersonalDocument Function(PersonalDocument) edit,
  ) => _queue(() async {
    final (:document, :problem) = space == _space
        ? (document: _document, problem: _problem)
        : _load(space);
    if (problem == PersonalProblem.newerVersion) {
      throw const PersonalSaveException(
        'A newer version of Ridge saved your calendar. Update Ridge to change it.',
      );
    }
    final next = edit(document);
    await _save(space, next);
    if (space == visitor) _visitorDocument = null;
    if (space == _space) _document = next;
    _notify();
  });

  // Storage

  static String _key(String space) => 'personal.v1.$space';

  static String _previousKey(String space) => '${_key(space)}.previous';

  static String _damagedKey(String space) => '${_key(space)}.damaged';

  /// The copy it replaces is kept until the next change, so there is always one
  /// that was written in full. A damaged one is set aside instead.
  Future<void> _save(String space, PersonalDocument document) async {
    const failed = PersonalSaveException(
      'Not saved. Check that your phone has space left, then try again.',
    );
    final current = preferences.getString(_key(space));
    try {
      if (current != null) {
        final kept = _isWhole(current)
            ? await preferences.setString(_previousKey(space), current)
            : await _setAside(space, current);
        if (!kept) throw failed;
      }
      if (!await preferences.setString(_key(space), document.encode())) {
        throw failed;
      }
    } on PersonalSaveException {
      rethrow;
    } catch (_) {
      throw failed;
    }
  }

  static bool _isWhole(String source) {
    try {
      return PersonalDocument.decode(source).unread == 0;
    } on FormatException {
      return false;
    }
  }

  Future<bool> _setAside(String space, String source) async {
    final kept = preferences.getStringList(_damagedKey(space)) ?? const [];
    return kept.contains(source) ||
        await preferences.setStringList(_damagedKey(space), [...kept, source]);
  }

  ({PersonalDocument document, PersonalProblem? problem}) _load(String space) {
    final source = preferences.getString(_key(space));
    if (source == null) {
      return (document: const PersonalDocument(), problem: null);
    }
    try {
      final read = PersonalDocument.decode(source);
      return (
        document: read.document,
        problem: read.newer
            ? PersonalProblem.newerVersion
            : read.unread > 0
            ? PersonalProblem.partlyRead
            : null,
      );
    } on FormatException {
      // The copy before it may still be good.
    }
    try {
      final previous = PersonalDocument.decode(
        preferences.getString(_previousKey(space)) ?? '',
      );
      if (!previous.newer) {
        return (
          document: previous.document,
          problem: PersonalProblem.olderCopy,
        );
      }
    } on FormatException {
      // There is none, or it is damaged too.
    }
    return (
      document: const PersonalDocument(),
      problem: PersonalProblem.unreadable,
    );
  }

  void _read() {
    final (:document, :problem) = _load(_space);
    _document = document;
    _problem = problem;
  }

  /// The student has read about [problem]. What is shown becomes the copy that
  /// opens next time, and the damaged one is set aside on the phone.
  Future<void> acknowledgeProblem() async {
    final space = _space;
    if (_problem == null || _problem == PersonalProblem.newerVersion) return;

    await _change(space, (document) => document);
    if (space != _space) return;
    _problem = null;
    _notify();
  }

  // Accounts

  /// The [space] of [personId], for what else is kept apart for each account.
  static String spaceOf(String personId) => _spaceOf(personId);

  static String _spaceOf(String personId) =>
      sha256.convert(utf8.encode('ridge.personal|$personId')).toString();

  void _sessionChanged() {
    final account = portal.account;
    final space = account == null || account.isEmpty
        ? _space
        : _spaceOf(account);
    _open(
      space,
      // Without a signal UCT has not said anything, and nothing is over.
      lapsed:
          space != visitor &&
          !portal.authenticated &&
          portal.session != StudentSession.unconfirmed,
    );
  }

  void _open(String space, {required bool lapsed}) {
    final confirmed = space != visitor && portal.authenticated;
    if (space == _space && lapsed == _lapsed && confirmed == _confirmed) return;

    _lapsed = lapsed;
    _confirmed = confirmed;
    if (space != _space) {
      _space = space;
      space == visitor
          ? preferences.remove(_spaceKey)
          : preferences.setString(_spaceKey, space);
      _read();
    }
    _notify();
  }

  /// Hides the entries and tasks of the account that signed out, and shows
  /// those of a visitor. `CampusStore.signOut` calls this.
  void signedOut() => _open(visitor, lapsed: false);

  /// What [account], a `StudentPortal.personId`, has on this phone, in words
  /// that follow "your". Empty when there is nothing. Null is whoever's
  /// entries are showing, also when their session has lapsed.
  Future<List<String>> find([String? account]) async {
    await _writes;
    final space = account == null ? _space : _spaceOf(account);
    final (:document, :problem) = _load(space);
    // What cannot be read can still be deleted.
    final all = problem != null || preferences.containsKey(_damagedKey(space));
    return [
      if (all || document.entries.isNotEmpty) 'calendar entries',
      if (all || document.tasks.isNotEmpty) 'tasks',
      if (document.venues.isNotEmpty) 'class venues',
    ];
  }

  /// Deletes everything [account] has on this phone, for good. Its reminders
  /// go with it. Throws a [PersonalSaveException] when something is left.
  /// Null is the same as for [find].
  Future<void> delete([String? account]) {
    final space = account == null ? _space : _spaceOf(account);
    return _queue(() async {
      await _erase(space);
      if (space == visitor) _visitorDocument = null;
      if (space == _space) _read();
      _notify();
    });
  }

  Future<void> _erase(String space, {bool damaged = true}) async {
    var gone = true;
    try {
      for (final key in [
        _key(space),
        _previousKey(space),
        if (damaged) _damagedKey(space),
      ]) {
        gone = await preferences.remove(key) && gone;
      }
    } catch (_) {
      gone = false;
    }
    if (!gone) {
      throw const PersonalSaveException(
        'Your phone didn’t delete everything. Try again.',
      );
    }
  }

  /// What was added before signing in, while this account has not brought it
  /// along. Null for a visitor, when there is nothing, and until UCT has
  /// confirmed whose account it is.
  PersonalDocument? get fromVisitor {
    if (!_confirmed) return null;

    final waiting = _visitorDocument ??= _load(visitor).document;
    return waiting.entries.isEmpty && waiting.tasks.isEmpty ? null : waiting;
  }

  /// Whether to ask about [fromVisitor]. It stays there after a "not now".
  bool get offersVisitorItems {
    final waiting = fromVisitor;
    return waiting != null && preferences.getString(_leftKey) != _left(waiting);
  }

  String _left(PersonalDocument waiting) => sha256
      .convert(
        utf8.encode(
          [_space, ...waiting.entries.keys, ...waiting.tasks.keys].join('|'),
        ),
      )
      .toString();

  /// Moves [fromVisitor] into this account. It is written there before it is
  /// taken away here, so an interruption can only leave it in both places, and
  /// ids make a second attempt harmless.
  Future<void> bringVisitorItems() async {
    final waiting = fromVisitor, space = _space;
    if (waiting == null) return;

    await _change(
      space,
      (document) => document.change(
        entries: waiting.entries,
        tasks: waiting.tasks,
        venues: waiting.venues,
      ),
    );
    await _queue(() async {
      // A damaged copy may hold what could not be brought along.
      await _setAsideDamagedVisitor();
      await _erase(visitor, damaged: false);
      _visitorDocument = null;
      _notify();
    });
  }

  Future<void> _setAsideDamagedVisitor() async {
    final source = preferences.getString(_key(visitor));
    if (source != null && !_isWhole(source)) await _setAside(visitor, source);
  }

  /// "Not now". They stay with the visitor, and in [fromVisitor].
  Future<void> leaveVisitorItems() async {
    final waiting = fromVisitor;
    if (waiting == null) return;

    await preferences.setString(_leftKey, _left(waiting));
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    portal.removeListener(_sessionChanged);
    super.dispose();
  }
}
