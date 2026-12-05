import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../api/portal/student_portal.dart';
import 'exam_timetable.dart';

const examStudentUrl = 'https://examtimetable.uct.ac.za/StudentTimeTable.aspx';
const examListUrl =
    'https://examtimetable.uct.ac.za/StudentTimeTable_List.aspx';

bool isExamListAddress(Uri uri) =>
    uri.scheme == 'https' &&
    uri.host == 'examtimetable.uct.ac.za' &&
    uri.port == 443 &&
    uri.userInfo.isEmpty &&
    uri.path.toLowerCase() == '/studenttimetable_list.aspx';

bool examTimetableIsStale(DateTime? updated, DateTime now) =>
    updated != null && now.difference(updated) > const Duration(days: 2);

const staleExamTimetableWarning =
    'Your exam timetable has not been updated in over 2 days. Check the official UCT timetable for the latest dates, times and venues.';

class ExamInteractionRequired implements Exception {
  const ExamInteractionRequired();
}

abstract class ExamSession {
  Future<String> readTimetable();

  void close();
}

/// Foreground sync shares Microsoft cookies, while retaining each service's session.
class ExamSync extends ChangeNotifier {
  ExamSync(
    this.portal,
    this.createSession, {
    this.requestTimeout = const Duration(seconds: 30),
    this.refreshInterval = const Duration(minutes: 5),
  }) : _generation = portal.generation {
    portal.addListener(_sessionChanged);
  }

  final StudentPortal portal;
  final ExamSession Function() createSession;
  final Duration requestTimeout;
  final Duration refreshInterval;
  ExamSession? session;
  bool loading = false;
  bool needsInteraction = false;
  bool interactive = false;
  bool _disposed = false;
  bool _foreground = true;
  bool _started = false;
  String? error;
  int _generation;
  int _request = 0;
  Timer? _timer;
  DateTime? _nextRefresh;

  void start() {
    if (_disposed) return;

    _started = true;
    _refreshWhenDue();
  }

  void setForeground(bool value) {
    if (_disposed) return;

    _foreground = value;
    if (!value) {
      _timer?.cancel();
      _timer = null;
    } else {
      _refreshWhenDue();
    }
  }

  void _refreshWhenDue() {
    if (!_started ||
        !_foreground ||
        loading ||
        interactive ||
        needsInteraction ||
        !portal.authenticated) {
      return;
    }

    final remaining = _nextRefresh?.difference(DateTime.now()) ?? Duration.zero;
    if (remaining > Duration.zero) {
      _armTimer(remaining);
    } else {
      refresh();
    }
  }

  void _armTimer(Duration delay) {
    _timer?.cancel();
    if (!_started || !_foreground || needsInteraction || interactive) return;

    _timer = Timer(delay, () {
      _timer = null;
      if (!_disposed && _foreground && !needsInteraction) refresh();
    });
  }

  void _scheduleNext() {
    _nextRefresh = DateTime.now().add(refreshInterval);
    _armTimer(refreshInterval);
  }

  void _sessionChanged() {
    if (_generation == portal.generation) return;

    _generation = portal.generation;
    _request++;
    _timer?.cancel();
    _timer = null;
    _nextRefresh = null;
    session?.close();
    session = null;
    loading = false;
    needsInteraction = false;
    error = null;
    interactive = false;
    notifyListeners();
    _refreshWhenDue();
  }

  bool _valid(int request, int generation) =>
      !_disposed &&
      request == _request &&
      generation == portal.generation &&
      portal.authenticated;

  Future<void> refresh() async {
    if (_disposed ||
        loading ||
        interactive ||
        !_foreground ||
        !portal.authenticated) {
      return;
    }

    final request = ++_request, generation = portal.generation;
    _timer?.cancel();
    _timer = null;
    loading = true;
    error = null;
    needsInteraction = false;
    ExamSession? reader;
    try {
      reader = createSession();
      session = reader;
      final pending = reader.readTimetable().timeout(requestTimeout);
      notifyListeners();
      final source = await pending;
      if (!_valid(request, generation)) return;
      portal.updateExams(parseExamTimetable(source));
    } on ExamInteractionRequired {
      if (_valid(request, generation)) needsInteraction = true;
    } on TimeoutException {
      if (_valid(request, generation)) {
        error = 'UCT’s exam site took too long to respond. Retry, or open the official timetable.';
      }
    } catch (_) {
      if (_valid(request, generation)) {
        error = 'Exams could not sync. Your last timetable is kept; retry or open the official timetable.';
      }
    } finally {
      reader?.close();
      if (_valid(request, generation)) {
        session = null;
        loading = false;
        if (!needsInteraction) _scheduleNext();
        notifyListeners();
      }
    }
  }

  void beginInteraction() {
    if (_disposed) return;

    _request++;
    _timer?.cancel();
    _timer = null;
    session?.close();
    session = null;
    loading = false;
    interactive = true;
    notifyListeners();
  }

  bool importPage(String source, int generation) {
    if (_disposed || !portal.authenticated || generation != portal.generation) {
      return false;
    }

    portal.updateExams(parseExamTimetable(source));
    needsInteraction = false;
    error = null;
    _scheduleNext();
    notifyListeners();
    return true;
  }

  void endInteraction() {
    if (_disposed) return;

    interactive = false;
    // Returning from the official page must not start another login/import loop.
    if (!needsInteraction && _nextRefresh != null) {
      final remaining = _nextRefresh!.difference(DateTime.now());
      _armTimer(remaining > Duration.zero ? remaining : Duration.zero);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    _timer?.cancel();
    session?.close();
    portal.removeListener(_sessionChanged);
    super.dispose();
  }
}
