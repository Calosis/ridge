import 'package:flutter/foundation.dart';

import '../freshness.dart';
import '../live/live.dart';
import '../portal/student_models.dart' show uctTime;
import 'academic_dates.dart';
import 'campus_sources.dart';
import 'campus_words.dart';
import 'library_hours.dart';

/// One short phrase about today, and when its source was last asked (UTC).
typedef CampusLine = ({String text, DateTime checkedAt});

extension CampusToday on LiveData {
  /// Changes whenever [campusLine] may have.
  Listenable get campusLineChanges =>
      Listenable.merge([libraryHours, events, terms, academicDays]);

  /// Asks again for what [campusLine] is made of. Does nothing while the
  /// copies are current. Never throws.
  Future<void> openCampusLine() async {
    await Future.wait([libraryHours.open(), events.open(), openAcademicYear()]);
  }

  /// The most useful thing about today at the campus time [now]: libraries
  /// that close early, then an event, then the next academic date. Null when
  /// there is nothing to say, or no current copy to say it from.
  CampusLine? campusLine(DateTime now) =>
      libraryLine(now) ?? _eventLine(now) ?? _dateLine(now);

  /// "Libraries close at 12:30 today". Null on an ordinary day.
  CampusLine? libraryLine(DateTime now) {
    final copy = _current(libraryHours, now);
    final text = copy == null ? null : libraryDayWords(copy.value, now);
    return text == null ? null : (text: text, checkedAt: copy!.checkedAt);
  }

  CampusLine? _eventLine(DateTime now) {
    final copy = _current(events, now);
    if (copy == null) return null;

    final today = [
      for (final event in copy.value.events)
        if (daysFrom(now, event.first) == 0) event.title,
    ];
    if (today.isEmpty) return null;
    return (
      text: switch (today) {
        [final title] when title.length <= 33 => 'Today: $title',
        [_] => 'One event starts today',
        _ => '${today.length} events start today',
      },
      checkedAt: copy.checkedAt,
    );
  }

  CampusLine? _dateLine(DateTime now) {
    final next = academicYear?.after(now).firstOrNull;
    if (next == null || daysFrom(now, next.first) > 30) return null;

    // It came from one of two pages, and only that one has to hold. The dates
    // are set for the year, so a copy of last week still says the truth.
    final copy = switch (next.kind) {
      AcademicKind.quarter ||
      AcademicKind.vacation ||
      AcademicKind.shortTerm => _lasting(terms, now),
      _ => _lasting(academicDays, now),
    };
    return copy == null
        ? null
        : (text: academicWords(next, now), checkedAt: copy.checkedAt);
  }
}

LiveCopy<T>? _current<T extends Object>(LiveFeed<T> feed, DateTime now) =>
    switch (feed.value) {
      final LiveCopy<T> copy when copy.isCurrent(now) => copy,
      _ => null,
    };

/// For what holds for as long as its source says, and not only for today.
LiveCopy<T>? _lasting<T extends Object>(LiveFeed<T> feed, DateTime now) =>
    switch (feed.value) {
      final LiveCopy<T> copy
          when copy.problem != LiveProblem.changed &&
              !isOld(uctTime(copy.checkedAt), now, copy.goodFor) =>
        copy,
      _ => null,
    };

/// "Libraries close at 12:30 today" or "UCT libraries are closed today", when
/// that is not what they usually do on this day of the week.
String? libraryDayWords(LibraryHours hours, DateTime now) {
  final day = DateTime.utc(now.year, now.month, now.day);
  final known = [
    for (final library in hours.libraries)
      if (library.on(day) case final hours?) (library: library, hours: hours),
  ];
  if (known.length < 2) return null;

  if (known.every((entry) => entry.hours.isClosed)) {
    return known.any((entry) => _usualClose(entry.library, day) != null)
        ? 'UCT libraries are closed today'
        : null;
  }

  // The latest time at which any library that opens today closes.
  int? latest;
  var open = 0, early = 0;
  for (final (:library, :hours) in known) {
    final closes = hours.spans.lastOrNull?.to;
    if (closes == null) continue;
    open++;
    if (latest == null || closes > latest) latest = closes;
    final usual = _usualClose(library, day);
    if (usual != null && usual - closes >= 60) early++;
  }
  if (latest == null || early * 2 <= open) return null;
  if (now.hour * 60 + now.minute >= latest) return null;
  return 'Libraries close at ${clock(latest)} today';
}

/// When [library] mostly closes on days like [day]: Monday to Thursday, or the
/// same day of another week. Null when it is not open on any of them.
int? _usualClose(LibraryPlace library, DateTime day) {
  final times = <int, int>{};
  for (final MapEntry(key: other, value: hours) in library.days.entries) {
    final alike = day.weekday <= DateTime.thursday
        ? other.weekday <= DateTime.thursday
        : other.weekday == day.weekday;
    final closes = hours.spans.lastOrNull?.to;
    if (other == day || !alike || closes == null) continue;
    times[closes] = (times[closes] ?? 0) + 1;
  }
  int? usual;
  for (final MapEntry(key: closes, value: often) in times.entries) {
    if (usual == null || often > times[usual]!) usual = closes;
  }
  return usual;
}
