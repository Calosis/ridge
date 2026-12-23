import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../campus_info/campus_sources.dart';
import '../live/live.dart';
import '../personal/personal_calendar.dart';
import '../portal/student_models.dart' show uctTime;
import 'exam_alerts.dart';
import 'exam_changes.dart';
import 'exam_details.dart';
import 'exam_outlook.dart';
import 'exam_release.dart';
import 'exam_sync.dart';

/// Waits for the next exam timetable, so that the student does not have to.
///
/// It reads UCT's public notice when exams are not far away, makes [ExamSync]
/// look more often once a timetable is due, and says once when it is here.
class ExamWatch extends ChangeNotifier {
  ExamWatch({
    required this.sync,
    required this.live,
    required this.preferences,
    required this.personal,
    ExamAlerts? alerts,
    this._now = DateTime.now,
  }) : alerts = alerts ?? DeviceExamAlerts() {
    sync.expecting = _isExpecting;
    sync.addListener(_changed);
    sync.portal.addListener(_changed);
    personal.addListener(_changed);
    _pages = live.examChanges..addListener(_changed);
  }

  final ExamSync sync;
  final LiveData live;
  final SharedPreferences preferences;

  /// Knows whose phone this is at the moment, without naming anybody.
  final PersonalCalendar personal;
  final ExamAlerts alerts;
  late final Listenable _pages;

  final DateTime Function() _now;

  static const _remindKey = 'exams.remind';
  static const _waitingKey = 'exams.waiting';
  static const _toldKey = 'exams.told';
  static const _rulesKey = 'exams.rules.notBefore';

  /// UCT publishes its first provisional timetable up to four months ahead.
  static const _noticeAhead = Duration(days: 120);

  /// Five in the afternoon, when a timetable that is due on a day has had that
  /// day to come out.
  static const _reminderHour = 17;

  bool _foreground = false;
  bool _disposed = false;
  bool _queued = false;
  Future<void> _work = Future.value();
  ({DateTime at, String title})? _planned;
  bool _plannedOnce = false;
  ExamDuty? _assigned;
  bool _assignedOnce = false;

  String _space() => personal.space;

  DateTime get _campus => uctTime(_now().toUtc());

  ExamOutlook get _outlook => live.examOutlook(_campus);

  bool get _hasExams =>
      upcomingExams(sync.portal.examEvents, _now().toUtc()).isNotEmpty;

  /// Whether the student wants to be reminded when the next one is due.
  bool get reminding => preferences.getString(_remindKey) == _space();

  /// False when the phone does not let Ridge send notifications.
  Future<bool> setReminding(bool value) async {
    final space = _space();
    if (value) {
      if (!await alerts.allow()) return false;
      // Somebody else by now.
      if (_disposed || _space() != space) return false;
      await preferences.setString(_remindKey, space);
    } else {
      await preferences.remove(_remindKey);
    }
    _changed();
    return true;
  }

  void setForeground(bool value) {
    if (_disposed || value == _foreground) return;

    _foreground = value;
    if (value) unawaited(_read());
  }

  /// Reads what the Exams page shows. [today] is campus time. Never throws.
  Future<void> openSeasons(DateTime today) async {
    await live.openExamSeasons(today, mayAsk: _mayAskForRules);
    if (_disposed) return;

    final problem = switch (live.examWeeks.value) {
      LiveCopy(:final problem) => problem,
      LiveMissing(:final problem) => problem,
      LiveWaiting() => null,
    };
    // Reading them well keeps them for a month. Rules in which Ridge finds
    // nothing are just as big, and would come down at every visit.
    final wait = switch (problem) {
      LiveProblem.changed => examWeeksSource.freshFor,
      LiveProblem.down => const Duration(days: 1),
      _ => null,
    };
    if (wait != null && !_rulesWait) {
      await preferences.setString(
        _rulesKey,
        _now().toUtc().add(wait).toIso8601String(),
      );
    }
  }

  bool get _rulesWait {
    final until = DateTime.tryParse(preferences.getString(_rulesKey) ?? '');
    return until != null && _now().isBefore(until);
  }

  /// Half a megabyte is not for a connection that the student pays for.
  Future<bool> _mayAskForRules() async =>
      !_rulesWait && !await alerts.metered();

  /// The public pages, from the phone first. The notice is asked for at most
  /// every few hours, and only when exams are not far away.
  Future<void> _read() async {
    await Future.wait([
      live.openAcademicYear(),
      live.examNotice.restore(),
      live.examWeeks.restore(),
    ]);
    if (_disposed || !_foreground) return;

    final today = _campus;
    final near = _outlook.seasons.any(
      (season) =>
          season.expectedOn(today) ||
          season.first != null &&
              season.first!.difference(today) <= _noticeAhead,
    );
    if (near) await live.examNotice.open();
    _changed();
  }

  bool _isExpecting() {
    final season = _outlook.expectedOn(_campus);
    if (season == null) return false;

    // UCT has it out and has nothing for this student.
    final answered =
        sync.none &&
        sync.period?.cycle == season.cycle &&
        sync.period?.year == season.year;
    return !(answered && season.isOut);
  }

  /// Several things change together, so this looks at them once.
  void _changed() {
    if (_disposed || _queued) return;

    _queued = true;
    scheduleMicrotask(() {
      _queued = false;
      if (_disposed) return;
      notifyListeners();
      _work = _work.then((_) => _settle());
    });
  }

  Future<void> _settle() async {
    if (_disposed) return;
    await _announce();
    if (_disposed) return;
    await _planReminder();
    if (_disposed) return;
    await _assign();
  }

  Future<void> _announce() async {
    final space = _space(), portal = sync.portal;
    if (!portal.authenticated || portal.examsUpdated == null) return;

    final waiting = preferences.getString(_waitingKey) == space;
    if (!_hasExams) {
      // Only somebody who had none before can get a timetable that is news.
      if (!waiting) await preferences.setString(_waitingKey, space);
      return;
    }
    final next = upcomingExams(portal.examEvents, _now().toUtc()).first;
    final fresh = _fresh();
    if (waiting) await preferences.remove(_waitingKey);
    if (fresh.isNotEmpty) await _remember(fresh);
    if (!waiting && fresh.isEmpty) return;

    final background = await alerts.background();
    // Only for a student who asked to hear of it, and who is still here.
    if (_disposed || _space() != space || !reminding && !background.on) return;

    if (waiting) {
      final season = _outlook.seasonOf(uctTime(next.start!));
      if (season != null && season.key == background.told) return;
      return alerts.tell(
        'Your exam timetable is out',
        'Open Ridge to see your dates, venues and seats.',
      );
    }
    final exams = {for (final change in fresh) change.exam};
    return alerts.tell(
      exams.length == 1
          ? 'Your ${exams.first} exam has changed'
          : '${exams.length} of your exams have changed',
      '${changedParts(fresh)} changed. Open Ridge to see it.',
    );
  }

  /// What UCT moved since the student was last told.
  List<ExamChange> _fresh() {
    final told = DateTime.tryParse(preferences.getString(_toldKey) ?? '');
    return [
      for (final change
          in sync.portal.examChanges.map(ExamChange.fromJson).nonNulls)
        if (told == null || change.noticed.isAfter(told)) change,
    ];
  }

  Future<void> _remember(List<ExamChange> fresh) => preferences.setString(
    _toldKey,
    fresh
        .map((change) => change.noticed)
        .reduce((a, b) => a.isAfter(b) ? a : b)
        .toUtc()
        .toIso8601String(),
  );

  Future<void> _planReminder() async {
    final due = _reminder();
    if (_plannedOnce && due == _planned) return;

    _plannedOnce = true;
    _planned = due;
    if (due == null) {
      await alerts.forget();
    } else {
      await alerts.remind(
        due.at,
        due.title,
        'Open Ridge to see whether yours is there.',
      );
    }
  }

  /// When a reminder would come, for the switch to say. An instant. Null when
  /// no day is known, or when the student has their exams.
  DateTime? get remindsAt => _hasExams ? null : _nextDue()?.at;

  ({DateTime at, String title})? _reminder() =>
      reminding && !_hasExams ? _nextDue() : null;

  ({DateTime at, String title})? _nextDue() {
    for (final season in _outlook.semesters) {
      final due = season.due;
      if (due == null || season.isOut) continue;

      final at = _instant(due.last).add(const Duration(hours: _reminderHour));
      if (!at.isAfter(_now().toUtc())) continue;
      return (
        at: at,
        title: season.finalOn != null
            ? 'UCT’s exam timetable is due today'
            : 'UCT’s exam timetable is usually out by now',
      );
    }
    return null;
  }

  Future<void> _assign() async {
    // A cold start has read nothing yet, which is no reason to call off what
    // is assigned. Signing out is.
    if (sync.portal.authenticated && live.academicYear == null) return;

    final duty = _duty();
    if (_assignedOnce && duty == _assigned) return;

    _assignedOnce = true;
    _assigned = duty;
    await alerts.assign(duty);
  }

  /// The next timetable that UCT has not published. Whoever has theirs waits
  /// for nothing.
  ExamDuty? _duty() {
    if (!sync.portal.authenticated || _hasExams) return null;

    for (final season in _outlook.semesters) {
      final due = season.due;
      if (due == null || season.stage != null || season.hasBegunBy(_campus)) {
        continue;
      }
      return ExamDuty(
        season: season.key,
        cycle: season.cycle,
        year: season.year,
        from: _instant(season.watchFrom(_campus)!),
        until: _instant(season.first ?? season.end),
      );
    }
    return null;
  }

  /// Midnight at UCT on a campus date.
  static DateTime _instant(DateTime day) => DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).subtract(const Duration(hours: 2));

  @override
  void dispose() {
    _disposed = true;
    sync.expecting = null;
    sync.removeListener(_changed);
    sync.portal.removeListener(_changed);
    personal.removeListener(_changed);
    _pages.removeListener(_changed);
    super.dispose();
  }
}
