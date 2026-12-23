import 'package:flutter/foundation.dart';

import '../live/live_source.dart';
import 'published_text.dart';

/// The opening hours UCT Libraries publish for each library and each date.
@immutable
class LibraryHours {
  const LibraryHours(this.places);

  /// Libraries, each followed by the study spaces and desks inside it, in the
  /// order UCT lists them.
  final List<LibraryPlace> places;

  Iterable<LibraryPlace> get libraries =>
      places.where((place) => place.parent == null);

  Iterable<LibraryPlace> spacesIn(LibraryPlace library) =>
      places.where((place) => place.parent == library.id);

  LibraryPlace? place(int id) =>
      places.where((place) => place.id == id).firstOrNull;

  /// The library that [name] on a map certainly means. Null when it could be
  /// another building, or a library that is not in this list.
  LibraryPlace? named(String name) {
    final wanted = _words(name);
    if (!wanted.contains('library')) return null;

    final found = libraries.where((library) {
      final own = _words(library.name);
      return wanted.length > 1 &&
          (own.containsAll(wanted) || wanted.containsAll(own));
    }).toList();
    return found.length == 1 ? found.single : null;
  }

  static Set<String> _words(String name) => {
    for (final word in name.toLowerCase().split(RegExp('[^a-z0-9]+')))
      if (word.isNotEmpty && !const {'the', 'uct', 'of', 'and'}.contains(word))
        word == 'libraries' ? 'library' : word,
  };
}

@immutable
class LibraryPlace {
  const LibraryPlace({
    required this.id,
    required this.name,
    required this.days,
    this.parent,
    this.page,
    this.unread = false,
  });

  final int id;
  final String name;

  /// The library this space is in. Null for a library itself.
  final int? parent;

  /// Its own page at UCT Libraries.
  final Uri? page;
  final Map<DateTime, DayHours> days;

  /// UCT publishes hours for it that Ridge can't read. [days] is empty, and
  /// that says nothing about when it is open.
  final bool unread;

  /// Null means that UCT has not published hours for [day].
  DayHours? on(DateTime day) => days[_date(day)];

  /// The hours of [day], and before them those of a night that began the day
  /// before.
  List<HourSpan> spansOn(DateTime day) => [
    for (final span in on(_after(_date(day), -1))?.spans ?? const <HourSpan>[])
      if (span.to > 1440) (from: 0, to: span.to - 1440),
    ...?on(day)?.spans,
  ];

  /// Whether it is open at the campus time [now], and what comes next.
  LibraryStatus at(DateTime now) {
    final today = _date(now);

    // A night that began yesterday and runs past midnight.
    for (final span in on(_after(today, -1))?.spans ?? const <HourSpan>[]) {
      final end = today.add(Duration(minutes: span.to - 1440));
      if (now.isBefore(end)) return _openUntil(end);
    }

    final hours = on(today);
    if (hours == null) return const LibraryUnknown();
    if (hours.wording != null) return LibraryUnknown(hours.wording);
    for (final span in hours.spans) {
      final start = today.add(Duration(minutes: span.from));
      final end = today.add(Duration(minutes: span.to));
      if (!now.isBefore(start) && now.isBefore(end)) return _openUntil(end);
    }
    return LibraryClosed(opens: _nextOpening(now));
  }

  /// Follows opening hours that carry on from one day into the next.
  LibraryOpen _openUntil(DateTime end) {
    var until = end;
    while (until == _date(until)) {
      final next = on(until);
      if (next == null || next.wording != null) {
        // Open until midnight, and nobody has said what happens then.
        return LibraryOpen(until: until, closes: false);
      }
      final carriesOn = next.spans.where((span) => span.from == 0).firstOrNull;
      if (carriesOn == null) break;
      until = until.add(Duration(minutes: carriesOn.to));
    }
    return LibraryOpen(until: until);
  }

  /// Null when a day without published hours comes first.
  DateTime? _nextOpening(DateTime from) {
    for (
      var day = _date(from), hours = on(day);
      hours != null && hours.wording == null;
      day = _after(day, 1), hours = on(day)
    ) {
      for (final span in hours.spans) {
        final start = day.add(Duration(minutes: span.from));
        if (!start.isBefore(from)) return start;
      }
    }
    return null;
  }

  /// The stretch of three or more closed days that [day] is in, or that starts
  /// within a week of it.
  LibraryClosure? closure(DateTime day) {
    bool closed(DateTime day) => on(day)?.isClosed ?? false;

    for (var ahead = 0; ahead <= 7; ahead++) {
      var first = _after(_date(day), ahead);
      if (!closed(first)) continue;

      var last = first;
      while (closed(_after(first, -1))) {
        first = _after(first, -1);
      }
      while (closed(_after(last, 1))) {
        last = _after(last, 1);
      }
      if (last.difference(first).inDays >= 2) {
        return LibraryClosure(
          first: first,
          last: last,
          opens: _nextOpening(_after(last, 1)),
        );
      }
    }
    return null;
  }
}

DateTime _date(DateTime time) => DateTime.utc(time.year, time.month, time.day);
DateTime _after(DateTime day, int days) => day.add(Duration(days: days));

/// What was published for one date.
@immutable
class DayHours {
  const DayHours.open(this.spans) : wording = null, odd = false;
  const DayHours.closed() : spans = const [], wording = null, odd = false;

  /// Something else, in UCT's own words, such as "By appointment".
  const DayHours.worded(String this.wording, {this.odd = false})
    : spans = const [];

  static const allDay = DayHours.open([(from: 0, to: 1440)]);

  final List<HourSpan> spans;
  final String? wording;

  /// Times were expected here, and Ridge can't read them.
  final bool odd;

  bool get isClosed => spans.isEmpty && wording == null;
  bool get isAllDay =>
      spans.length == 1 && spans.first.from == 0 && spans.first.to == 1440;

  @override
  bool operator ==(Object other) =>
      other is DayHours &&
      other.wording == wording &&
      listEquals(other.spans, spans);

  @override
  int get hashCode => Object.hash(wording, Object.hashAll(spans));
}

/// Three or more closed days in a row.
@immutable
class LibraryClosure {
  const LibraryClosure({required this.first, required this.last, this.opens});

  final DateTime first;
  final DateTime last;

  /// When it opens again, or null when that is not published yet.
  final DateTime? opens;

  @override
  bool operator ==(Object other) =>
      other is LibraryClosure &&
      other.first == first &&
      other.last == last &&
      other.opens == opens;

  @override
  int get hashCode => Object.hash(first, last, opens);
}

@immutable
sealed class LibraryStatus {
  const LibraryStatus();
}

class LibraryOpen extends LibraryStatus {
  const LibraryOpen({required this.until, this.closes = true});

  /// The campus time up to which it is certainly open.
  final DateTime until;

  /// False when that is midnight only because the next day is not published.
  final bool closes;
}

class LibraryClosed extends LibraryStatus {
  const LibraryClosed({this.opens});

  /// Null when a day without published hours comes before the next opening.
  final DateTime? opens;
}

/// UCT has not said, or has said it in words only.
class LibraryUnknown extends LibraryStatus {
  const LibraryUnknown([this.wording]);

  final String? wording;
}

/// Reads the hours feed behind the libraries' own opening hours page.
LibraryHours parseLibraryHours(LiveReply reply) {
  final data = reply.json();
  if (data is! Map || data['locations'] is! List) {
    throw const FormatException('No list of libraries');
  }

  final found = <LibraryPlace>[];
  for (final location in data['locations'] as List) {
    if (location case {'lid': final int id, 'name': final String name}) {
      // An online service that is listed as a library, and has no doors.
      if (name.toLowerCase().contains('virtual')) continue;

      final days = _days(location['weeks']);
      final parent = location['parent_lid'];
      found.add(
        LibraryPlace(
          id: id,
          name: oneLine(name),
          parent: parent is int ? parent : null,
          page: _https(location['url']),
          days: days ?? const {},
          unread: days == null,
        ),
      );
    } else {
      throw const FormatException('A library without a name');
    }
  }
  // One odd entry says so by itself. All of them mean that the feed changed.
  if (!found.any((place) => place.days.values.any((day) => !day.odd))) {
    throw const FormatException('No hours that can be read');
  }

  // Spaces right after their library. One whose library is missing is left
  // out, because "Computer Lab" alone does not say where it is.
  final hours = LibraryHours([
    for (final library in found)
      if (library.parent == null) ...[
        library,
        ...found.where((space) => space.parent == library.id),
      ],
  ]);
  final today = reply.checkedAt.toUtc().add(const Duration(hours: 2));
  if (!hours.libraries.any((library) => library.on(today) != null)) {
    throw const FormatException('The hours do not cover today');
  }
  return hours;
}

/// Only days that somebody has filled in. Null when these are not weeks.
Map<DateTime, DayHours>? _days(Object? weeks) {
  if (weeks is! List) return null;
  final days = <DateTime, DayHours>{};
  for (final week in weeks) {
    if (week is! Map) return null;
    for (final day in week.values) {
      if (day case {'date': final String text, 'times': final Map times}) {
        final date = DateTime.tryParse(text);
        if (date == null) return null;
        final hours = _hours(times, day['rendered']);
        if (hours != null) days[_date(date)] = hours;
      } else {
        return null;
      }
    }
  }
  return days;
}

/// Null for a day that nobody has filled in, which is not a closed day. Times
/// that Ridge can't read stay as UCT wrote them.
DayHours? _hours(Map<dynamic, dynamic> times, Object? rendered) {
  final wording = rendered is String ? oneLine(rendered) : '';
  switch (times['status']) {
    case 'closed':
      return const DayHours.closed();
    case '24hours':
      return DayHours.allDay;
    case 'not-set':
      return null;
    case 'open':
      final hours = times['hours'];
      final spans = [
        if (hours is List)
          for (final span in hours)
            span is Map ? hourSpan('${span['from']}', '${span['to']}') : null,
      ];
      if (spans.isNotEmpty && !spans.contains(null)) {
        return DayHours.open(
          spans.nonNulls.toList()..sort((a, b) => a.from.compareTo(b.from)),
        );
      }
      return DayHours.worded(
        wording.isEmpty ? 'Open, hours not clear' : wording,
        odd: true,
      );
  }
  return wording.isEmpty ? null : DayHours.worded(wording);
}

Uri? _https(Object? address) {
  final uri = address is String ? Uri.tryParse(address.trim()) : null;
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
      ? uri
      : null;
}
