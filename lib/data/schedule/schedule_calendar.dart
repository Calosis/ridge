import 'package:flutter/foundation.dart';

import '../../api/portal/student_portal.dart';
import '../../api/transport/reading.dart';
import '../freshness.dart';
import '../portal/student_models.dart';
import 'student_timetable.dart';

/// Session-only week cache, independent of Today's current fortnight.
class ScheduleCalendar extends ChangeNotifier {
  ScheduleCalendar(this.portal, {this.classes})
    : _generation = portal.generation,
      _authenticated = portal.authenticated {
    portal.addListener(_sessionChanged);
    Connection.instance.addListener(_connection);
    classes?.addListener(_venues);
  }

  final StudentPortal portal;

  /// Keeps what is loaded here for the next start.
  final StudentTimetable? classes;
  final _cache = <DateTime, ({CalendarFeed feed, DateTime at})>{};
  final _pending = <DateTime, Future<CalendarFeed>>{};
  CalendarFeed? feed;
  DateTime? week;
  bool loading = false;
  bool _disposed = false;

  /// What a page has to say about [week], in plain words. Null while what is
  /// here, or saved from before, is good enough to rely on.
  String? error;

  /// Why the last attempt brought nothing, for a student who asked for it.
  Object? trouble;
  int _request = 0;
  int _generation;
  bool _authenticated;

  static DateTime weekOf(DateTime date) => DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).subtract(Duration(days: date.weekday - 1));

  void _sessionChanged() {
    if (_generation == portal.generation &&
        _authenticated == portal.authenticated) {
      return;
    }

    _generation = portal.generation;
    _authenticated = portal.authenticated;
    _request++;
    _cache.clear();
    _pending.clear();
    feed = null;
    error = null;
    trouble = null;
    loading = false;
    notifyListeners();
    if (_authenticated && week != null) showWeek(week!);
  }

  /// The student wrote down where a class is, or took that back.
  void _venues() {
    final before = feed;
    if (before == null) return;

    feed = _placed(before);
    if (!identical(feed, before)) notifyListeners();
  }

  CalendarFeed? _placed(CalendarFeed? feed) =>
      feed == null ? null : classes?.placedFeed(feed) ?? feed;

  /// The connection is back, and this week still waits for its answer.
  void _connection() {
    if (!Connection.instance.lost && trouble != null && week != null) {
      showWeek(week!);
    }
  }

  Future<void> showWeek(DateTime date, {bool force = false}) async {
    if (_disposed) return;

    final target = weekOf(date);
    if (week == target && loading && !force) return;

    final request = ++_request, generation = portal.generation;
    week = target;
    final cached = _cache[target];
    feed = _placed(cached?.feed);
    error = null;
    trouble = null;
    loading = false;
    if (!portal.authenticated) {
      notifyListeners();
      return;
    }
    if (!force &&
        cached != null &&
        DateTime.now().difference(cached.at) < const Duration(minutes: 5)) {
      notifyListeners();
      return;
    }

    loading = true;
    notifyListeners();
    try {
      final result = await _weekFeed(target, generation);
      if (_disposed ||
          request != _request ||
          generation != portal.generation ||
          !portal.authenticated) {
        return;
      }
      feed = _placed(result);
      error = gapWords(result);
    } catch (reason) {
      if (!_disposed &&
          request == _request &&
          generation == portal.generation) {
        trouble = reason;
        final at = cached?.at.toUtc() ?? classes?.week(target)?.savedAt;
        final now = DateTime.now().toUtc();
        error = at == null
            ? troubleWords(reason)
            : isOld(at, now, StudentTimetable.goodFor)
            ? oldWords(uctTime(at), uctTime(now))
            : null;
      }
    } finally {
      if (!_disposed && request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<CalendarFeed> _weekFeed(DateTime target, int generation) {
    final existing = _pending[target];
    if (existing != null) return existing;

    late final Future<CalendarFeed> pending;
    pending =
        Future.sync(() {
              if (classes case final classes?) return classes.fetch(target);

              // Date labels represent SAST; the service expects actual UTC
              // instants.
              final start = target.subtract(const Duration(hours: 2));
              return portal.timetable(
                start,
                start.add(const Duration(days: 7)),
              );
            })
            .then((result) {
              if (!_disposed &&
                  identical(_pending[target], pending) &&
                  generation == portal.generation &&
                  portal.authenticated &&
                  result.errors.isEmpty) {
                _cache.remove(target);
                _cache[target] = (feed: result, at: DateTime.now());
                if (_cache.length > 12) _cache.remove(_cache.keys.first);
              }
              return result;
            })
            .whenComplete(() {
              if (identical(_pending[target], pending)) _pending.remove(target);
            });
    return _pending[target] = pending;
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    _cache.clear();
    _pending.clear();
    feed = null;
    portal.removeListener(_sessionChanged);
    Connection.instance.removeListener(_connection);
    classes?.removeListener(_venues);
    super.dispose();
  }
}
