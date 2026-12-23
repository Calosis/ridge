import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../api/portal/student_portal.dart';
import '../freshness.dart';
import '../portal/student_models.dart';
import 'exam_changes.dart';
import 'exam_details.dart';
import 'exam_entry.dart';
import 'exam_timetable.dart';

const examStudentUrl = 'https://examtimetable.uct.ac.za/StudentTimeTable.aspx';
const examListUrl =
    'https://examtimetable.uct.ac.za/StudentTimeTable_List.aspx';

bool isExamListAddress(Uri uri) =>
    isExamAddress(uri) &&
    uri.path.toLowerCase() == '/studenttimetable_list.aspx';

/// One of the two pages that may see the student's exam cookies: UCT's page in
/// front of the list, and the list.
bool isExamAddress(Uri uri) =>
    uri.scheme == 'https' &&
    uri.host == 'examtimetable.uct.ac.za' &&
    uri.port == 443 &&
    uri.userInfo.isEmpty &&
    const {
      '/studenttimetable.aspx',
      '/studenttimetable_list.aspx',
    }.contains(uri.path.toLowerCase());

/// Whether what is saved could send somebody to the wrong place by now.
bool examTimetableIsStale(DateTime? updated, DateTime now) =>
    updated != null && isOld(updated, now, ExamSync.goodFor);

/// Ridge gets no further without the student.
class ExamInteractionRequired implements Exception {
  const ExamInteractionRequired({this.signIn = false});

  /// Their sign-in ended. Otherwise UCT wants something confirmed, or Ridge
  /// cannot tell.
  final bool signIn;
}

/// UCT asks for a declaration that this student has not made yet, or not in
/// these words.
class ExamAgreementRequired extends ExamInteractionRequired {
  const ExamAgreementRequired(this.agreement);

  final ExamAgreement agreement;
}

/// A session that can answer UCT's question for a student who agreed.
abstract interface class ExamAgreeing {
  /// The sentence they agreed to, or null.
  Future<String?> Function()? agreed;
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
    this._now = DateTime.now,
  }) : _generation = portal.generation {
    portal.addListener(_sessionChanged);
  }

  /// How long saved exams can be shown without a word about their age.
  static const goodFor = GoodFor.plans;

  /// Who is asked, as in the middle of a sentence.
  static const who = 'UCT’s exam site';

  final StudentPortal portal;
  final ExamSession Function() createSession;
  final Duration requestTimeout;
  final Duration refreshInterval;
  final DateTime Function() _now;
  ExamSession? session;
  bool loading = false;
  bool needsInteraction = false;

  /// With [needsInteraction]: the student has to sign in again.
  bool needsSignIn = false;

  /// With [needsInteraction]: UCT asks for a declaration, and the student has
  /// to say whether they make it. See [agree].
  ExamAgreement? agreement;

  /// The exams that UCT's last answer was about.
  ExamPeriod? period;

  /// Whether that answer named none for this student.
  bool none = false;

  /// Whether a timetable that the student may not have yet is due about now.
  /// Then Ridge looks again from time to time while it is open.
  bool Function()? expecting;

  /// UCT's list was empty, while exams that are still ahead are saved here.
  /// They are kept: only the student can find out which of the two is right.
  bool unlisted = false;
  bool interactive = false;
  bool _disposed = false;
  bool _foreground = true;
  bool _started = false;

  /// Why the last attempt brought nothing, in plain words. Only for a student
  /// who asked, or who has no exams here.
  String? error;

  /// The same, for `showRidgeTrouble`.
  Object? trouble;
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

    final opened = value && !_foreground;
    _foreground = value;
    if (!value) {
      _timer?.cancel();
      _timer = null;
    } else {
      _refreshWhenDue(opened: opened);
    }
  }

  /// For most of the year there is nothing to keep up to date.
  bool get _examsAhead => upcomingExams(portal.examEvents, _now()).isNotEmpty;

  /// Whether it is worth looking again while Ridge stays open.
  bool get _watching => _examsAhead || (expecting?.call() ?? false);

  /// The last week before an exam is when a venue may still move.
  static const _near = Duration(days: 7);
  static const _calmInterval = Duration(minutes: 30);

  Duration get _interval {
    final next = upcomingExams(portal.examEvents, _now()).firstOrNull;
    return next != null && next.start!.difference(_now()) <= _near
        ? refreshInterval
        : _calmInterval;
  }

  /// What moved since the student last had their exams, for those still ahead.
  List<ExamChange> changesOf(StudentEvent exam) {
    final key = ExamChange.keyOf(exam);
    return [
      for (final change in portal.examChanges.map(ExamChange.fromJson).nonNulls)
        if (change.exam == key) change,
    ];
  }

  void _refreshWhenDue({bool opened = false}) {
    // Without exams Ridge looks once each time it is opened, which is how a new
    // timetable gets here in the quiet months.
    final waiting = _watching
        ? needsInteraction
        : _nextRefresh != null && !opened;
    if (!_started ||
        !_foreground ||
        loading ||
        interactive ||
        waiting ||
        !portal.authenticated) {
      return;
    }

    final remaining = _nextRefresh?.difference(_now()) ?? Duration.zero;
    if (remaining > Duration.zero) {
      _armTimer(remaining);
    } else {
      refresh();
    }
  }

  void _armTimer(Duration delay) {
    _timer?.cancel();
    if (!_started ||
        !_foreground ||
        needsInteraction ||
        interactive ||
        !_watching) {
      return;
    }

    _timer = Timer(delay, () {
      _timer = null;
      if (!_disposed && _foreground && !needsInteraction) refresh();
    });
  }

  void _scheduleNext() {
    // Opening Ridge again after five minutes is reason enough to look.
    _nextRefresh = _now().add(refreshInterval);
    _armTimer(_interval);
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
    _settled();
    unlisted = none = false;
    period = null;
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
    _settled();
    ExamSession? reader;
    try {
      reader = createSession();
      if (reader case final ExamAgreeing agreeing) {
        agreeing.agreed = () async {
          await portal.examsRestored;
          return _valid(request, generation) ? portal.examAgreement : null;
        };
      }
      session = reader;
      final pending = reader.readTimetable().timeout(requestTimeout);
      notifyListeners();
      final source = await pending;
      final exams = parseExamTimetable(source);
      // What was saved has to be known before an empty list may replace it.
      if (exams.isEmpty) await portal.examsRestored;
      if (!_valid(request, generation)) return;
      _accept(exams, examPeriodOf(source));
    } on ExamInteractionRequired catch (required) {
      if (_valid(request, generation)) {
        needsInteraction = true;
        needsSignIn = required.signIn;
        if (required case ExamAgreementRequired(:final agreement)) {
          this.agreement = agreement;
        }
      }
    } catch (reason) {
      if (_valid(request, generation)) {
        trouble = reason is FormatException ? Trouble.changed : reason;
        error = troubleWords(trouble!, who: who);
      }
    } finally {
      reader?.close();
      if (_valid(request, generation)) {
        session = null;
        loading = false;
        _scheduleNext();
        notifyListeners();
      }
    }
  }

  void _accept(List<StudentEvent> exams, ExamPeriod? period) {
    this.period = period;
    none = exams.isEmpty;
    unlisted = exams.isEmpty && _examsAhead;
    if (unlisted) return;

    final before = portal.examEvents;
    final known = [...portal.examChanges.map(ExamChange.fromJson).nonNulls];
    final fresh = examChanges(before, exams, _now());
    // Past exams are the student's record, and UCT's list only looks ahead.
    final next = exams.isEmpty ? before : exams;
    portal.updateExams(
      next,
      changes: [
        for (final change in mergeExamChanges(known, fresh, next, _now()))
          change.toJson(),
      ],
    );
  }

  void _settled() {
    needsInteraction = needsSignIn = false;
    agreement = null;
    error = trouble = null;
  }

  /// The student makes the declaration that UCT asks for. Ridge repeats it from
  /// now on, for as long as UCT's words stay the same.
  Future<void> agree() async {
    final asked = agreement;
    if (_disposed || asked == null || !portal.authenticated) return;

    portal.agreeToExamRules(asked.sentence);
    _settled();
    notifyListeners();
    await refresh();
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

    _accept(parseExamTimetable(source), examPeriodOf(source));
    _settled();
    _scheduleNext();
    notifyListeners();
    return true;
  }

  void endInteraction() {
    if (_disposed) return;

    interactive = false;
    // Returning from the official page must not start another login/import loop.
    if (!needsInteraction && _nextRefresh != null) {
      final remaining = _nextRefresh!.difference(_now());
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
