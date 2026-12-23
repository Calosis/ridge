import 'package:flutter/foundation.dart';

import '../../api/portal/student_portal.dart';
import '../freshness.dart';
import '../portal/student_models.dart';
import 'schedule_calendar.dart';
import 'student_timetable.dart';

/// The student's classes for this week and the next, for every page that needs
/// to know what comes next.
/// Until UCT answers, [events] are those that [classes] kept from last time.
class CampusBriefing extends ChangeNotifier {
  /// Pass the store's own [classes], so that there is one copy of them.
  CampusBriefing(
    this.portal, {
    StudentTimetable? classes,
    this._now = DateTime.now,
  }) : classes = classes ?? StudentTimetable(portal),
       _ownsClasses = classes == null,
       _generation = portal.generation,
       _state = portal.session {
    portal.addListener(_session);
    this.classes.addListener(_savedChanged);
    _showSaved();
  }

  final StudentPortal portal;
  final StudentTimetable classes;
  final bool _ownsClasses;
  final DateTime Function() _now;
  List<StudentEvent> events = [];

  /// When UCT answered with these [events], in UTC. Null while there are none.
  /// A failed refresh leaves this and the two below as they were.
  DateTime? eventsAt;

  /// The instant up to which [events] reach.
  DateTime? eventsUntil;

  /// Whether some calendars are missing from [events].
  bool eventsPartial = false;
  List<String> calendars = [];

  /// Those of them that did not load.
  Set<String> missing = const {};
  bool loading = false;

  /// What a page has to say about [events], in plain words. Null while they are
  /// good enough to rely on, whatever became of the last attempt.
  String? error;

  /// Why the last attempt brought nothing, for a student who asked for it with
  /// their own hands. A page says nothing about it by itself.
  Object? trouble;

  /// When UCT last answered since Ridge started.
  DateTime? updatedAt;
  int _failures = 0;
  DateTime? _triedAt;
  bool _disposed = false;
  int _generation;
  StudentSession _state;
  int _request = 0;

  /// Whether [events] come from the phone.
  bool _saved = false;

  /// The age of [events] while they are the saved ones, and null once UCT has
  /// answered since Ridge started. Say it next to them when
  /// `StudentPortal.offline` or [error] tells that no newer ones are coming.
  DateTime? get savedAt => _saved ? eventsAt : null;

  /// Whether [events] is all that UCT has for the campus date [day]. If not, a
  /// day without classes in it is not known to be free.
  bool covers(DateTime day) {
    if (_saved) return classes.week(day)?.complete ?? false;

    final until = eventsUntil;
    if (until == null || eventsPartial) return false;
    final last = uctTime(until);
    final date = DateTime.utc(day.year, day.month, day.day);
    return date.isBefore(last) &&
        !date.isBefore(last.subtract(const Duration(days: 14)));
  }

  void _savedChanged() {
    if (_disposed) return;
    if (eventsAt != null && !_saved) {
      // What was loaded is at least as new, but for the student's own venues.
      final placed = classes.placed(events);
      if (identical(placed, events)) return;
      events = placed;
      notifyListeners();
      return;
    }

    final before = events;
    _showSaved();
    if (!identical(before, events)) notifyListeners();
  }

  void _showSaved() {
    final weeks = classes.weeksFrom(uctTime(_now()));
    if (weeks.isEmpty) {
      if (_saved) _clearEvents();
      return;
    }
    _saved = true;
    events = [for (final week in weeks) ...week.events];
    calendars = {for (final week in weeks) ...week.calendars}.toList();
    eventsAt = weeks
        .map((week) => week.savedAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    eventsUntil = weeks.last.monday
        .add(const Duration(days: 7))
        .subtract(const Duration(hours: 2));
    eventsPartial = weeks.any((week) => !week.complete);
  }

  void _clearEvents() {
    _saved = false;
    events = [];
    calendars = [];
    eventsAt = null;
    eventsUntil = null;
    eventsPartial = false;
    missing = const {};
  }

  void _session() {
    if (_generation == portal.generation) {
      if (_state == portal.session) return;

      // Without a confirmed session there is nothing to load, only to show or
      // to hide.
      _state = portal.session;
      if (!portal.authenticated) {
        _showSaved();
        notifyListeners();
      }
      return;
    }

    _generation = portal.generation;
    _state = portal.session;
    _request++;
    _clearEvents();
    error = null;
    trouble = null;
    _failures = 0;
    _triedAt = null;
    updatedAt = null;
    loading = false;
    _showSaved();
    notifyListeners();
    if (portal.authenticated) refresh();
  }

  Future<void> refresh() async {
    if (_disposed || loading) return;
    if (!portal.authenticated) {
      try {
        await portal.restore();
      } catch (_) {
        /* Visitor content remains available. */
      }
    }
    if (_disposed || loading || !portal.authenticated) return;

    final request = ++_request;
    loading = true;
    error = null;
    notifyListeners();
    _triedAt = _now();
    final monday = ScheduleCalendar.weekOf(uctTime(_now()));
    try {
      final feed = await classes.fetch(monday, weeks: 2);
      if (request != _request) return;
      _saved = false;
      events = classes.placed(feed.events);
      calendars = feed.calendars;
      missing = StudentTimetable.missingFrom(feed);
      eventsAt = updatedAt = _now().toUtc();
      eventsUntil = monday
          .add(const Duration(days: 14))
          .subtract(const Duration(hours: 2));
      eventsPartial = feed.errors.isNotEmpty;
      error = gapWords(feed);
      trouble = null;
      _failures = 0;
    } catch (reason) {
      if (request != _request) return;
      trouble = reason;
      _failures++;
      final at = eventsAt;
      error = at == null
          ? troubleWords(reason)
          : isOld(at, _now(), StudentTimetable.goodFor)
          ? oldWords(uctTime(at), uctTime(_now()))
          : null;
    } finally {
      if (request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  static const _pauses = [
    Duration(minutes: 1),
    Duration(minutes: 3),
    Duration(minutes: 10),
  ];

  /// How long before UCT is asked again on a page that stays open.
  static const freshFor = Duration(minutes: 30);

  /// Asks again when it is time: after a failure, later every time, and when
  /// what is here has aged. Safe to call every minute with Ridge in the
  /// foreground.
  Future<void> keepUp() async {
    final tried = _triedAt;
    if (!portal.authenticated || loading || tried == null) return;

    final pause = _failures == 0
        ? freshFor
        : _pauses[(_failures - 1).clamp(0, _pauses.length - 1)];
    if (_now().difference(tried) >= pause) await refresh();
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    portal.removeListener(_session);
    classes.removeListener(_savedChanged);
    if (_ownsClasses) classes.dispose();
    super.dispose();
  }
}
