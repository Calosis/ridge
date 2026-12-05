import 'package:flutter/foundation.dart';

import '../../api/portal/student_portal.dart';
import '../portal/student_models.dart';

/// Session-only week cache, independent of Today's current fortnight.
class ScheduleCalendar extends ChangeNotifier {
  ScheduleCalendar(this.portal)
    : _generation = portal.generation,
      _authenticated = portal.authenticated {
    portal.addListener(_sessionChanged);
  }

  final StudentPortal portal;
  final _cache = <DateTime, ({CalendarFeed feed, DateTime at})>{};
  final _pending = <DateTime, Future<CalendarFeed>>{};
  CalendarFeed? feed;
  DateTime? week;
  bool loading = false;
  bool _disposed = false;
  String? error;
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
    loading = false;
    notifyListeners();
    if (_authenticated && week != null) showWeek(week!);
  }

  Future<void> showWeek(DateTime date, {bool force = false}) async {
    if (_disposed) return;

    final target = weekOf(date);
    if (week == target && loading && !force) return;

    final request = ++_request, generation = portal.generation;
    week = target;
    final cached = _cache[target];
    feed = cached?.feed;
    error = null;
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
      feed = result;
      error = result.errors.isEmpty ? null : result.errors.join(' ');
    } catch (_) {
      if (!_disposed &&
          request == _request &&
          generation == portal.generation) {
        error = 'This week couldn’t load. Check your connection and retry.';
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

    // Date labels represent SAST; the service expects actual UTC instants.
    final start = target.subtract(const Duration(hours: 2));
    late final Future<CalendarFeed> pending;
    pending =
        Future.sync(
              () => portal.timetable(start, start.add(const Duration(days: 7))),
            )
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
    super.dispose();
  }
}
