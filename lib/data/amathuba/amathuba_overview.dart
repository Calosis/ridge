import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/course_tools_api.dart';
import '../../api/amathuba/learning_api.dart';

/// Each section keeps its own freshness and error state. A failed update feed
/// must not take away the student's courses or previously loaded deadlines.
class AmathubaOverviewSection<T> {
  T? value;
  Future<T>? pending;
  String? error;
  DateTime? synced;
  bool loading = false;

  void clear() {
    value = null;
    pending = null;
    error = null;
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
  final work = AmathubaOverviewSection<List<AmathubaActivity>>();
  final updates = AmathubaOverviewSection<List<AmathubaUpdate>>();
  final forums = AmathubaOverviewSection<List<AmathubaDiscussion>>();
  final groups = AmathubaOverviewSection<AmathubaGroupList>();
  List<AmathubaReleasedMark> releasedMarks = const [];
  bool releasedMarksLoading = false;
  String? focusedCourseId;
  ({int? year, bool pinnedOnly}) courseFocusFilters = (
    year: null,
    pinnedOnly: false,
  );

  static const _focusCourseKey = 'amathuba.focusCourse.v1';

  AmathubaCourseFilterStore? _focusFilterStore;
  bool refreshing = false;
  bool _disposed = false;
  List<VoidCallback>? _deferredDetails;

  // Courses, deadlines and recent activity are the overview's main feeds.
  static const _refreshSteps = 3;

  int _completedRefreshSteps = 0;
  int _generation = 0;
  int _focusGeneration = 0;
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
        section.error = e is AmathubaException
            ? e.message
            : 'Couldn’t refresh this section. Please try again.';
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
          work.error == null &&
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
    final focus = _focusGeneration;
    final fetch = _trackRefreshStep(
      _load(courses, client.courses, valid),
      valid,
    );
    _scheduleDetails(() {
      if (valid()) {
        unawaited(_loadCoursePreviews(fetch, valid, generation, focus));
      }
    });
    await fetch;
  }

  Future<void> _loadCoursePreviews(
    Future<void> coursesReady,
    bool Function() valid,
    int generation,
    int focus,
  ) async {
    if (_focusFilterStore == null) {
      try {
        final preferences = await SharedPreferences.getInstance();
        if (!valid()) return;
        final store = _focusFilterStore = AmathubaCourseFilterStore(
          preferences,
          preferenceKey: 'amathuba.focusCourseFilters.v1',
        );
        courseFocusFilters = store.read();
      } catch (_) {
        // Keep the in-memory filters if device preferences are unavailable.
      }
    }
    await coursesReady;
    if (valid()) await _refreshCoursePreviews(focus);
    _clearIfDisconnected(generation);
  }

  Future<void> _refreshCoursePreviews(int focus) async {
    if (focusedCourse?.orgUnitId == null) {
      final choices = orderedCourses.where((c) => c.orgUnitId != null);
      final savedId = _focusFilterStore?.preferences.get(_focusCourseKey);
      focusedCourseId =
          choices.where((c) => c.id == savedId).firstOrNull?.id ??
          choices.firstOrNull?.id;
      forums.clear();
      groups.clear();
      _emit();
    } else if (focus != _focusGeneration) {
      return;
    }
    await refreshFocus();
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
    if (updates.error != null) return;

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

  Future<void> setCourseFocusFilters({
    int? year,
    required bool pinnedOnly,
  }) async {
    courseFocusFilters = (year: year, pinnedOnly: pinnedOnly);
    _emit();
    try {
      await _focusFilterStore?.save(year: year, pinnedOnly: pinnedOnly);
    } catch (_) {
      // The current filters remain available in memory.
    }
  }

  Future<void> _saveFocusedCourse(String id) async {
    try {
      await _focusFilterStore?.preferences.setString(_focusCourseKey, id);
    } catch (_) {
      // The current selection remains available in memory.
    }
  }

  Future<void> selectCourse(String id) async {
    if (_disposed ||
        !client.connected ||
        !(courses.value?.any((c) => c.id == id && c.orgUnitId != null) ??
            false)) {
      return;
    }

    unawaited(_saveFocusedCourse(id));
    if (id == focusedCourseId) return;

    focusedCourseId = id;
    forums.clear();
    groups.clear();
    _emit();
    await refreshFocus();
  }

  Future<void> refreshFocus() async {
    final course = focusedCourse;
    final id = course?.orgUnitId;
    if (id == null || !client.connected || _disposed) return;

    final focus = ++_focusGeneration,
        generation = _generation,
        session = client.sessionRevision;
    bool valid() =>
        _valid(generation, session) &&
        focus == _focusGeneration &&
        focusedCourseId == course!.id;
    await Future.wait([
      _load(forums, () => client.discussionForums(id), valid),
      _load(
        groups,
        () => client.courseGroups(id, includeCategories: false),
        valid,
      ),
    ]);
  }

  void clear() {
    _generation++;
    _focusGeneration++;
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
    _focusGeneration++;
    super.dispose();
  }
}
