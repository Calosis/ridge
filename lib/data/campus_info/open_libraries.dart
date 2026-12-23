import 'package:flutter/foundation.dart';

import '../../core/campus_clock.dart' show campusDays, campusMonths;
import '../portal/student_models.dart' show clockTime;
import 'campus_words.dart';
import 'library_hours.dart';
import 'published_text.dart' show HourSpan;

/// What the page of the libraries says, and in which order: the answer for now,
/// the days to choose from, and the libraries by the hours they have in common.

/// The answer to "is a library open?" at this minute. A room inside one that is
/// still open is good news, but it does not make the library open.
@immutable
class LibrariesNow {
  const LibrariesNow(this.title, this.detail, {this.isOpen = false});

  factory LibrariesNow.of(LibraryHours hours, DateTime now) {
    final libraries = hours.libraries.toList();
    final open = _open(libraries, now);
    if (open.isNotEmpty) return _openWords(open, now, of: libraries.length);

    final silent = [
      for (final library in libraries)
        if (library.at(now) is LibraryUnknown) library,
    ];
    final rooms = studyWords(hours, now);
    if (silent.length == libraries.length) {
      return LibrariesNow(
        'No hours for today',
        rooms ?? 'UCT hasn’t given any.',
      );
    }
    final next = _firstOpening(libraries, now);
    return LibrariesNow(
      silent.isEmpty
          ? closedTitle(hours, now)
          : '${_capital(_count(libraries.length - silent.length))} of '
                '${_count(libraries.length)} closed',
      rooms ??
          (next == null
              ? 'UCT hasn’t said when they open again.'
              : _openingWords(next, now)),
    );
  }

  static LibrariesNow _openWords(
    Map<LibraryPlace, LibraryOpen> open,
    DateTime now, {
    required int of,
  }) {
    final lasts = _lasting(open);
    final status = open[lasts.first]!;
    final earlier = open.length - lasts.length;
    final who = switch (lasts) {
      _ when lasts.length == of && of > 1 => 'All ${_count(of)} libraries',
      [final library] => library.name,
      [final a, final b] =>
        '${shortLibraryName(a.name)} and ${shortLibraryName(b.name)}',
      _ => '${_capital(_count(lasts.length))} libraries',
    };
    return LibrariesNow('Open ${untilWords(status, now)}', switch (earlier) {
      0 => who,
      1 => '$who. One other closes earlier.',
      _ => '$who. ${_capital(_count(earlier))} others close earlier.',
    }, isOpen: true);
  }

  final String title;
  final String detail;
  final bool isOpen;
}

/// What to say in large words when every library is closed. "All closed" is
/// only true when nobody can study in a room inside one either.
String closedTitle(LibraryHours hours, DateTime now) =>
    roomsLeftOpen(hours, now).isEmpty ? 'All closed' : 'Closed now';

/// The rooms that are open while no library is, those that stay open longest
/// first. Empty once a library is open: then a room stands with its library.
Map<LibraryPlace, LibraryOpen> roomsLeftOpen(LibraryHours hours, DateTime now) {
  if (_open(hours.libraries, now).isNotEmpty) return const {};
  final open = _open(hours.places, now);
  final rooms = open.keys.toList();
  _sort(rooms, (a, b) => open[b]!.until.compareTo(open[a]!.until));
  return {for (final room in rooms) room: open[room]!};
}

/// "You can still study until midnight in 3 rooms." Null when [roomsLeftOpen]
/// is empty. Counts the rooms that stay open longest, and names a single one.
String? studyWords(LibraryHours hours, DateTime now) {
  final rooms = roomsLeftOpen(hours, now);
  if (rooms.isEmpty) return null;
  final lasts = _lasting(rooms);
  final until = untilInSentence(rooms[lasts.first]!, now);
  final where = switch (lasts) {
    [final room] => '${room.name}, ${hours.place(room.parent!)?.name}',
    _ => '${lasts.length} rooms',
  };
  return 'You can ${until == 'day and night' ? '' : 'still '}study $until '
      'in $where.';
}

Map<LibraryPlace, LibraryOpen> _open(
  Iterable<LibraryPlace> places,
  DateTime now,
) => {
  for (final place in places)
    if (place.at(now) case final LibraryOpen status) place: status,
};

/// Those that stay open longest.
List<LibraryPlace> _lasting(Map<LibraryPlace, LibraryOpen> open) {
  final last = open.values
      .map((status) => status.until)
      .reduce((a, b) => b.isAfter(a) ? b : a);
  return [
    for (final MapEntry(key: place, value: status) in open.entries)
      if (status.until == last) place,
  ];
}

DateTime? _firstOpening(Iterable<LibraryPlace> places, DateTime now) {
  DateTime? first;
  for (final place in places) {
    if (place.at(now) case LibraryClosed(:final opens?)
        when first == null || opens.isBefore(first)) {
      first = opens;
    }
  }
  return first;
}

/// "Open tomorrow from 08:30", "Open again on Monday 4 January from 08:30".
String _openingWords(DateTime opens, DateTime now) {
  final again = daysFrom(now, opens) > 1 ? 'again ' : '';
  final when = whenInSentence(opens, now);
  return opens.hour == 0 && opens.minute == 0
      ? 'Open $again$when'
      : 'Open $again$when from ${clockTime(opens)}';
}

/// One day to choose, or several on which every library is closed. Nobody needs
/// those one by one.
@immutable
class LibraryDays {
  const LibraryDays(this.first, {DateTime? last, this.closed = false})
    : last = last ?? first;

  final DateTime first;
  final DateTime last;

  /// Every library and every room, on all of these days.
  final bool closed;

  bool contains(DateTime day) => !day.isBefore(first) && !day.isAfter(last);

  /// "Today", "Thu 24", "Fri 25 to Thu 31, closed".
  String label(DateTime now) {
    String name(DateTime day) => switch (daysFrom(now, day)) {
      0 => 'Today',
      1 when first == last => 'Tomorrow',
      _ =>
        '${campusDays[day.weekday - 1].substring(0, 3)} ${day.day}'
            '${day.month == now.month ? '' : ' ${campusMonths[day.month - 1].substring(0, 3)}'}',
    };
    final days = first == last
        ? name(first)
        : '${name(first)} to ${name(last)}';
    return closed ? '$days, closed' : days;
  }

  @override
  bool operator ==(Object other) =>
      other is LibraryDays &&
      other.first == first &&
      other.last == last &&
      other.closed == closed;

  @override
  int get hashCode => Object.hash(first, last, closed);
}

DateTime _day(DateTime time) => DateTime.utc(time.year, time.month, time.day);
DateTime _after(DateTime day, [int days = 1]) => day.add(Duration(days: days));

extension LibraryDaysOf on LibraryHours {
  bool _published(DateTime day) =>
      libraries.any((library) => library.on(day) != null);

  bool _allClosed(DateTime day) =>
      libraries.isNotEmpty &&
      libraries.every((library) => library.on(day)?.isClosed ?? false) &&
      places.every((place) => place.spansOn(day).isEmpty);

  /// From today on, as far as UCT has published them, and two weeks at most.
  List<LibraryDays> daysFromNow(DateTime now) {
    final days = <LibraryDays>[];
    final today = _day(now);
    for (var i = 0; i < 60 && days.length < 14; i++) {
      final day = _after(today, i);
      if (!_published(day)) continue;
      if (!_allClosed(day)) {
        days.add(LibraryDays(day));
        continue;
      }
      var last = day;
      while (_allClosed(_after(last))) {
        last = _after(last);
        i++;
      }
      days.add(LibraryDays(day, last: last, closed: true));
    }
    return days;
  }

  /// Whether anything is open now or will still open today.
  bool goesOnToday(DateTime now) => places.any(
    (place) => switch (place.at(now)) {
      LibraryOpen() => true,
      LibraryClosed(:final opens?) => daysFrom(now, opens) == 0,
      _ => false,
    },
  );

  /// The day that helps at this minute: today while it lasts, then the next on
  /// which a library opens.
  LibraryDays? dayToShow(List<LibraryDays> days, DateTime now) {
    if (days.isEmpty || goesOnToday(now)) return days.firstOrNull;
    return days
            .where(
              (days) =>
                  days.first.isAfter(now) &&
                  libraries.any(
                    (library) =>
                        library.on(days.first)?.spans.isNotEmpty ?? false,
                  ),
            )
            .firstOrNull ??
        days.first;
  }

  /// Three or more closed days in a row that begin within a week after [day].
  LibraryClosure? closedAfter(DateTime day) {
    for (var ahead = 1; ahead <= 7; ahead++) {
      final first = _after(day, ahead);
      if (!_allClosed(first)) continue;
      final closure = closureFrom(first);
      if (closure.last.difference(first).inDays >= 2) return closure;
      ahead += closure.last.difference(first).inDays;
    }
    return null;
  }

  /// The closed days around [first] up to the last of them, and when the first
  /// library opens again. That is null when a day nobody has published comes
  /// before it.
  LibraryClosure closureFrom(DateTime first) {
    var last = first;
    while (_allClosed(_after(last))) {
      last = _after(last);
    }
    final next = _after(last);
    DateTime? opens;
    for (final library in libraries) {
      final from = library.on(next)?.spans.firstOrNull?.from;
      if (from == null) continue;
      final time = next.add(Duration(minutes: from));
      if (opens == null || time.isBefore(opens)) opens = time;
    }
    return LibraryClosure(first: first, last: last, opens: opens);
  }
}

/// Libraries with the same hours, or the same reason for having none.
@immutable
class HoursGroup {
  const HoursGroup(this.hours, this.places);

  final String hours;
  final List<LibraryPlace> places;
}

/// "Open now", "Opens later" and "Closed now" of a day that is running, and
/// before them "Study rooms open now" while no library is. Any other day is one
/// part without a title.
@immutable
class HoursPart {
  const HoursPart(
    this.title,
    this.groups, {
    this.quiet = false,
    this.state = '',
  });

  final String title;

  /// Said before the hours where the title cannot be seen: "Open", "Closed.".
  final String state;
  final List<HoursGroup> groups;

  /// Closed, or not known: not what somebody is looking for.
  final bool quiet;

  /// [group] by itself, for somebody who hears the page: "Open until 22:00".
  String spoken(HoursGroup group) => state == 'Open'
      ? '$state ${_lower(group.hours)}'
      : '$state ${group.hours}'.trim();
}

/// Every library on [day]. With [now], a day that is running is told from this
/// minute on. Leave it out when the hours are an old copy.
List<HoursPart> libraryParts(
  LibraryHours hours,
  DateTime day, {
  DateTime? now,
}) {
  final libraries = hours.libraries;
  if (now == null || daysFrom(now, day) != 0 || !hours.goesOnToday(now)) {
    return _published(libraries, day);
  }

  final open = <LibraryPlace>[], later = <LibraryPlace>[];
  final closed = <LibraryPlace>[], silent = <LibraryPlace>[];
  final time = <LibraryPlace, DateTime?>{};
  for (final library in libraries) {
    switch (library.at(now)) {
      case LibraryOpen(:final until):
        open.add(library);
        time[library] = until;
      case LibraryClosed(:final opens):
        final today = opens != null && daysFrom(now, opens) == 0;
        (today ? later : closed).add(library);
        time[library] = opens;
      case LibraryUnknown():
        silent.add(library);
    }
  }
  _sort(open, (a, b) => time[b]!.compareTo(time[a]!));
  _sort(later, (a, b) => time[a]!.compareTo(time[b]!));
  _sort(closed, (a, b) => _nullsLast(time[a], time[b]));
  final rooms = roomsLeftOpen(hours, now);
  return [
    if (rooms.isNotEmpty)
      HoursPart(
        'Study rooms open now',
        _together(
          rooms.keys.toList(),
          (room) => _capital(untilWords(rooms[room]!, now)),
        ),
        state: 'Open',
      ),
    if (open.isNotEmpty)
      HoursPart(
        'Open now',
        _together(
          open,
          (library) =>
              _capital(untilWords(library.at(now) as LibraryOpen, now)),
        ),
        state: 'Open',
      ),
    if (later.isNotEmpty)
      HoursPart(
        open.isEmpty && rooms.isEmpty ? 'Today' : 'Opens later',
        _together(
          later,
          (library) => library
              .spansOn(day)
              .where((span) => span.from >= now.hour * 60 + now.minute)
              .map(spanWords)
              .join(', '),
        ),
      ),
    if (closed.isNotEmpty)
      HoursPart(
        'Closed now',
        _together(
          closed,
          (library) => switch (time[library]) {
            null => 'No opening time yet',
            final opens => 'Opens ${openingWords(opens, now)}',
          },
        ),
        quiet: true,
        state: 'Closed.',
      ),
    if (silent.isNotEmpty)
      HoursPart(
        'No hours to show',
        _together(silent, (library) => _silence(library, day)),
        quiet: true,
      ),
  ];
}

/// Why there are no times: "Closed", UCT's own words, or that nobody has said.
String _silence(LibraryPlace library, DateTime day) => library.unread
    ? 'Ridge can’t read these hours'
    : hoursWords(library.on(day));

List<HoursPart> _published(Iterable<LibraryPlace> libraries, DateTime day) {
  final open = <LibraryPlace>[], others = <LibraryPlace>[];
  for (final library in libraries) {
    (library.on(day)?.spans.isNotEmpty ?? false ? open : others).add(library);
  }
  _sort(open, (a, b) {
    final first = a.on(day)!.spans, second = b.on(day)!.spans;
    final from = first.first.from.compareTo(second.first.from);
    return from != 0 ? from : second.last.to.compareTo(first.last.to);
  });
  int rank(LibraryPlace library) => switch (library.on(day)) {
    null => 2,
    DayHours(isClosed: true) => 1,
    _ => 0,
  };
  _sort(others, (a, b) => rank(a).compareTo(rank(b)));
  return [
    if (open.isNotEmpty)
      HoursPart('', _together(open, (library) => hoursWords(library.on(day)))),
    if (others.isNotEmpty)
      HoursPart(
        '',
        _together(others, (library) => _silence(library, day)),
        quiet: true,
      ),
  ];
}

/// Keeps UCT's own order where [compare] sees no difference.
void _sort(
  List<LibraryPlace> places,
  int Function(LibraryPlace a, LibraryPlace b) compare,
) {
  final order = {for (final (index, place) in places.indexed) place: index};
  places.sort((a, b) {
    final by = compare(a, b);
    return by != 0 ? by : order[a]!.compareTo(order[b]!);
  });
}

int _nullsLast(DateTime? a, DateTime? b) => switch ((a, b)) {
  (null, null) => 0,
  (null, _) => 1,
  (_, null) => -1,
  (final a?, final b?) => a.compareTo(b),
};

List<HoursGroup> _together(
  List<LibraryPlace> libraries,
  String Function(LibraryPlace library) words,
) {
  final groups = <String, List<LibraryPlace>>{};
  for (final library in libraries) {
    (groups[words(library)] ??= []).add(library);
  }
  return [
    for (final MapEntry(key: hours, value: places) in groups.entries)
      HoursGroup(hours, places),
  ];
}

/// The rooms inside [library] that are open when it is not: "Night Study Hall
/// open until 08:00". Empty for those that keep its hours or less, and while
/// the rooms have a part of their own.
List<String> roomsOpenLonger(
  LibraryHours hours,
  LibraryPlace library,
  DateTime day, {
  DateTime? now,
}) {
  final running =
      now != null && daysFrom(now, day) == 0 && hours.goesOnToday(now);
  if (running && roomsLeftOpen(hours, now).isNotEmpty) return const [];
  final own = running ? library.at(now) : null;
  return [
    for (final room in hours.spacesIn(library))
      if (running)
        if (room.at(now) case final LibraryOpen status
            when own is! LibraryOpen || status.until.isAfter(own.until))
          '${room.name} open ${untilWords(status, now)}'
        else
          ...const <String>[]
      else if (!_covers(library.spansOn(day), room.on(day)?.spans ?? const []))
        '${room.name} ${_lower(hoursWords(room.on(day)))}',
  ];
}

bool _covers(List<HourSpan> all, List<HourSpan> spans) => spans.every(
  (span) => all.any((own) => own.from <= span.from && own.to >= span.to),
);

/// Days of the week in a row with the same hours.
@immutable
class HoursRow {
  const HoursRow(this.from, this.to, this.hours);

  /// 1 (Monday) to 7.
  final int from;
  final int to;

  /// Null when UCT has not published them.
  final DayHours? hours;

  String get days => weekdayWords([for (var day = from; day <= to; day++) day]);

  @override
  bool operator ==(Object other) =>
      other is HoursRow &&
      other.from == from &&
      other.to == to &&
      other.hours == hours;

  @override
  int get hashCode => Object.hash(from, to, hours);
}

/// A week of one library, and how many after it are the same.
@immutable
class HoursWeek {
  const HoursWeek(this.monday, this.rows, {this.weeks = 1});

  final DateTime monday;
  final List<HoursRow> rows;
  final int weeks;

  DateTime get sunday => _after(monday, weeks * 7 - 1);

  /// "This week", "Next week", "Every week", "29 March to 4 April".
  String title(DateTime now) => switch (daysFrom(now, monday)) {
    _ when weeks > 1 => 'Every week',
    <= 0 => 'This week',
    <= 7 => 'Next week',
    _ => rangeWords(monday, sunday, now),
  };

  /// "21 to 27 December", or "until 11 April" for weeks that have begun. Empty
  /// when the title has said it.
  String dates(DateTime now) {
    final away = daysFrom(now, monday);
    if (weeks > 1 && away <= 0) return 'until ${dateName(sunday, now)}';
    return weeks == 1 && away > 7 ? '' : rangeWords(monday, sunday, now);
  }
}

/// Every week that UCT has published for [place], beginning with this one.
List<HoursWeek> libraryWeeks(LibraryPlace place, DateTime now) {
  final today = _day(now);
  final thisMonday = _after(today, 1 - today.weekday);
  final last = place.days.keys.fold(
    thisMonday,
    (last, day) => day.isAfter(last) ? day : last,
  );
  final weeks = <HoursWeek>[];
  for (
    var monday = thisMonday;
    !monday.isAfter(last);
    monday = _after(monday, 7)
  ) {
    final rows = <HoursRow>[];
    for (var weekday = 1; weekday <= 7; weekday++) {
      final day = _after(monday, weekday - 1);
      final hours = place.on(day);
      // What is over and was never said helps nobody.
      if (hours == null && day.isBefore(today)) continue;
      final above = rows.lastOrNull;
      if (above != null && above.to == weekday - 1 && above.hours == hours) {
        rows.last = HoursRow(above.from, weekday, hours);
      } else {
        rows.add(HoursRow(weekday, weekday, hours));
      }
    }
    if (rows.every((row) => row.hours == null)) continue;

    final before = weeks.lastOrNull;
    if (before != null &&
        _after(before.sunday) == monday &&
        listEquals(before.rows, rows)) {
      weeks.last = HoursWeek(before.monday, rows, weeks: before.weeks + 1);
    } else {
      weeks.add(HoursWeek(monday, rows));
    }
  }
  return weeks;
}

const _numbers = [
  'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', //
  'ten', 'eleven', 'twelve',
];

String _count(int count) =>
    count >= 1 && count <= 12 ? _numbers[count - 1] : '$count';

String _capital(String words) =>
    words.isEmpty ? words : words[0].toUpperCase() + words.substring(1);

String _lower(String words) =>
    words.isEmpty ? words : words[0].toLowerCase() + words.substring(1);
