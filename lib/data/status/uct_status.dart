import 'package:flutter/foundation.dart';

import '../../api/transport/reach.dart';
import '../../api/transport/reading.dart';
import '../live/live.dart';
import '../portal/student_models.dart' show uctTime;
import 'status_alert.dart';
import 'status_reader.dart' show callsOff;
import 'status_sources.dart';
import 'uct_service.dart';

/// What ICTS has posted, put together from its pages, for the page "Is it
/// down?", for Home and for whatever couldn't be loaded.
///
/// It asks UCT only when that can help somebody: [shown] and [look] while the
/// page is open, and [somethingFailed] beside a failure. Never on a timer, and
/// Home shows what was found then, or nothing.
class UctStatus extends ChangeNotifier {
  UctStatus(this._live, {this._now = DateTime.now}) {
    for (final feed in _feeds) {
      feed.addListener(_changed);
    }
    Connection.instance.addListener(_connection);
  }

  final LiveData _live;
  final DateTime Function() _now;

  late final news = _live.feed(statusNews);
  late final board = _live.feed(statusBoard);
  late final plan = _live.feed(maintenancePlan);
  late final _feeds = <LiveFeed<Object>>[news, board, plan];
  final _details = <Uri, LiveFeed<StatusDetail>>{};
  bool _disposed = false;

  /// Something that is wanted now may not be older than this.
  static const _soon = Duration(minutes: 10);

  /// Up to this age a copy can say that there is nothing. A problem that was
  /// posted stays posted, but silence doesn't keep.
  static const _silence = Duration(minutes: 30);

  /// The page is on screen.
  bool _shown = false;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// The phone is back online, and somebody is still waiting for an answer.
  void _connection() {
    _changed();
    if (_shown && !Connection.instance.lost && view.problem != null) {
      look(now: true);
    }
  }

  /// For Home: what was found the last time somebody asked. Asks nobody.
  Future<void> restore() =>
      Future.wait([for (final feed in _feeds) feed.restore()]);

  /// Something of UCT couldn't be loaded, and a student is looking at that.
  void somethingFailed() => _ask(_soon);

  /// The page is on screen, until [hidden].
  void shown() {
    _shown = true;
    look();
  }

  void hidden() => _shown = false;

  /// What the page shows, no older than a few minutes. [now] when the student
  /// asks for it.
  Future<void> look({bool now = false}) => _ask(now ? Duration.zero : _soon);

  Future<void> _ask(Duration newerThan) async {
    await Future.wait([
      for (final feed in [news, board]) _askOne(feed, newerThan),
      plan.open(),
    ]);
    if (_disposed) return;
    // Their own pages say more, and sometimes that it is over.
    for (final alert in view.running.take(3)) {
      if (alert.page case final page? when !_details.containsKey(page)) {
        _details[page] = _live.feed(statusDetail(page))..addListener(_changed);
      }
      if (_details[alert.page] case final feed?) _askOne(feed, newerThan);
    }
  }

  Future<void> _askOne(LiveFeed<Object> feed, Duration newerThan) async {
    await feed.restore();
    if (_disposed) return;
    final read = switch (feed.value) {
      LiveCopy(:final checkedAt) => checkedAt,
      _ => null,
    };
    if (read != null && _now().difference(read) < newerThan) return;
    // A page that opens keeps the pause after a failure. A pull doesn't.
    await (newerThan == Duration.zero || read != null
        ? feed.refresh()
        : feed.open());
  }

  /// Everything as it stands now.
  StatusView get view {
    final now = uctTime(_now());
    final posted = <StatusAlert>[];
    final names = <String>{};
    for (final alert in [
      ...?news.value.valueOrNull,
      ...?board.value.valueOrNull,
    ]..sort(_newestFirst)) {
      // "Resolved: ..." may be a second article, beside the first. And what is
      // on the board can be in the news as well.
      final name = alert.title.toLowerCase();
      if (!names.add(name)) continue;

      final detail = _details[alert.page]?.value.valueOrNull;
      posted.add(detail == null ? alert : alert.withDetail(detail));
    }
    final off = posted.where(callsOff).toList();
    return StatusView._(
      now: now,
      posted: posted,
      slots: [
        for (final slot in plan.value.valueOrNull?.slots ?? <StatusAlert>[])
          if (!off.any((alert) => _about(alert, slot))) slot,
      ],
      readAt: _readAt,
      newsAt: switch (news.value) {
        LiveCopy(:final checkedAt) => uctTime(checkedAt),
        _ => null,
      },
      looking: _busy(news.value) || _busy(board.value),
      problem: switch ((news.value, board.value)) {
        (LiveMissing(:final problem), _) ||
        (_, LiveMissing(:final problem)) ||
        (LiveCopy(:final problem?), _) ||
        (_, LiveCopy(:final problem?)) => problem,
        _ => null,
      },
      phoneIsOffline: Reach.instance.phoneIsOffline,
      silenceKeeps: _silence,
    );
  }

  static bool _busy(LiveState<Object> state) => switch (state) {
    LiveWaiting() => true,
    LiveCopy(:final checking) => checking,
    LiveMissing() => false,
  };

  /// "The maintenance this Sunday is postponed", a few days before a Sunday.
  static bool _about(StatusAlert off, StatusAlert slot) {
    final before = slot.from!.difference(off.posted!);
    return !before.isNegative && before < const Duration(days: 14);
  }

  static int _newestFirst(StatusAlert a, StatusAlert b) =>
      (b.posted ?? DateTime.utc(0)).compareTo(a.posted ?? DateTime.utc(0));

  /// When both pages with alerts were last read.
  DateTime? get _readAt => switch ((news.value, board.value)) {
    (LiveCopy(checkedAt: final a), LiveCopy(checkedAt: final b)) =>
      a.isBefore(b) ? a : b,
    _ => null,
  };

  @override
  void dispose() {
    _disposed = true;
    Connection.instance.removeListener(_connection);
    for (final feed in [..._feeds, ..._details.values]) {
      feed.removeListener(_changed);
    }
    super.dispose();
  }
}

/// [UctStatus] at one moment. Times are what the clocks at UCT show, except
/// [readAt], which is an instant.
@immutable
class StatusView {
  const StatusView._({
    required this.now,
    required this.posted,
    required this.slots,
    required this.readAt,
    required this._newsAt,
    required this.looking,
    required this.problem,
    required this.phoneIsOffline,
    required this._silenceKeeps,
  });

  final DateTime now;

  /// All that ICTS has posted, the newest first.
  final List<StatusAlert> posted;

  /// The Sundays for maintenance that haven't been called off.
  final List<StatusAlert> slots;

  /// When both pages with alerts were read. Null when one of them never was.
  final DateTime? readAt;
  final bool looking;

  /// Why there is nothing newer.
  final LiveProblem? problem;
  final bool phoneIsOffline;
  final Duration _silenceKeeps;

  /// When the list of problems was read.
  final DateTime? _newsAt;

  /// How long a problem that Ridge saw is worth a line on Home. Without another
  /// look it may be over by then.
  static const _homeKeeps = Duration(hours: 2);

  /// Older ones help nobody.
  static const _earlier = Duration(days: 90);

  /// Going on now, as far as UCT has said.
  List<StatusAlert> get current => [
    for (final alert in [...posted, ...slots])
      if (alert.at(now) == AlertState.now) alert,
  ];

  /// Problems of the last two weeks that UCT never called solved. Most of them
  /// are, but Ridge can't say so.
  List<StatusAlert> get unsaid => [
    for (final alert in posted)
      if (alert.kind == AlertKind.problem &&
          alert.at(now) == AlertState.unsaid &&
          now.difference(alert.posted ?? now) < const Duration(days: 14))
        alert,
  ];

  /// What has a page of its own that is worth reading: it may say that it is
  /// over before the list does.
  List<StatusAlert> get running => [
    for (final alert in current)
      if (alert.kind == AlertKind.problem) alert,
    ...unsaid,
  ];

  /// Announced and still to come, the next first. Of the Sundays only one.
  List<StatusAlert> get planned => [
    for (final alert in posted)
      if (alert.at(now) == AlertState.planned) alert,
    ...slots.where((slot) => slot.at(now) == AlertState.planned).take(1),
  ]..sort((a, b) => a.from!.compareTo(b.from!));

  /// Whatever else is recent: what is over, what UCT hasn't written about for a
  /// day, and what Ridge can't place.
  List<StatusAlert> get earlier => [
    for (final alert in posted)
      if (!const {AlertState.now, AlertState.planned}.contains(alert.at(now)) &&
          now.difference(alert.posted ?? now) < _earlier)
        alert,
  ];

  /// Only a fresh look can say that there is nothing.
  bool get saysNothing =>
      current.isEmpty &&
      readAt != null &&
      now.difference(uctTime(readAt!)) <= _silenceKeeps;

  /// What UCT has posted that touches [service] right now. A name comes before
  /// "all other services", and a problem before planned work.
  StatusAlert? about(UctService service) {
    for (final name in service.family) {
      for (final alert in current) {
        if (alert.touched.services.contains(name)) return alert;
      }
    }
    return current.where((alert) => alert.touches(service)).firstOrNull;
  }

  /// The last problem UCT posted with [service], if that is one of [unsaid].
  StatusAlert? lately(UctService service) => unsaid
      .where((alert) => service.family.any(alert.touched.services.contains))
      .firstOrNull;

  /// Which name of [alert] to use when [service] doesn't work.
  UctService? named(StatusAlert alert, UctService service) =>
      [...service.family].where(alert.touched.services.contains).firstOrNull;

  /// The one thing worth a line on Home: something a student uses, for sure,
  /// now or within a day.
  StatusAlert? get forHome {
    final read = _newsAt;
    final fresh = read != null && now.difference(read) <= _homeKeeps;
    return current
            .where(
              (alert) =>
                  alert.isCertain && (fresh || alert.kind != AlertKind.problem),
            )
            .firstOrNull ??
        planned
            .where(
              (alert) =>
                  alert.isCertain &&
                  alert.from!.difference(now) < const Duration(hours: 24),
            )
            .firstOrNull;
  }
}
