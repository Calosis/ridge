import 'package:flutter/foundation.dart';

import 'uct_service.dart';

enum AlertKind {
  /// Something doesn't work.
  problem,

  /// Work that UCT plans, or is doing.
  maintenance,

  /// It is about a service, and Ridge can't say more than that.
  news,
}

/// What an alert means at one moment.
enum AlertState {
  now,

  /// UCT has said when it starts, and that is still to come.
  planned,

  /// UCT hasn't said that it is over, and hasn't written for a day. It may well
  /// be: ICTS forgets to say so now and then.
  unsaid,
  over,

  /// Neither a time nor an end. Its own words have to do.
  unknown,
}

/// Something ICTS, UCT's IT department, has posted. Every time in here is what
/// the clocks at UCT show.
@immutable
class StatusAlert {
  const StatusAlert({
    required this.title,
    required this.kind,
    this.page,
    this.posted,
    this.resolved = false,
    this.from,
    this.until,
    this.wholeDays = false,
    this.touched = const Touched(),
    this.text = '',
    this.changed,
  });

  /// In UCT's words, without "Resolved:" in front.
  final String title;
  final AlertKind kind;

  /// Its own page, when it has one.
  final Uri? page;
  final DateTime? posted;

  /// When UCT last wrote something in it, if it did that after [posted].
  final DateTime? changed;

  /// UCT says that it is over.
  final bool resolved;

  /// When it happens, if UCT says so. [until] can be missing.
  final DateTime? from, until;

  /// [from] and [until] are days, without a time.
  final bool wholeDays;
  final Touched touched;

  /// The rest of what UCT wrote, when it came along.
  final String text;

  /// How long something without an end counts as going on. After that UCT may
  /// have forgotten to say that it is over: that has happened.
  static const _fresh = Duration(hours: 24);

  /// The end of the last day, or [until] itself.
  DateTime? get end => switch (until) {
    final until? when wholeDays => until.add(const Duration(days: 1)),
    final until => until,
  };

  AlertState at(DateTime now) {
    if (resolved) return AlertState.over;
    if (from case final from?) {
      if (now.isBefore(from)) return AlertState.planned;
      if (end case final end?) {
        return now.isBefore(end) ? AlertState.now : AlertState.over;
      }
    }
    if (kind != AlertKind.problem) return AlertState.unknown;
    final written = changed ?? posted;
    return written != null && now.difference(written) < _fresh
        ? AlertState.now
        : AlertState.unsaid;
  }

  /// It names something that a student uses. Only then does Ridge say anything
  /// about it in words of its own.
  bool get isCertain => !touched.isEmpty;

  /// Whether UCT names [service] in it, or everything but a few that it names.
  bool touches(UctService service) =>
      touched.services.contains(service) ||
      (touched.everything && !touched.spared.contains(service));

  /// The services Ridge may name in a line of its own.
  List<UctService> get services =>
      touched.services.toList()..sort((a, b) => a.index - b.index);

  /// [other] knows more about the same thing: its own page.
  StatusAlert withDetail(StatusDetail other) => StatusAlert(
    title: title,
    kind: kind,
    page: page,
    posted: posted ?? other.posted,
    resolved: resolved || other.resolved,
    from: from ?? other.from,
    until: until ?? (from == null ? other.until : null),
    wholeDays: from == null ? other.wholeDays : wholeDays,
    touched: touched.explainedBy(other.touched),
    text: other.text,
    changed: _later(other.changed, posted ?? other.posted),
  );

  static DateTime? _later(DateTime? changed, DateTime? posted) =>
      changed != null &&
          posted != null &&
          changed.difference(posted) > const Duration(minutes: 2)
      ? changed
      : null;
}

/// The page of one alert.
@immutable
class StatusDetail {
  const StatusDetail({
    required this.text,
    this.posted,
    this.changed,
    this.resolved = false,
    this.from,
    this.until,
    this.wholeDays = false,
    this.touched = const Touched(),
  });

  /// Everything it says, a paragraph on each line, the newest first.
  final String text;
  final DateTime? posted, changed;
  final bool resolved;
  final DateTime? from, until;
  final bool wholeDays;
  final Touched touched;
}

/// The Sundays on which ICTS works on its systems, for a whole year ahead.
@immutable
class MaintenancePlan {
  const MaintenancePlan(this.slots);

  final List<StatusAlert> slots;
}
