import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../api/portal/student_portal.dart';
import '../freshness.dart';
import '../personal/personal_calendar.dart';
import '../portal/student_models.dart';
import 'schedule_calendar.dart';

/// What UCT last said about one week.
@immutable
class SavedWeek {
  const SavedWeek({
    required this.monday,
    required this.events,
    required this.calendars,
    required this.savedAt,
    required this.complete,
  });

  /// Its first campus date.
  final DateTime monday;

  /// In order of their start.
  final List<StudentEvent> events;
  final List<String> calendars;

  /// When its oldest part was asked for, in UTC.
  final DateTime savedAt;

  /// Whether every calendar has answered for this week. If not, a day without
  /// classes may still have some.
  final bool complete;
}

/// What a page says about a timetable that is not whole, or null when it is.
String? gapWords(CalendarFeed feed) =>
    StudentTimetable.missingFrom(feed).isNotEmpty
    ? 'Some of your calendars didn’t load, so a class may be missing here.'
    : feed.errors.isNotEmpty
    ? 'UCT gave no time for something here, so it isn’t on your timetable.'
    : null;

/// The student's classes: asks UCT for them, and keeps the last good answer on
/// the phone so that they are still there after a start without a connection.
///
/// There is one copy, in secure storage like the exam timetable. It belongs to
/// one account and goes when that account signs out. Everything that needs
/// classes reads them here or from `CampusBriefing`, which gets them here.
///
/// This is also where the venues come in that the student wrote down, so that
/// every page, reminder and widget has them. The copy keeps only what UCT said.
class StudentTimetable extends ChangeNotifier {
  StudentTimetable(this.portal, {this.personal, this._now = DateTime.now}) {
    portal.addListener(_follow);
    personal?.addListener(_ownChanged);
    _venues = personal?.venues;
    _follow();
  }

  final StudentPortal portal;

  /// Has the venues of the student's own.
  final PersonalCalendar? personal;
  final DateTime Function() _now;

  /// How long the saved classes may stand on a page without their age.
  static const goodFor = GoodFor.plans;

  static const _key = 'uct.timetable.v1';
  static const _storage = FlutterSecureStorage();

  /// How far around the present week a copy is kept.
  static const _weeksBack = 1, _weeksAhead = 7;

  /// The calendars of [feed] that did not load.
  static Set<String> missingFrom(CalendarFeed feed) => {
    for (final label in feed.calendars)
      if (feed.errors.contains(_notLoaded(label))) label,
  };

  String? _account;
  StudentSession? _session;
  Map<DateTime, _Week> _weeks = {};
  Map<String, ClassVenue>? _venues;

  /// Weeks that UCT is being asked about.
  final _asking =
      <
        ({
          int generation,
          DateTime from,
          DateTime to,
          Future<CalendarFeed> feed,
        })
      >[];

  /// Reads and writes, one after the other.
  Future<void> _work = Future.value();
  bool _disposed = false;

  /// The saved week of the campus date [day]. Null when UCT has not answered
  /// for that week, which is not the same as a week without classes, and also
  /// once UCT has ended the session.
  SavedWeek? week(DateTime day) {
    final monday = ScheduleCalendar.weekOf(day);
    return _mayShow ? _weeks[monday]?.view(monday, placed) : null;
  }

  /// The saved weeks from the one of [day] on, without a gap. Empty when that
  /// week itself is not saved.
  List<SavedWeek> weeksFrom(DateTime day) {
    final weeks = <SavedWeek>[];
    for (
      var saved = week(day);
      saved != null;
      saved = week(saved.monday.add(const Duration(days: 7)))
    ) {
      weeks.add(saved);
    }
    return weeks;
  }

  // Venues of the student's own

  void _ownChanged() {
    if (identical(_venues, personal?.venues)) return;

    _venues = personal?.venues;
    _notify();
  }

  /// [events] with the venues that the student wrote down, as they are now.
  /// The same list when nothing about it changes. Whoever holds on to events
  /// passes them through here again when this notifies.
  List<StudentEvent> placed(List<StudentEvent> events) {
    var changed = false;
    final result = [
      for (final event in events)
        () {
          final now = placedEvent(event);
          changed = changed || !identical(now, event);
          return now;
        }(),
    ];
    return changed ? result : events;
  }

  /// The same for one event.
  StudentEvent placedEvent(StudentEvent event) {
    final own = personal?.venueOf(event);
    final name = own?.name ?? '';
    final keep = own?.keepsOver(event.givenLocation) ?? false;
    return name == event.ownVenue && keep == event.keepsOwnVenue
        ? event
        : StudentEvent.placed(event, ownVenue: name, keep: keep);
  }

  /// The same for an answer of UCT's.
  CalendarFeed placedFeed(CalendarFeed feed) {
    final events = placed(feed.events);
    return identical(events, feed.events)
        ? feed
        : CalendarFeed(
            events: events,
            errors: feed.errors,
            calendars: feed.calendars,
          );
  }

  /// Which weekly times a venue for [event] could count for, going by the weeks
  /// that are known. `weekly` is null when it seems to happen only once, and
  /// `all` when there are no other times like it, or UCT gives a venue for one
  /// of them.
  ({ClassSlot? weekly, Set<ClassSlot>? all}) seriesOf(StudentEvent event) {
    final key = ClassKey.of(event);
    if (key == null) return (weekly: null, all: null);

    final slots = {key.slot};
    var again = !const {'', 'Exam', 'Test'}.contains(key.kind);
    var given = false;
    for (final week in _mayShow ? _weeks.values : const <_Week>[]) {
      for (final other in week.calendars.values.expand((c) => c.events)) {
        final like = ClassKey.of(other);
        if (like == null || !like.isLike(key)) continue;
        slots.add(like.slot);
        given = given || other.givenLocation.isNotEmpty;
        if (like.slot == key.slot && like.day != key.day) again = true;
      }
    }
    return (
      weekly: again ? key.slot : null,
      all: again && !given && slots.length > 1 ? slots : null,
    );
  }

  bool get _mayShow =>
      _account != null &&
      (portal.session == StudentSession.active ||
          portal.session == StudentSession.unconfirmed);

  /// Completes when the copy on the phone has been read. Also removes a copy
  /// that a sign-out could not, because Ridge was closed too soon.
  Future<void> open() async {
    if (_account == null && portal.account == null) _write(null);
    await _work;
  }

  /// Asks UCT for [weeks] weeks from [monday], a campus date, and keeps the
  /// answer. Throws what `StudentPortal.timetable` throws.
  ///
  /// Weeks that are being asked for already are not asked for again. A calendar
  /// that did not load this time and is known from shortly before is filled in,
  /// so that one hiccup does not empty a day.
  Future<CalendarFeed> fetch(DateTime monday, {int weeks = 1}) async {
    // Dates are campus dates, and UCT expects instants.
    final from = monday.subtract(const Duration(hours: 2));
    final to = from.add(Duration(days: 7 * weeks));
    final generation = portal.generation;
    for (final other in _asking) {
      if (other.generation != generation ||
          other.from.isAfter(from) ||
          other.to.isBefore(to)) {
        continue;
      }
      final feed = await other.feed;
      return CalendarFeed(
        errors: feed.errors,
        calendars: feed.calendars,
        events: [
          for (final event in feed.events)
            if (event.start case final start?
                when !start.isBefore(from) && start.isBefore(to))
              event,
        ],
      );
    }

    final asking = (
      generation: generation,
      from: from,
      to: to,
      feed: _fetch(monday, weeks, from, to),
    );
    _asking.add(asking);
    try {
      return await asking.feed;
    } finally {
      _asking.remove(asking);
    }
  }

  Future<CalendarFeed> _fetch(
    DateTime monday,
    int weeks,
    DateTime from,
    DateTime to,
  ) async {
    final account = _account, generation = portal.generation;
    final asked = _now().toUtc();
    final feed = await portal.timetable(from, to);
    if (account == null ||
        !portal.authenticated ||
        generation != portal.generation) {
      return placedFeed(feed);
    }
    // After the copy on the phone has been read, so that it is not lost.
    _work = _work.then((_) => _keep(account, feed, monday, weeks, asked));
    return placedFeed(_filled(feed, monday, weeks, asked));
  }

  /// [feed] with the calendars that did not load as they were shortly before.
  CalendarFeed _filled(
    CalendarFeed feed,
    DateTime monday,
    int weeks,
    DateTime asked,
  ) {
    if (feed.errors.isEmpty) return feed;

    final known = <String, List<StudentEvent>>{};
    for (final label in feed.calendars) {
      if (!feed.errors.contains(_notLoaded(label))) continue;
      final parts = [
        for (var i = 0; i < weeks; i++)
          _weeks[monday.add(Duration(days: 7 * i))]?.calendars[label],
      ];
      if (parts.any(
        (part) => part == null || !part.whole || isOld(part.at, asked, goodFor),
      )) {
        continue;
      }
      known[label] = [for (final part in parts) ...part!.events];
    }
    if (known.isEmpty) return feed;

    return CalendarFeed(
      events: [...feed.events, for (final events in known.values) ...events]
        ..sort((a, b) => a.start!.compareTo(b.start!)),
      errors: [
        for (final error in feed.errors)
          if (!known.keys.any((label) => error == _notLoaded(label))) error,
      ],
      calendars: feed.calendars,
    );
  }

  /// How StudentPortal.timetable names a calendar that failed while others
  /// loaded.
  static String _notLoaded(String label) => 'Couldn’t load $label.';

  /// Hides the classes at once and removes them from the phone.
  Future<void> signedOut() {
    _account = null;
    _weeks = {};
    _notify();
    return _write(null);
  }

  void _follow() {
    final account = portal.account, session = portal.session;
    if (account == _account && session == _session) return;

    _session = session;
    if (account != _account) {
      final left = _account != null;
      _account = account;
      _weeks = {};
      if (left) _write(null);
      if (account != null) _work = _work.then((_) => _read(account));
    }
    _notify();
  }

  Future<void> _read(String account) async {
    try {
      final saved = await _storage.read(key: _key);
      if (saved == null || _disposed || account != _account) return;

      final data = jsonDecode(saved) as Map<String, dynamic>;
      if (data['owner'] != account) {
        await _storage.delete(key: _key);
        return;
      }
      _weeks = {
        for (final MapEntry(:key, :value)
            in (data['weeks'] as Map<String, dynamic>).entries)
          DateTime.parse(key): _Week.fromJson(value as Map<String, dynamic>),
      };
      _trim();
      _notify();
    } catch (_) {
      // No copy that can be read is the same as none. The next answer from
      // UCT replaces it.
    }
  }

  void _keep(
    String account,
    CalendarFeed feed,
    DateTime monday,
    int weeks,
    DateTime asked,
  ) {
    // An answer without any calendar is a service that did not know the
    // student, not a week off.
    if (_disposed || account != _account || feed.calendars.isEmpty) return;

    for (var i = 0; i < weeks; i++) {
      final week = monday.add(Duration(days: 7 * i));
      final before = _weeks[week];
      final calendars = <String, _Calendar>{}, missing = <String>[];
      for (final label in feed.calendars.toSet()) {
        final known = before?.calendars[label];
        final failed = feed.errors.contains(_notLoaded(label));
        if (failed && known == null) {
          missing.add(label);
        } else if (failed || known != null && known.at.isAfter(asked)) {
          calendars[label] = known!;
        } else {
          calendars[label] = _Calendar(
            at: asked,
            whole: !feed.errors.contains(
              'UCT gave no time for something in $label.',
            ),
            events: [
              for (final event in feed.events)
                if (event.start case final start?
                    when event.calendar == label &&
                        ScheduleCalendar.weekOf(uctTime(start)) == week)
                  event,
            ],
          );
        }
      }
      if (calendars.isNotEmpty) _weeks[week] = _Week(calendars, missing);
    }
    _trim();
    _notify();
    _write(
      jsonEncode({
        'owner': account,
        'weeks': {
          for (final MapEntry(:key, :value) in _weeks.entries)
            key.toIso8601String(): value.toJson(),
        },
      }),
    );
  }

  void _trim() {
    final present = ScheduleCalendar.weekOf(uctTime(_now()));
    final first = present.subtract(const Duration(days: 7 * _weeksBack));
    final last = present.add(const Duration(days: 7 * _weeksAhead));
    _weeks.removeWhere(
      (monday, _) => monday.isBefore(first) || monday.isAfter(last),
    );
  }

  Future<void> _write(String? value) {
    return _work = _work.then((_) async {
      try {
        if (value == null) {
          await _storage.delete(key: _key);
        } else {
          await _storage.write(key: _key, value: value);
        }
      } catch (_) {
        // What is in memory still works without secure storage.
      }
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    portal.removeListener(_follow);
    personal?.removeListener(_ownChanged);
    super.dispose();
  }
}

class _Week {
  const _Week(this.calendars, this.missing);

  _Week.fromJson(Map<String, dynamic> json)
    : calendars = {
        for (final MapEntry(:key, :value)
            in (json['calendars'] as Map<String, dynamic>).entries)
          key: _Calendar.fromJson(value as Map<String, dynamic>, key),
      },
      missing = List<String>.from(json['missing'] as List);

  /// By the name that UCT gives them. Never empty.
  final Map<String, _Calendar> calendars;

  /// Those that have not answered for this week yet.
  final List<String> missing;

  Map<String, dynamic> toJson() => {
    'calendars': {
      for (final MapEntry(:key, :value) in calendars.entries)
        key: value.toJson(),
    },
    'missing': missing,
  };

  SavedWeek view(
    DateTime monday,
    List<StudentEvent> Function(List<StudentEvent>) placed,
  ) => SavedWeek(
    monday: monday,
    events: placed(
      [for (final calendar in calendars.values) ...calendar.events]
        ..sort((a, b) => a.start!.compareTo(b.start!)),
    ),
    calendars: [...calendars.keys, ...missing],
    savedAt: calendars.values
        .map((calendar) => calendar.at)
        .reduce((a, b) => a.isBefore(b) ? a : b),
    complete:
        missing.isEmpty && calendars.values.every((calendar) => calendar.whole),
  );
}

class _Calendar {
  const _Calendar({
    required this.at,
    required this.whole,
    required this.events,
  });

  _Calendar.fromJson(Map<String, dynamic> json, String label)
    : at = DateTime.parse(json['at'] as String),
      whole = json['whole'] as bool,
      events = [
        for (final event in json['events'] as List)
          StudentEvent.fromJson(
            Map<String, dynamic>.from(event as Map),
            calendar: label,
          ),
      ];

  final DateTime at;

  /// False when UCT listed something here that has no usable time.
  final bool whole;
  final List<StudentEvent> events;

  Map<String, dynamic> toJson() => {
    'at': at.toIso8601String(),
    'whole': whole,
    'events': [for (final event in events) event.toJson()],
  };
}
