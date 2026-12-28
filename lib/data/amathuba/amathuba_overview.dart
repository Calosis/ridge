import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/course_tools_api.dart';
import '../../api/amathuba/learning_api.dart';
import '../../api/transport/request_log.dart';
import '../freshness.dart';
import '../portal/student_models.dart' show uctTime;
import 'request_room.dart';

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
    this.lastCourses,
    this.lastWork,
  }) : now = now ?? DateTime.now,
       _deferredDetails = deferDetails ? [] : null {
    client.coursePages.addListener(_pageRead);
  }

  static const refreshInterval = Duration(minutes: 5);

  final AmathubaClient client;
  final DateTime Function() now;

  /// The courses this student had the last time, if this phone knows them. They
  /// stand in for [courses] until those have loaded, and until then
  /// [AmathubaOverviewSection.synced] stays null.
  final List<AmathubaCourse>? Function()? lastCourses;

  /// The deadlines this phone still knows, and when Amathuba said so. They
  /// stand in for [work] in the same way, with the date they are from.
  final RememberedWork? Function()? lastWork;

  /// What is asked for here and on the marks page goes through it.
  final room = RequestRoom();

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

  /// The feeds that are in. The course list can have many pages, the others are
  /// one request each.
  bool _coursesDone = false;
  bool _updatesDone = false;
  bool _workDone = false;
  int _percent = 0;

  /// What came with [work] about the week after it. Null when Amathuba left it
  /// out.
  List<AmathubaActivity>? workLater;

  /// [work] is what was remembered, and Amathuba has not answered since.
  bool workIsRemembered = false;

  /// Everything else is in, and the deadlines have been waited for alone for a
  /// moment. After a long pause Amathuba takes 10 seconds and more for them.
  bool get workIsLate => _workIsLate;
  bool _workIsLate = false;
  Timer? _patience;
  static const patience = Duration(seconds: 1);

  /// Done when the deadlines are in as well, or are not coming.
  Future<void> get workSettled => _workSettled;
  Future<void> _workSettled = Future.value();
  int _generation = 0;
  DateTime? _workAsOf;
  int? _workSession;
  Future<List<AmathubaActivity>>? _fullWork;

  /// Of the answers the refresh waits for, how many are in. A course list that
  /// turns out longer than the last time counts slower, and never backwards.
  int get refreshPercent => _percent;

  void _count() {
    final expected = client.coursePages.expected;
    // Nothing waits for the deadlines alone. See [refresh].
    final waits = _workDone || !_coursesDone || !_updatesDone;
    final done =
        (_coursesDone ? expected : client.coursePages.read) +
        (_updatesDone ? 1 : 0) +
        (_workDone ? 1 : 0);
    _percent = math.max(
      _percent,
      done * 100 ~/ (expected + 1 + (waits ? 1 : 0)),
    );
  }

  void _pageRead() {
    if (_disposed || !refreshing || !courses.loading) return;
    _count();
    _emit();
  }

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
      // What is only remembered says itself how old it is.
      if (!workIsRemembered) work.synced,
      updates.synced,
    ].whereType<DateTime>().toList();
    return dates.isEmpty ? null : dates.reduce((a, b) => a.isBefore(b) ? a : b);
  }

  bool get needsRefresh {
    final read = [
      courses.synced,
      // On its way, which can take longer than all the rest.
      if (!work.loading && !workIsRemembered) work.synced,
      updates.synced,
    ].whereType<DateTime>();
    return read.isEmpty || read.any(_isDue);
  }

  bool _isDue(DateTime readAt) => now().difference(readAt) >= refreshInterval;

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

  /// Only what Amathuba has said since Ridge started, for whoever needs to know
  /// what is due.
  List<AmathubaActivity>? get workPreview =>
      client.connected &&
          !workIsRemembered &&
          _workSession == client.sessionRevision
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

  /// [readAt] when that is not the moment the answer comes. [arrived] is told
  /// about a good one before anybody else.
  Future<void> _load<T>(
    AmathubaOverviewSection<T> section,
    Future<T> Function() fetch,
    bool Function() valid, {
    DateTime? readAt,
    VoidCallback? arrived,
  }) async {
    section.loading = true;
    section.error = null;
    section.trouble = null;
    final pending = section.pending = Future.sync(fetch);
    _emit();
    try {
      final result = await pending;
      if (valid()) {
        section.value = result;
        section.synced = readAt ?? now();
        arrived?.call();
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

  /// A detail of the page, which takes the room its main feeds leave.
  Future<void> _loadDetail<T>(
    AmathubaOverviewSection<T> section,
    Future<T> Function() fetch,
    bool Function() valid,
  ) => _load(
    section,
    () => room.later(() {
      if (!valid()) throw const AmathubaException.of(Trouble.superseded);
      return fetch();
    }),
    valid,
  );

  /// Reads the deadlines before the rest is needed, because they are what takes
  /// longest after a pause. Whoever asks for them next gets the same answer.
  Future<void> warmUp() async {
    if (refreshing || work.loading || _disposed || !client.connected) return;
    if (work.synced case final at? when !workIsRemembered && !_isDue(at)) {
      return;
    }

    final generation = _generation, session = client.sessionRevision;
    await _loadWork(() => _valid(generation, session), asked: false);
    _clearIfDisconnected(generation);
  }

  void _recallWork() {
    if (work.value != null) return;
    if (lastWork?.call()?.stillTrue(now()) case final last?) {
      work.value = last.items;
      work.synced = last.readAt;
      workIsRemembered = true;
    }
  }

  /// [lastWork] has another answer: one that came after the first refresh
  /// began, or none any more, because somebody else is using this phone.
  void recallWork() {
    if (_disposed) return;
    if (workIsRemembered && lastWork?.call() == null) {
      workIsRemembered = false;
      work.value = null;
      work.synced = null;
    } else if (work.loading && work.value == null) {
      _recallWork();
    } else {
      return;
    }
    _emit();
  }

  Future<void> _loadWork(bool Function() valid, {required bool asked}) {
    final snapshot = client.workSnapshot(
      now(),
      recent: asked ? Duration.zero : refreshInterval,
    );
    final clock = Stopwatch()..start();
    _workAsOf = snapshot.asOf;
    _workSession = client.sessionRevision;
    _fullWork = null;
    _workDone = _workIsLate = false;
    _patience?.cancel();
    _recallWork();
    List<AmathubaActivity>? later;
    return _workSettled =
        _load(
          work,
          () => room.first(() async {
            final items = await snapshot.items;
            later = await snapshot.later;
            return items;
          }),
          valid,
          readAt: snapshot.asOf,
          arrived: () {
            workIsRemembered = false;
            workLater = later;
          },
        ).then((_) {
          if (!valid()) return;
          logAnswer(
            'overview',
            'deadlines after ${clock.elapsedMilliseconds}ms',
          );
          _workDone = true;
          _workIsLate = false;
          _patience?.cancel();
          _count();
          _emit();
        });
  }

  /// Reads everything again, and is done when the courses and the updates are
  /// here. The deadlines can take much longer, so they come when they come:
  /// see [workIsLate] and [workSettled].
  ///
  /// When nobody [asked], what the notices have just read is new enough.
  Future<void> refresh({bool asked = true}) async {
    if (refreshing || !client.connected || _disposed) return;

    logAnswer('overview', 'refreshing');
    final clock = Stopwatch()..start();
    final generation = ++_generation, session = client.sessionRevision;
    bool valid() => _valid(generation, session);
    _coursesDone = _updatesDone = false;
    _percent = 0;
    _deferredDetails?.clear();
    courses.value ??= lastCourses?.call();
    refreshing = true;
    releasedMarksLoading = true;
    for (final mark in releasedMarks) {
      mark.grade.pending = null;
      mark.grade.loading = false;
    }
    // First, because it takes longest.
    final deadlines = _loadWork(valid, asked: asked);
    _emit();
    _scheduleDetails(() => unawaited(client.prefetchVersions()));
    await Future.wait([
      _refreshCourses(valid, generation),
      _refreshUpdates(valid, generation, asked: asked),
    ]);
    if (valid()) {
      refreshing = false;
      logAnswer('overview', 'ready after ${clock.elapsedMilliseconds}ms');
      if (work.loading) {
        _patience = Timer(patience, () {
          if (!valid() || !work.loading) return;
          _workIsLate = true;
          _emit();
        });
      }
      _emit();
    } else if (!_disposed && generation == _generation) {
      clear();
    }
    unawaited(deadlines.then((_) => _clearIfDisconnected(generation)));
  }

  void _clearIfDisconnected(int generation) {
    if (!_disposed && generation == _generation && !client.connected) clear();
  }

  /// One of the feeds the page waits for.
  Future<void> _feed(
    Future<void> pending,
    bool Function() valid,
    VoidCallback done,
  ) async {
    await pending;
    if (!valid()) return;
    done();
    _count();
    _emit();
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
          !workIsRemembered &&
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
    final fetch = _feed(
      _load(
        courses,
        () => room.first(
          client.courses,
          // Two pages at a time, once it is known where they are.
          requests: math.min(2, client.coursePages.expected),
        ),
        valid,
      ),
      valid,
      () => _coursesDone = true,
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

    // As long as something is new somewhere, the page says that instead.
    final unread = currentCourses.any((c) => (c.discussionUpdates ?? 0) > 0);
    await Future.wait([
      if (!unread)
        _loadDetail(forums, () => client.discussionForums(id), valid),
      _loadDetail(groups, () => client.courseGroups(id, brief: true), valid),
    ]);
  }

  static List<AmathubaUpdate> _newestFirst(List<AmathubaUpdate> updates) =>
      [...updates]..sort(
        (a, b) =>
            (b.date ?? DateTime(1970)).compareTo(a.date ?? DateTime(1970)),
      );

  Future<void> _refreshUpdates(
    bool Function() valid,
    int generation, {
    required bool asked,
  }) async {
    String? cursor;
    await _feed(
      _load(updates, () async {
        final page = await room.first(
          () => client.updates(preferCached: !asked),
        );
        cursor = page.next;
        return _newestFirst(page.items);
      }, valid),
      valid,
      () => _updatesDone = true,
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

  /// The updates that were looked through for [releasedMarks]. They come newest
  /// first, so whoever meets one of them again knows what is behind it.
  Set<String> _lookedThrough = const {};

  Future<void> _refreshReleasedMarks(
    String? cursor,
    bool Function() valid,
  ) async {
    if (updates.trouble != null) return;

    final releases = <String, AmathubaReleasedMark>{};
    final pendingGrades = <Future<void>>[];
    final visitedCursors = <String>{};
    // The updates that were met this time, with their mark if they have one.
    final looked = <String, String?>{};
    final before = releasedMarks;
    final existing = {
      for (final mark in before) mark.update.gradeId: mark.grade,
    };
    final showAsDiscovered = existing.isEmpty;
    var pageItems = updates.value ?? const <AmathubaUpdate>[];
    var complete = true;

    void look(Iterable<AmathubaUpdate> updates) {
      for (final update in updates) {
        if (releases.length == 3) return;
        // Brightspace uses both release and update alerts for published marks.
        final gradeId = looked[update.id] = update.gradeId;
        if (gradeId == null || releases.containsKey(gradeId)) continue;
        final mark = releases[gradeId] = (
          update: update,
          grade: existing[gradeId] ?? AmathubaOverviewSection<AmathubaGrade>(),
        );
        if (showAsDiscovered) releasedMarks = releases.values.toList();
        pendingGrades.add(
          _loadDetail(mark.grade, () => client.grade(gradeId), valid),
        );
      }
    }

    while (valid()) {
      look(pageItems);
      if (releases.length == 3) break;
      if (pageItems.any((update) => _lookedThrough.contains(update.id)) &&
          !_withdrawn(before, looked, pageItems)) {
        for (final id in _lookedThrough) {
          looked.putIfAbsent(id, () => null);
        }
        look([for (final mark in before) mark.update]);
        break;
      }
      final next = cursor;
      if (next == null || !visitedCursors.add(next)) break;
      try {
        final page = await room.later(() => client.updates(cursor: next));
        pageItems = _newestFirst(page.items);
        cursor = page.next;
      } catch (_) {
        complete = false;
        break;
      }
    }
    if (!valid()) return;

    releasedMarks = releases.values.toList();
    _lookedThrough = complete ? looked.keys.toSet() : const {};
    _emit();
    await Future.wait(pendingGrades);
    if (valid() &&
        releasedMarks.any(
          (mark) => switch (mark.grade.trouble) {
            AmathubaException(trouble: Trouble.gone) => true,
            _ => false,
          },
        )) {
      _lookedThrough = const {};
    }
  }

  /// Whether one of the marks from [before] should have been met by now, among
  /// the updates down to the end of [page], and was not.
  static bool _withdrawn(
    List<AmathubaReleasedMark> before,
    Map<String, String?> looked,
    List<AmathubaUpdate> page,
  ) {
    final reached = page.lastOrNull?.date;
    return reached != null &&
        before.any(
          (mark) => looked.containsKey(mark.update.id)
              ? looked[mark.update.id] != mark.update.gradeId
              : mark.update.date?.isAfter(reached) ?? false,
        );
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
    workLater = null;
    _fullWork = null;
    focusedCourseId = null;
    _lookedThrough = const {};
    _coursesDone = _updatesDone = _workDone = _workIsLate = false;
    _patience?.cancel();
    workIsRemembered = false;
    _percent = 0;
    refreshing = false;
    _emit();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _patience?.cancel();
    client.coursePages.removeListener(_pageRead);
    super.dispose();
  }
}
