import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/learning_api.dart';
import '../../api/portal/student_portal.dart';
import '../../api/transport/reading.dart';
import '../../core/home_widgets/coursework_feed.dart';
import '../../data/portal/student_models.dart';
import '../../data/shuttles/shuttle_timetable.dart';
import '../amathuba/amathuba_account.dart';
import '../amathuba/updates_seen.dart';
import '../student/alert_watch.dart';
import 'overdue_seen.dart';
import 'ridge_notice.dart';

/// Where a source stands. None of these reads as "nothing new" except [ready].
enum NoticeSourceState {
  /// Nobody is signed in to it on this phone.
  signedOut,

  /// UCT has ended the session.
  ended,
  loading,

  /// Did not answer. What was read before may still be showing.
  silent,
  ready,
}

class _Part {
  bool loading = false;

  /// Why the last attempt brought nothing. Null when it did.
  Object? trouble;
  DateTime? checkedAt;

  bool get failed => trouble != null;

  void clear() {
    loading = false;
    trouble = null;
    checkedAt = null;
  }
}

/// Everything that addresses the student, in one place: the UCT inbox, course
/// announcements and marks, work past its deadline and Jammie timetable dates.
///
/// UCT keeps read state itself. Amathuba does not, so [UpdatesSeen] and
/// [OverdueSeen] do on this phone, for each student apart. Both go on sign-out.
/// What a timetable says is public, and stays.
class NoticesFeed extends ChangeNotifier {
  NoticesFeed({
    required this.portal,
    required this.preferences,
    AmathubaClient? amathuba,
    this._routes = _none,
    this._savedRoutes = _nothing,
    AmathubaAccount? account,
    UpdatesSeen? updatesSeen,
    CourseworkFeed? coursework,
    this.watch = const AlertWatch(),
    DateTime Function()? now,
  }) : amathuba = amathuba ?? AmathubaClient.instance,
       _account = account ?? AmathubaAccount.instance,
       _updatesSeen = updatesSeen ?? UpdatesSeen.instance,
       _overdueSeen = OverdueSeen(account: account),
       _coursework = coursework ?? CourseworkFeed.instance,
       _now = now ?? DateTime.now {
    _restoreTimetables();
    _generation = portal.generation;
    _session = (portal.session, portal.offline);
    portal.addListener(_sessionChanged);
    _updatesSeen.addListener(_changed);
    _overdueSeen.addListener(_changed);
    _coursework.addListener(_changed);
    Connection.instance.addListener(_connection);
    if (portal.authenticated) unawaited(refresh());
  }

  static List<ShuttleRoute> _none() => const [];
  static Set<String> _nothing() => const {};
  static const _jammieKey = 'notices.jammieSeen.v1';

  /// Amathuba is asked again after this long, or when the student pulls.
  static const amathubaInterval = Duration(minutes: 5);

  final StudentPortal portal;
  final AmathubaClient amathuba;
  final SharedPreferences preferences;

  /// The background check. It is told what has been seen here.
  final AlertWatch watch;
  final List<ShuttleRoute> Function() _routes;
  final Set<String> Function() _savedRoutes;
  final AmathubaAccount _account;
  final UpdatesSeen _updatesSeen;
  final OverdueSeen _overdueSeen;

  /// Deadlines, shared with Today, the Amathuba tab and the widgets.
  final CourseworkFeed _coursework;
  final DateTime Function() _now;

  final _uct = _Part();
  final _course = _Part();
  List<CampusAlert> _alerts = const [];
  List<AmathubaUpdate> _updates = const [];

  Map<String, JammieSeen> _jammieSeen = {};
  bool _jammieStarted = false;

  int _generation = 0;
  int _uctRequest = 0;
  int? _amathubaSession;
  late (StudentSession, bool) _session;
  bool _disposed = false;
  List<RidgeNotice>? _all;
  NoticesSummary? _summary;
  Future<void>? _pending;

  /// Newest first.
  List<RidgeNotice> get all => _all ??= List<RidgeNotice>.unmodifiable(
    <RidgeNotice>[
      ...uctNotices(_alerts),
      ...overdueNotices(
        _coursework.items ?? const [],
        now: _now(),
        seen: _overdueSeen.contains,
      ),
      ...amathubaNotices(_updates, isNew: _updatesSeen.isNew),
      ...jammieNotices(
        _routes(),
        now: _now(),
        saved: _savedRoutes(),
        seen: (text) => _jammieSeen[text],
      ),
    ]..sort(compareNotices),
  );

  NoticesSummary get summary => _summary ??= NoticesSummary.of(
    all,
    silent: {
      if (stateOf(NoticeSource.uct) == NoticeSourceState.silent)
        NoticeSource.uct,
      if (_course.failed) NoticeSource.amathuba,
    },
  );

  /// Accepts the id of a [RidgeNotice] or the bare code in a link.
  RidgeNotice? find(String id) =>
      all.where((notice) => notice.id == id || notice.key == id).firstOrNull;

  NoticeSourceState stateOf(NoticeSource source) {
    NoticeSourceState of(_Part part) => part.loading && part.checkedAt == null
        ? NoticeSourceState.loading
        : part.failed
        ? NoticeSourceState.silent
        : part.checkedAt == null
        ? NoticeSourceState.loading
        : NoticeSourceState.ready;
    return switch (source) {
      NoticeSource.uct => switch (portal.session) {
        StudentSession.visitor => NoticeSourceState.signedOut,
        StudentSession.active => of(_uct),
        // Notices are never saved, so there is nothing to show meanwhile.
        StudentSession.unconfirmed =>
          portal.offline ? NoticeSourceState.silent : NoticeSourceState.loading,
        StudentSession.ended => NoticeSourceState.ended,
      },
      NoticeSource.amathuba when !amathuba.connected && !_course.failed =>
        NoticeSourceState.signedOut,
      NoticeSource.amathuba => of(_course),
      NoticeSource.jammie => NoticeSourceState.ready,
    };
  }

  /// When [source] last answered.
  DateTime? checkedAt(NoticeSource source) => switch (source) {
    NoticeSource.uct => _uct.checkedAt,
    NoticeSource.amathuba => _course.checkedAt,
    NoticeSource.jammie => null,
  };

  /// Why [source] is [NoticeSourceState.silent].
  Object? trouble(NoticeSource source) => switch (source) {
    NoticeSource.uct when portal.offline => Trouble.offline,
    NoticeSource.uct => _uct.trouble,
    NoticeSource.amathuba => _course.trouble,
    NoticeSource.jammie => null,
  };

  bool get refreshing => _uct.loading || _course.loading;

  void _changed() {
    _all = null;
    _summary = null;
    if (!_disposed) notifyListeners();
  }

  void _connection() {
    if (Connection.instance.lost) return;
    if (_uct.failed || _course.failed) unawaited(refresh());
  }

  /// Safe to call every minute. Amathuba is asked less often unless [force].
  Future<void> refresh({bool force = false}) {
    if (_disposed) return Future.value();
    final pending = _pending;
    if (pending != null && !force) return pending;
    final next = Future.wait([
      _loadUct(force: force),
      _loadAmathuba(force: force),
      _readTimetables(),
    ]);
    _pending = next;
    return next.whenComplete(() {
      if (identical(_pending, next)) _pending = null;
    });
  }

  Future<void> _loadUct({bool force = false}) async {
    if (!portal.authenticated) {
      // Perhaps there is a connection by now. A session that is confirmed
      // changes the generation, and that starts the next refresh.
      if (force && portal.session == StudentSession.unconfirmed) {
        await portal.restore();
      }
      return;
    }
    final generation = portal.generation, request = ++_uctRequest;
    // An older answer can arrive after a newer one. It still has as unread what
    // was marked in between.
    bool current() =>
        !_disposed &&
        portal.authenticated &&
        generation == portal.generation &&
        request == _uctRequest;
    _uct.loading = true;
    _changed();
    try {
      final alerts = await portal.alerts();
      if (!current()) return;
      _alerts = alerts;
      _uct
        ..trouble = null
        ..checkedAt = _now();
      if (portal.personId case final owner?) {
        unawaited(watch.inboxRead(owner, [for (final a in alerts) a.code]));
      }
    } catch (error) {
      if (current() && troubleOf(error) != Trouble.superseded) {
        _uct.trouble = error;
      }
    } finally {
      if (current()) {
        _uct.loading = false;
        _changed();
      }
    }
  }

  Future<void> _loadAmathuba({required bool force}) async {
    if (!amathuba.connected) {
      try {
        await amathuba.restore();
      } catch (_) {
        // Without secure storage there is no saved connection.
      }
    }
    if (_disposed) return;
    if (!amathuba.connected) {
      if (_amathubaSession != null) {
        _amathubaSession = null;
        _clearAmathuba();
      }
      return;
    }

    final session = amathuba.sessionRevision;
    if (_amathubaSession != session) {
      // The first time round there is nothing of an earlier connection to
      // clear, and the Amathuba tab may already have shared this one's work.
      if (_amathubaSession != null) _clearAmathuba();
      _amathubaSession = session;
    }
    final checked = _course.checkedAt;
    if (_course.loading ||
        (!force &&
            !_course.failed &&
            checked != null &&
            _now().difference(checked) < amathubaInterval)) {
      return;
    }

    bool current() =>
        !_disposed && amathuba.connected && amathuba.sessionRevision == session;
    _course.loading = true;
    _changed();
    // Read state is kept per student, so without this nothing would be new for
    // someone who has not opened the Amathuba tab.
    final known = _account.identify(amathuba).then((_) => _overdueSeen.ready());
    // Each answer counts by itself: deadlines still show when updates fail.
    Object? trouble;
    var whole = true;
    Future<void> part(Future<void> Function() load) async {
      try {
        await load();
      } catch (error) {
        whole = false;
        if (troubleOf(error) != Trouble.superseded) trouble ??= error;
      }
    }

    await Future.wait([
      part(() async {
        final page = await amathuba.updates(preferCached: !force);
        await known;
        if (!current()) return;
        await _updatesSeen.begin(page.items, _now());
        if (current()) _updates = page.items;
      }),
      part(() async {
        final synced = _coursework.synced;
        final asOf = _now();
        if (!force &&
            synced != null &&
            asOf.difference(synced) < amathubaInterval) {
          return;
        }
        final snapshot = amathuba.workSnapshot(asOf);
        final work = await snapshot.items, later = await snapshot.later;
        await known;
        if (current()) _coursework.publish(work, asOf, later: later);
      }),
    ]);
    if (current()) {
      _course
        ..loading = false
        ..trouble = trouble;
      if (whole) _course.checkedAt = _now();
      _changed();
    } else if (!_disposed && !amathuba.connected) {
      _amathubaSession = null;
      _clearAmathuba();
    } else if (!_disposed && _amathubaSession == session) {
      // Signed in again meanwhile, and nothing has asked for that yet.
      _course.loading = false;
      await _loadAmathuba(force: true);
    }
  }

  void _clearAmathuba() {
    _updates = const [];
    _overdueSeen.connectionChanged();
    if (_coursework.items != null) _coursework.clear();
    _course.clear();
    _changed();
  }

  /// Remembers each text on a timetable. What is there the first time is where
  /// "new" starts counting.
  Future<void> _readTimetables() async {
    final texts = {
      for (final route in _routes())
        if (route.notice.trim().isNotEmpty)
          route.notice.replaceAll(RegExp(r'\s+'), ' ').trim(),
    };
    if (texts.isEmpty) return;
    if (_jammieStarted && setEquals(texts, _jammieSeen.keys.toSet())) return;

    _jammieSeen = {
      for (final text in texts)
        text:
            _jammieSeen[text] ??
            (first: _jammieStarted ? _now() : null, read: false),
    };
    _jammieStarted = true;
    _changed();
    await _saveJammie();
  }

  /// The student opened [notice], or put it aside. UCT is told; the others keep
  /// this on the phone. Throws when UCT did not record it.
  Future<void> markRead(RidgeNotice notice) async {
    switch (notice.item) {
      case final CampusAlert alert:
        await portal.markAlertRead(alert.code);
        await _loadUct();
      case final AmathubaUpdate update:
        await _updatesSeen.markOpened([update]);
      case final AmathubaActivity work:
        await _putAside([work.id]);
      case final JammieNotice jammie:
        final seen = _jammieSeen[jammie.text];
        if (seen == null || seen.read) return;
        _jammieSeen = {
          ..._jammieSeen,
          jammie.text: (first: seen.first, read: true),
        };
        _changed();
        await _saveJammie();
    }
  }

  /// Marks every unread notice in [notices] and returns how many UCT did not
  /// record. UCT takes one at a time, so this may run for a while.
  Future<int> markAllRead(Iterable<RidgeNotice> notices) async {
    final unread = notices.where((notice) => notice.unread).toList();
    final generation = portal.generation;
    await _updatesSeen.markOpened([
      for (final notice in unread)
        if (notice.item case final AmathubaUpdate update) update,
    ]);
    await _putAside([
      for (final notice in unread)
        if (notice.item case final AmathubaActivity work) work.id,
    ]);
    for (final notice in unread) {
      if (notice.source == NoticeSource.jammie) await markRead(notice);
    }

    final codes = [
      for (final notice in unread)
        if (notice.item case final CampusAlert alert) alert.code,
    ];
    if (codes.isEmpty) return 0;
    var failed = 0;
    final queue = codes.iterator;
    // A few at once. Enough to be quick, too few to look like an attack.
    Future<void> worker() async {
      while (queue.moveNext()) {
        final code = queue.current;
        if (_disposed || portal.generation != generation) {
          failed++;
          continue;
        }
        try {
          await portal.markAlertRead(code);
        } catch (_) {
          failed++;
        }
      }
    }

    await Future.wait([for (var i = 0; i < 3; i++) worker()]);
    await _loadUct();
    return failed;
  }

  /// Only UCT notices can be deleted. Throws when UCT did not do it.
  Future<void> delete(CampusAlert alert) async {
    await portal.deleteAlert(alert.code);
    _alerts = [
      for (final other in _alerts)
        if (other.code != alert.code) other,
    ];
    _changed();
    await _loadUct();
  }

  /// UCT has recorded a change that a notice's own page made.
  Future<void> inboxChanged() => _loadUct();

  /// The student signed out. The next one on this phone starts afresh.
  ///
  /// Everything visible is gone, and the background check told to stop, before
  /// this waits for anything.
  Future<void> signedOut() async {
    final stopped = watch.disable();
    _alerts = const [];
    _uct.clear();
    _amathubaSession = null;
    _clearAmathuba();
    await Future.wait([stopped, _updatesSeen.forget(), _overdueSeen.forget()]);
  }

  void _sessionChanged() {
    final session = (portal.session, portal.offline);
    if (_generation == portal.generation) {
      if (session != _session) _changed();
      _session = session;
      return;
    }
    _session = session;
    _generation = portal.generation;
    // Neither a title nor a count may outlive the session it came from.
    _alerts = const [];
    _uct.clear();
    // What is on its way was asked for in the session before. It must not stand
    // in for the first request of this one.
    _pending = null;
    _changed();
    if (portal.authenticated) unawaited(refresh());
  }

  void _restoreTimetables() {
    try {
      final saved = jsonDecode(preferences.getString(_jammieKey) ?? 'null');
      if (saved is! Map) return;
      _jammieSeen = {
        for (final MapEntry(:key, :value) in saved.entries)
          if (value is Map)
            '$key': (
              first: DateTime.tryParse('${value['first']}'),
              read: value['read'] == true,
            ),
      };
      _jammieStarted = true;
    } catch (_) {
      // Without saved state nothing is called new.
    }
  }

  Future<void> _putAside(List<String> work) async {
    if (work.isEmpty) return;
    await _overdueSeen.add(
      work,
      listed: {
        for (final item in _coursework.items ?? const <AmathubaActivity>[])
          item.id,
      },
    );
  }

  Future<void> _saveJammie() async {
    try {
      await preferences.setString(
        _jammieKey,
        jsonEncode({
          for (final MapEntry(:key, :value) in _jammieSeen.entries)
            key: {
              'first': ?value.first?.toUtc().toIso8601String(),
              'read': value.read,
            },
        }),
      );
    } catch (_) {
      // Still remembered until Ridge closes.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    portal.removeListener(_sessionChanged);
    Connection.instance.removeListener(_connection);
    _updatesSeen.removeListener(_changed);
    _overdueSeen.dispose();
    _coursework.removeListener(_changed);
    super.dispose();
  }
}
