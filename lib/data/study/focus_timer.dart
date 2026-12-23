import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../portal/student_models.dart' show hhmm;
import 'focus_alerts.dart';
import 'focus_log.dart';
import 'focus_session.dart';

export 'focus_log.dart';
export 'focus_session.dart';

/// A session that ran to its end, until the student has seen it.
typedef FocusFinish = ({FocusSession session, Duration studied});

/// Study time that runs out by the clock, whether or not Ridge is open.
///
/// Notifies when a session starts, pauses, changes part or ends, not every
/// second. Screens that show seconds tick for themselves.
class FocusTimer extends ChangeNotifier with WidgetsBindingObserver {
  FocusTimer(
    this.preferences, {
    FocusAlerts? alerts,
    DateTime Function()? clock,
  }) : alerts = alerts ?? DeviceFocusAlerts(),
       _clock = clock ?? DateTime.now {
    WidgetsBinding.instance.addObserver(this);
  }

  final SharedPreferences preferences;
  final FocusAlerts alerts;
  final DateTime Function() _clock;

  static const _alertsKey = 'study.focusAlerts';
  static const _news = Duration(hours: 12);

  String? _scope;
  bool _disposed = false;
  Timer? _next;

  FocusSession? _current;
  FocusSession? get current => _current;

  FocusLog _log = const FocusLog();
  FocusLog get log => _log;

  FocusFinish? _finished;
  FocusFinish? get finished => _finished;

  /// The device refused the notification for the session that is running.
  bool alertsFailed = false;

  DateTime get now => _clock().toUtc();

  /// The student wants a notification at the end. Off until they ask for it.
  bool get wantsAlerts => preferences.getBool(_alertsKey) ?? false;

  static String _key(String scope) => 'study.focus.v1.$scope';

  /// Switches to another account and shows what that one has here.
  void use(String scope) {
    if (_scope == scope) return;
    _next?.cancel();
    if (_current != null) unawaited(alerts.cancel());
    _scope = scope;
    _finished = null;
    alertsFailed = false;
    final (session, log) = _read(scope);
    _current = session;
    _log = log;
    if (!refresh()) _changed();
  }

  (FocusSession?, FocusLog) _read(String scope) {
    try {
      final data = jsonDecode(preferences.getString(_key(scope)) ?? '{}');
      if (data is Map) {
        return (
          FocusSession.fromJson(data['now']),
          FocusLog.fromJson(data['weeks']),
        );
      }
    } on Object {
      // Unreadable history is the same as none.
    }
    return (null, const FocusLog());
  }

  Future<void> start(FocusSession session) async {
    if (!refresh()) _finish(early: true);
    _finished = null;
    _current = session;
    _save();
    _watch();
    _changed();
    await _announce();
  }

  /// Turns the notification at the end on or off. False when the device does
  /// not allow it.
  Future<bool> setAlerts(bool wanted) async {
    if (wanted && !await alerts.allow()) return false;
    if (_disposed) return false;
    await preferences.setBool(_alertsKey, wanted);
    _changed();
    await _announce();
    return !alertsFailed;
  }

  Future<void> pause() => _change((session) => session.pause(now));

  Future<void> resume() => _change((session) => session.resume(now));

  Future<void> skipRest() => _change((session) => session.skipRest(now));

  Future<void> _change(FocusSession Function(FocusSession) change) async {
    if (refresh()) return;
    final session = _current;
    if (session == null) return;
    _current = change(session);
    _save();
    _watch();
    _changed();
    await _announce();
  }

  /// Ends the session now and keeps the study time so far, which it returns.
  Duration stop() {
    if (refresh()) return _finished?.studied ?? Duration.zero;
    final studied = _finish(early: true);
    unawaited(alerts.cancel());
    _changed();
    return studied;
  }

  /// Hides [finished].
  void acknowledge() {
    if (_finished == null) return;
    _finished = null;
    _changed();
  }

  /// Catches up with the clock. True when that ended the session.
  bool refresh() {
    final session = _current;
    if (session == null) return false;
    if (!session.over(now)) {
      _watch();
      return false;
    }
    _finish(early: false);
    // Also clears the notification when Ridge was opened to see it.
    unawaited(alerts.cancel());
    _changed();
    return true;
  }

  Duration _finish({required bool early}) {
    final session = _current;
    if (session == null) return Duration.zero;
    final studied = session.studied(early ? now : session.finishesAt);
    _next?.cancel();
    _current = null;
    // Nobody needs to hear the next morning that yesterday's time is up.
    if (!early && now.difference(session.finishesAt) < _news) {
      _finished = (session: session, studied: studied);
    }
    _log = _log.add(
      startedAt: session.startedAt,
      course: session.course,
      title: session.title,
      studied: studied,
    );
    _save();
    return studied;
  }

  /// Wakes up when the current part ends, to show the next one.
  void _watch() {
    _next?.cancel();
    final session = _current;
    if (session == null || session.paused || _disposed) return;
    _next = Timer(session.left(now) + const Duration(milliseconds: 20), () {
      if (!refresh()) _changed();
    });
  }

  Future<void> _announce() async {
    final session = _current;
    if (session == null || session.paused || !wantsAlerts) {
      alertsFailed = false;
      return alerts.cancel();
    }
    final sent = await alerts.schedule(focusMessages(session, now));
    if (_disposed || !identical(session, _current)) return;
    if (alertsFailed == sent) {
      alertsFailed = !sent;
      _changed();
    }
  }

  void _save() {
    final scope = _scope;
    if (scope == null) return;
    unawaited(
      preferences.setString(
        _key(scope),
        jsonEncode({'now': ?_current?.toJson(), 'weeks': _log.toJson()}),
      ),
    );
  }

  /// Whether an account has study time on this device.
  bool hasFor(String scope) {
    if (scope == _scope) return _current != null || !_log.isEmpty;
    final (session, log) = _read(scope);
    return session != null || !log.isEmpty;
  }

  /// Deletes the session and history of one account. Throws when the device
  /// does not do it.
  Future<void> deleteFor(String scope) async {
    if (scope == _scope) {
      _next?.cancel();
      if (_current != null) await alerts.cancel();
      _current = null;
      _finished = null;
      _log = const FocusLog();
      _changed();
    }
    if (preferences.containsKey(_key(scope)) &&
        !await preferences.remove(_key(scope))) {
      throw StateError('The phone kept the study history');
    }
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !refresh()) _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    _next?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// "25 min", "1 hr", "1 hr 30 min".
String studyTime(Duration time) {
  final minutes = (time.inSeconds / 60).round();
  final hours = minutes ~/ 60, rest = minutes % 60;
  return [
    if (hours > 0) '$hours hr',
    if (rest > 0 || hours == 0) '$rest min',
  ].join(' ');
}

/// One notification for every part that is still to end. They name the course
/// at most: never a mark, never the history.
List<FocusAlert> focusMessages(FocusSession session, DateTime now) {
  final parts = session.parts;
  final course = session.course.isEmpty ? session.title : session.course;
  final what = course.isEmpty ? 'studying' : course;
  return [
    for (final (index, part) in parts.indexed)
      if (session.endOf(part) case final at? when at.isAfter(now))
        if (index == parts.length - 1)
          (
            at: at,
            title: 'Time is up',
            body:
                'You gave ${studyTime(session.focus * session.rounds)} '
                'to $what.',
          )
        else if (part.resting || session.rest == Duration.zero)
          (
            at: at,
            title: part.resting ? 'The break is over' : 'Next round',
            body: '${studyTime(session.focus)} of $what.',
          )
        else
          (
            at: at,
            title: 'Time for a break',
            body: 'Back at ${hhmm(at.add(session.rest))}.',
          ),
  ];
}
