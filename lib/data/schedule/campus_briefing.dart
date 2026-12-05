import 'package:flutter/foundation.dart';

import '../../api/portal/student_portal.dart';
import '../portal/student_models.dart';

/// Shared personal briefing; never persists student data or invents live feeds.
class CampusBriefing extends ChangeNotifier {
  CampusBriefing(this.portal) : _generation = portal.generation {
    portal.addListener(_session);
  }

  final StudentPortal portal;
  List<StudentEvent> events = [];
  List<String> calendars = [];
  List<CampusAlert> alerts = [];
  bool loading = false;
  String? error;
  DateTime? updatedAt;
  bool _disposed = false;
  int _generation;
  int _request = 0;

  void _session() {
    if (_generation == portal.generation) return;

    _generation = portal.generation;
    _request++;
    events = [];
    calendars = [];
    alerts = [];
    error = null;
    updatedAt = null;
    loading = false;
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
    final now = DateTime.now();
    final local = uctTime(now);
    final start = DateTime.utc(
      local.year,
      local.month,
      local.day,
    ).subtract(Duration(days: local.weekday - 1, hours: 2));
    final errors = <String>[];
    Future<void> loadTimetable() async {
      try {
        final feed = await portal.timetable(
          start,
          start.add(const Duration(days: 14)),
        );
        if (request != _request) return;
        events = feed.events;
        calendars = feed.calendars;
        if (feed.errors.isNotEmpty) errors.add(feed.errors.join(' '));
      } catch (_) {
        if (request == _request) {
          errors.add(
            'Your day couldn’t sync. Check your connection and pull down to retry.',
          );
        }
      }
      if (request == _request) notifyListeners();
    }

    Future<void> loadAlerts() async {
      try {
        final latestAlerts = await portal.alerts();
        if (request != _request) return;
        alerts = latestAlerts;
      } catch (_) {
        if (request == _request) {
          errors.add('Your notices didn’t sync. Pull down to try again.');
        }
      }
      if (request == _request) notifyListeners();
    }

    try {
      await Future.wait([loadTimetable(), loadAlerts()]);
      if (request != _request) return;
      error = errors.isEmpty ? null : errors.join(' ');
      updatedAt = DateTime.now();
    } finally {
      if (request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    portal.removeListener(_session);
    super.dispose();
  }
}
