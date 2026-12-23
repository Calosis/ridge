import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/course_tools_api.dart';
import '../../api/amathuba/learning_api.dart';
import '../freshness.dart';
import '../portal/student_models.dart' show uctTime;

/// Each section keeps its own freshness and error state. A failed update feed
/// must not take away the student's courses or previously loaded deadlines.
class AmathubaOverviewSection<T> {
  AmathubaOverviewSection([this.goodFor = GoodFor.days]);

  /// How long [value] may stand on a page without its age.
  final Duration goodFor;
  T? value;
  Future<T>? pending;

  /// What a page has to say about [value], in plain words. Null while it is
  /// good enough to rely on, whatever became of the last attempt.
  String? error;

  /// Why the last attempt brought nothing, for a student who asked for it.
  Object? trouble;
  DateTime? synced;
  bool loading = false;

  void clear() {
    value = null;
    pending = null;
    error = null;
    trouble = null;
    synced = null;
    loading = false;
  }
}

List<AmathubaCourse> overviewCourses(List<AmathubaCourse> courses, int year) {
  final sorted = [...courses]
    ..sort((a, b) {
      for (final comparison in [
        (b.year == year ? 1 : 0).compareTo(a.year == year ? 1 : 0),
        (b.pinned ? 1 : 0).compareTo(a.pinned ? 1 : 0),
        (b.active ? 1 : 0).compareTo(a.active ? 1 : 0),
        (b.year ?? 0).compareTo(a.year ?? 0),
      ]) {
        if (comparison != 0) return comparison;
      }
      return a.name.compareTo(b.name);
    });
  return sorted;
}

typedef AmathubaReleasedMark = ({
  AmathubaUpdate update,
  AmathubaOverviewSection<AmathubaGrade> grade,
});

class AmathubaOverviewController extends ChangeNotifier {
  AmathubaOverviewController(
    this.client, {
    DateTime Function()? now,
    bool deferDetails = false,
  }) : now = now ?? DateTime.now,
       _deferredDetails = deferDetails ? [] : null;

  static const refreshInterval = Duration(minutes: 5);

  final AmathubaClient client;
  final DateTime Function() now;
  final courses = AmathubaOverviewSection<List<AmathubaCourse>>();
  final work = AmathubaOverviewSection<List<AmathubaActivity>>(GoodFor.today);
  final updates = AmathubaOverviewSection<List<AmathubaUpdate>>();
  final forums = AmathubaOverviewSection<List<AmathubaDiscussion>>();
  final groups = AmathubaOverviewSection<AmathubaGroupList>();
  List<AmathubaReleasedMark> releasedMarks = const [];
  bool releasedMarksLoading = false;
  String? focusedCourseId;
  bool refreshing = false;
  bool _disposed = false;
  List<VoidCallback>? _deferredDetails;

  // Courses, deadlines and recent activity are the overview's main feeds.
  static const _refreshSteps = 3;

  int _completedRefreshSteps = 0;
  int _generation = 0;
  DateTime? _workAsOf;
  int? _workSession;
  Future<List<AmathubaActivity>>? _fullWork;

  int get refreshPercent => _completedRefreshSteps * 100 ~/ _refreshSteps;

  List<AmathubaCourse> get orderedCourses =>
      overviewCourses(courses.value ?? [], now().year);

  List<AmathubaCourse> get currentCourses {
    final all = orderedCourses;
    final current = all.where((c) => c.year == now().year).toList();
    if (current.isNotEmpty) return current;

    final active = all.where((c) => c.active).toList();
    return active.isNotEmpty ? active : all;
  }

  AmathubaCourse? get focusedCourse {
    for (final course in courses.value ?? <AmathubaCourse>[]) {
      if (course.id == focusedCourseId) return course;
    }
    return null;
  }

  DateTime? get lastSynced {
    final dates = [
      courses.synced,
      work.synced,
      updates.synced,
    ].whereType<DateTime>().toList();
    return dates.isEmpty ? null : dates.reduce((a, b) => a.isBefore(b) ? a : b);
  }

  bool get needsRefresh {
    final synced = lastSynced;
    return synced == null || now().difference(synced) >= refreshInterval;
  }

  void showDetails() {
    final deferred = _deferredDetails;
    _deferredDetails = null;
    if (deferred == null) return;
    for (final start in deferred) {
      start();
    }
  }

  void _scheduleDetails(VoidCallback start) {
    final deferred = _deferredDetails;
    if (deferred == null) {
      start();
    } else {
      deferred.add(start);
    }
  }

  List<AmathubaActivity>? get workPreview =>
      client.connected && _workSession == client.sessionRevision
      ? work.value
      : null;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  bool _valid(int generation, int session) =>
      !_disposed &&
      generation == _generation &&
      session == client.sessionRevision &&
      client.connected;

  Future<void> _load<T>(
    AmathubaOverviewSection<T> section,
    Future<T> Function() fetch,
    bool Function() valid,
  ) async {
    section.loading = true;
    section.error = null;
    section.trouble = null;
    final pending = section.pending = Future.sync(fetch);
    _emit();
    try {
      final result = await pending;
      if (valid()) {
        section.value = result;
        section.synced = now();
      }
    } catch (e) {
      if (valid()) {
        section.trouble = e;
        final at = section.value == null ? null : section.synced;
        section.error = at == null
            ? troubleWords(e, who: 'Amathuba')
            : isOld(at, now(), section.goodFor)
            ? oldWords(uctTime(at), uctTime(now()))
            : null;
      }
    } finally {
      if (valid()) {
        section.pending = null;
        section.loading = false;
        _emit();
      }
    }
  }

  Future<void> refresh() async {
    if (refreshing || !client.connected || _disposed) return;

    final generation = ++_generation, session = client.sessionRevision;
    bool valid() => _valid(generation, session);
    final asOf = _workAsOf = now();
    _workSession = session;
    _fullWork = null;
    _completedRefreshSteps = 0;
    _deferredDetails?.clear();
    refreshing = true;
    releasedMarksLoading = true;
    for (final mark in releasedMarks) {
      mark.grade.pending = null;
      mark.grade.loading = false;
    }
    _emit();
    _scheduleDetails(() => unawaited(client.prefetchVersions()));
    await Future.wait([
      _refreshCourses(valid, generation),
      _trackRefreshStep(
        _load(work, () => client.activitySnapshot(asOf), valid),
        valid,
      ),
      _refreshUpdates(valid, generation),
    ]);
    if (valid()) {
      refreshing = false;
      _emit();
    } else if (!_disposed && generation == _generation) {
      clear();
    }
  }

  void _clearIfDisconnected(int generation) {
    if (!_disposed && generation == _generation && !client.connected) clear();
  }

  Future<void> _trackRefreshStep(
    Future<void> pending,
    bool Function() valid,
  ) async {
    await pending;
    if (valid()) {
      _completedRefreshSteps++;
      _emit();
    }
  }

  Future<List<AmathubaActivity>> fullWork() async {
    final asOf = _workAsOf;
    if (asOf != null &&
        client.connected &&
        _workSession == client.sessionRevision) {
      final age = now().difference(asOf);
      Future<List<AmathubaActivity>>? snapshot = work.pending;
      final recent = !age.isNegative && age < refreshInterval;
      if (recent && _fullWork != null) return _fullWork!;
      if (snapshot == null &&
          work.trouble == null &&
          work.value != null &&
          recent) {
        snapshot = Future.value(work.value!);
      }
      if (snapshot != null) {
        final pending = _fullWork = client.activities(
          now: asOf,
          snapshot: snapshot,
        );
        try {
          return await pending;
        } catch (_) {
          if (identical(_fullWork, pending)) _fullWork = null;
          rethrow;
        }
      }
    }
    return client.activities(now: now());
  }

  Future<void> _refreshCourses(bool Function() valid, int generation) async {
    final fetch = _trackRefreshStep(
      _load(courses, client.courses, valid),
      valid,
    );
    _scheduleDetails(() {
      if (valid()) unawaited(_loadCoursePreviews(fetch, valid, generation));
    });
    await fetch;
  }

  Future<void> _loadCoursePreviews(
    Future<void> coursesReady,
    bool Function() valid,
    int generation,
  ) async {
    await coursesReady;
    if (valid()) await _refreshCoursePreviews(valid);
    _clearIfDisconnected(generation);
  }

  Future<void> _refreshCoursePreviews(bool Function() valid) async {
    if (focusedCourse?.orgUnitId == null) {
      focusedCourseId = orderedCourses
          .where((c) => c.orgUnitId != null)
          .firstOrNull
          ?.id;
      forums.clear();
      groups.clear();
      _emit();
    }
    final id = focusedCourse?.orgUnitId;
    if (id == null) return;

    await Future.wait([
      _load(forums, () => client.discussionForums(id), valid),
      _load(
        groups,
        () => client.courseGroups(id, includeCategories: false),
        valid,
      ),
    ]);
  }

  Future<void> _refreshUpdates(bool Function() valid, int generation) async {
    String? cursor;
    await _trackRefreshStep(
      _load(updates, () async {
        final page = await client.updates();
        cursor = page.next;
        return [...page.items]..sort(
          (a, b) =>
              (b.date ?? DateTime(1970)).compareTo(a.date ?? DateTime(1970)),
        );
      }, valid),
      valid,
    );
    if (!valid()) return;
    _scheduleDetails(() {
      if (valid()) unawaited(_loadReleasedMarks(cursor, valid, generation));
    });
  }

  Future<void> _loadReleasedMarks(
    String? cursor,
    bool Function() valid,
    int generation,
  ) async {
    try {
      await _refreshReleasedMarks(cursor, valid);
    } finally {
      if (valid()) {
        releasedMarksLoading = false;
        _emit();
      } else {
        _clearIfDisconnected(generation);
      }
    }
  }

  Future<void> _refreshReleasedMarks(
    String? cursor,
    bool Function() valid,
  ) async {
    if (updates.trouble != null) return;

    final releases = <String, AmathubaReleasedMark>{};
    final pendingGrades = <Future<void>>[];
    final visitedCursors = <String>{};
    final existing = {
      for (final mark in releasedMarks) mark.update.gradeId: mark.grade,
    };
    final showAsDiscovered = existing.isEmpty;
    var pageItems = updates.value ?? const <AmathubaUpdate>[];

    while (valid()) {
      for (final update in pageItems) {
        // Brightspace uses both release and update alerts for published marks.
        final gradeId = update.gradeId;
        if (gradeId == null || releases.containsKey(gradeId)) continue;
        final mark = releases[gradeId] = (
          update: update,
          grade: existing[gradeId] ?? AmathubaOverviewSection<AmathubaGrade>(),
        );
        if (showAsDiscovered) releasedMarks = releases.values.toList();
        pendingGrades.add(
          _load(mark.grade, () => client.grade(gradeId), valid),
        );
        if (releases.length == 3) break;
      }
      if (releases.length == 3 ||
          cursor == null ||
          !visitedCursors.add(cursor)) {
        break;
      }
      try {
        final page = await client.updates(cursor: cursor);
        pageItems = [...page.items]
          ..sort(
            (a, b) =>
                (b.date ?? DateTime(1970)).compareTo(a.date ?? DateTime(1970)),
          );
        cursor = page.next;
      } catch (_) {
        break;
      }
    }
    if (!valid()) return;

    releasedMarks = releases.values.toList();
    _emit();
    await Future.wait(pendingGrades);
  }

  void clear() {
    _generation++;
    _deferredDetails?.clear();
    courses.clear();
    work.clear();
    updates.clear();
    forums.clear();
    groups.clear();
    releasedMarks = const [];
    releasedMarksLoading = false;
    _workAsOf = null;
    _workSession = null;
    _fullWork = null;
    focusedCourseId = null;
    _completedRefreshSteps = 0;
    refreshing = false;
    _emit();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
