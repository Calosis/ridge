import 'package:flutter/foundation.dart';

import '../../app/campus_store.dart';
import '../../data/freshness.dart';
import '../../data/personal/free_time.dart';
import '../../data/personal/personal_calendar.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/schedule_calendar.dart';
import '../../data/schedule/student_timetable.dart';

/// What a page has of UCT's events on a campus date, saved exams included.
/// Null when that day has not loaded there, or not all of it.
typedef UctEvents = List<StudentEvent>? Function(DateTime day);

/// How much of UCT's timetable was looked at.
enum ClashSight {
  /// All of it, or there is no account to look at.
  whole,

  /// All of it, but some only as it was a while ago.
  saved,

  /// The first week of a repeat, but not all of its later ones.
  begun,
  loading,
  failed,

  /// The UCT session has expired.
  expired,

  /// UCT has not answered since Ridge started, and what was saved does not
  /// cover every day.
  offline,
}

/// Finds out what else is on, asking UCT only for a week that the page the
/// student came from has not loaded.
class ClashCheck extends ChangeNotifier {
  ClashCheck(this.store, {this.known});

  final CampusStore store;
  final UctEvents? known;
  ScheduleCalendar? _calendar;
  bool _resting = true;

  /// What takes up the time on [days], which are in order. With
  /// [ClashSight.saved], `savedAt` is when the oldest part was asked for.
  ({List<BusyTime> busy, ClashSight sight, DateTime? savedAt}) look(
    List<DateTime> days,
  ) {
    final portal = store.studentPortal;
    final events = <StudentEvent>{};
    var missing = false, firstLoaded = true;
    DateTime? savedAt;
    // A visitor has no classes to miss.
    if (!store.personal.isVisitor) {
      for (final (index, day) in days.indexed) {
        final loaded = portal.authenticated
            ? known?.call(day) ?? _own(day)
            : null;
        if (loaded == null && index == 0) firstLoaded = false;
        final saved = store.classes.week(day);
        // Without a saved week, with what did load.
        events.addAll(loaded ?? saved?.events ?? _part(day));
        if (loaded == null && !(saved?.complete ?? false)) {
          missing = true;
        } else if (saved != null &&
            // A page may show what was saved while UCT is being asked.
            _isOld(saved) &&
            (savedAt == null || saved.savedAt.isBefore(savedAt))) {
          savedAt = saved.savedAt;
        }
      }
    }
    final personal = days.isEmpty
        ? const <PersonalOccurrence>[]
        : store.personal.between(
            campusInstant(days.first),
            // A night shift reaches into the day after.
            campusInstant(days.last.add(const Duration(days: 2))),
          );
    final asks = !firstLoaded && portal.authenticated;
    if (asks) _load(days.first);
    return (
      busy: busyTimes(
        events: events,
        exams: portal.examEvents,
        personal: personal,
      ),
      sight: asks
          ? _failed(days.first)
                ? ClashSight.failed
                : ClashSight.loading
          : !missing
          ? savedAt == null
                ? ClashSight.whole
                : ClashSight.saved
          : portal.authenticated
          ? ClashSight.begun
          : store.personal.lapsed
          ? ClashSight.expired
          : ClashSight.offline,
      savedAt: savedAt,
    );
  }

  /// Old enough that the classes may have moved.
  static bool _isOld(SavedWeek week) =>
      isOld(week.savedAt, DateTime.now(), GoodFor.plans);

  bool _shows(DateTime day) => _calendar?.week == ScheduleCalendar.weekOf(day);

  bool _failed(DateTime day) => _shows(day) && _calendar?.error != null;

  /// Null also when one of UCT's calendars failed.
  List<StudentEvent>? _own(DateTime day) =>
      _shows(day) && _calendar?.error == null ? _calendar?.feed?.events : null;

  List<StudentEvent> _part(DateTime day) =>
      _shows(day) ? _calendar?.feed?.events ?? const [] : const [];

  void _load(DateTime day) {
    final week = ScheduleCalendar.weekOf(day);
    if (_calendar?.week == week) return;

    // Not while the widget that asked is being built.
    Future.microtask(() {
      if (_resting || _calendar?.week == week) return;
      (_calendar ??= ScheduleCalendar(
        store.studentPortal,
        classes: store.classes,
      )..addListener(notifyListeners)).showWeek(week);
    });
  }

  void retry() {
    final calendar = _calendar, week = calendar?.week;
    if (calendar != null && week != null) calendar.showWeek(week, force: true);
  }

  /// Lets go of UCT's calendar while the sheet is closed.
  void rest() {
    if (_resting) return;

    _resting = true;
    store.classes.removeListener(notifyListeners);
    _calendar?.dispose();
    _calendar = null;
  }

  /// Looks again when the sheet opens. What was saved may still be read from
  /// the phone then.
  void wake() {
    if (!_resting) return;

    _resting = false;
    store.classes.addListener(notifyListeners);
  }

  @override
  void dispose() {
    rest();
    super.dispose();
  }
}
