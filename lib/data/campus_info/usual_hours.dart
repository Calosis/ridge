import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' show Element;

import '../live/live_html.dart';
import '../live/live_source.dart';
import 'campus_words.dart';
import 'published_text.dart';

/// Hours that a service publishes for a usual week, without any date.
///
/// They say nothing about today: a public holiday or a vacation may change
/// them. Show them as usual hours in the service's own words, never as "open
/// now".
@immutable
class UsualHours {
  UsualHours({required this.days, required this.time, this.period = ''})
    : weekdays = weekdaysIn(days);

  /// "Term time" or "Vacations", as printed. Empty when nothing is said.
  final String period;

  /// "Monday - Thursday" and "08h30 - 21h30", as printed. [days] is empty for
  /// a remark such as "Closed during June and December vacations".
  final String days;
  final String time;

  /// 1 (Monday) to 7. Empty when [days] names something else.
  final Set<int> weekdays;

  /// [days] as Ridge writes them: "Monday to Friday" for "Mon–Fri". As printed
  /// when they say more, such as "Weekends and public holidays".
  String get daysWords => weekdays.isNotEmpty && _daysOnly.hasMatch(days)
      ? weekdayWords(weekdays.toList()..sort())
      : days;

  /// From when until when. Null when [time] says it in words.
  HourSpan? get span {
    final match = _fromTo.firstMatch(time.trim());
    return match == null ? null : hourSpan(match[1]!, match[2]!);
  }

  /// "08:30 to 21:30" for "08h30 - 21h30", or what is printed.
  String get timeWords => switch (span) {
    final span? => spanWords(span),
    null => time,
  };

  @override
  bool operator ==(Object other) =>
      other is UsualHours &&
      other.period == period &&
      other.days == days &&
      other.time == time;

  @override
  int get hashCode => Object.hash(period, days, time);

  @override
  String toString() => [period, days, time].join(' | ');
}

final _daysOnly = RegExp(
  r'^(?:(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*|to|and|[\s,–—-])+$',
  caseSensitive: false,
);

final _fromTo = RegExp(
  r'^(\d{1,2}[:h]\d{2}) ?(?:to|-|–|—) ?(\d{1,2}[:h]\d{2})$',
);

final _dayWord = RegExp(
  r'\b(mon|tue|wed|thu|fri|sat|sun)[a-z]*\b',
  caseSensitive: false,
);

/// "Mon–Fri", "Mondays to Fridays", "Weekends and public holidays".
Set<int> weekdaysIn(String text) {
  final lower = text.toLowerCase();
  if (RegExp(r'\bweekends?\b').hasMatch(lower)) return const {6, 7};
  if (RegExp(r'\bweekdays?\b').hasMatch(lower)) return const {1, 2, 3, 4, 5};

  final found = _dayWord.allMatches(lower).toList();
  final days = [for (final match in found) weekdayNumber(match[1]!)!];
  if (days.length == 2) {
    final between = lower.substring(found.first.end, found.last.start).trim();
    if (const {'-', '–', '—', 'to'}.contains(between) && days[0] < days[1]) {
      return {for (var day = days[0]; day <= days[1]; day++) day};
    }
  }
  return days.toSet();
}

/// A room where the Student Wellness Service sees students.
@immutable
class ServicePoint {
  const ServicePoint({
    required this.campus,
    required this.name,
    required this.hours,
    this.notes = const [],
    this.place = '',
    this.map,
  });

  final String campus;
  final String name;

  /// "Walk-in services" or "Temporarily closed", as printed.
  final List<String> notes;
  final UsualHours hours;
  final String place;

  /// Directions, as UCT links them.
  final Uri? map;

  bool get isClosed =>
      notes.any((note) => note.toLowerCase().contains('closed'));
}

@immutable
class ServicePoints {
  const ServicePoints(this.points, {this.booking = const []});

  final List<ServicePoint> points;

  /// What the page says before the table: whether a booking is needed.
  final List<LiveSection> booking;
}

/// Reads the Student Wellness Service's table of service points.
ServicePoints parseServicePoints(LiveReply reply) {
  final page = uctPage(reply.html());
  final points = <ServicePoint>[];
  Element? source;
  for (final table in page.querySelectorAll('table')) {
    final grid = tableGrid(table);
    if (grid.length < 2) continue;

    final campus = _column(grid.first, 'campus');
    final name = _column(grid.first, 'service point');
    final hours = _column(grid.first, 'hours');
    final place = _column(grid.first, 'location');
    final map = _column(grid.first, 'directions');
    if (campus < 0 || name < 0 || hours < 0) continue;

    source = table;
    for (final row in grid.skip(1)) {
      if (row.length < grid.first.length) continue;
      final lines = textLines(row[name]);
      // "Mon–Fri, 08h30–16h30"
      final time = RegExp(r'^(.*?), ?(\d.*)$').firstMatch(plain(row[hours]));
      if (lines.isEmpty || time == null) continue;
      points.add(
        ServicePoint(
          campus: plain(row[campus]),
          name: lines.first,
          notes: lines.skip(1).toList(),
          hours: UsualHours(days: time[1]!, time: time[2]!),
          place: place < 0 ? '' : plain(row[place]),
          map: map < 0
              ? null
              : safeLink(
                  row[map].querySelector('a[href]')?.attributes['href'],
                  reply.address,
                ),
        ),
      );
    }
  }
  if (points.isEmpty) throw const FormatException('No service points');

  final before = sections(
    page,
    reply.address,
  ).takeWhile((section) => !section.blocks.any((b) => b is LiveTable)).toList();
  source?.remove();
  final booking = before.isNotEmpty
      ? before
      : sections(page, reply.address).take(1).toList();
  return ServicePoints(points, booking: booking);
}

int _column(List<Element> heading, String words) =>
    heading.indexWhere((cell) => plain(cell).toLowerCase().contains(words));

/// The hours on the page of the UCT Gym, which are lines of text such as
/// "Mondays to Fridays – 06:00 to 20:00".
List<UsualHours> parseGymHours(LiveReply reply) {
  final line = RegExp(
    r'^(.{3,40}?) ?[–—:-] ?(\d{1,2}[:h]\d{2} ?(?:to|–|-) ?\d{1,2}[:h]\d{2})$',
  );
  final hours = [
    for (final text in textLines(uctPage(reply.html())))
      if (line.firstMatch(text) case final match?)
        if (weekdaysIn(match[1]!).isNotEmpty)
          UsualHours(days: match[1]!.trim(), time: match[2]!),
  ];
  if (hours.isEmpty) throw const FormatException('No opening hours');
  return hours;
}

/// Computer labs that ICTS looks after together, with a page of their own.
@immutable
class LabGroup {
  const LabGroup({required this.name, required this.page, required this.rooms});

  final String name;
  final Uri page;

  /// What the list says about each: who may use it, and where it is.
  final List<({String who, String place})> rooms;
}

/// Reads ICTS's list of the computer labs it manages.
List<LabGroup> parseLabGroups(LiveReply reply) {
  final groups = <LabGroup>[];
  for (final table in uctPage(reply.html()).querySelectorAll('table')) {
    final grid = tableGrid(table);
    if (grid.isEmpty ||
        !plain(grid.first.first).toLowerCase().contains('lab')) {
      continue;
    }
    final who = _column(grid.first, 'who');
    final place = _column(grid.first, 'location');
    if (who < 0 || place < 0) continue;

    Element? current;
    for (final row in grid.skip(1)) {
      if (row.length <= who || row.length <= place) continue;
      final cell = row.first;
      if (cell != current) {
        final link = cell.querySelector('a[href]');
        final page = safeLink(link?.attributes['href'], reply.address);
        if (link == null || page == null || !page.host.endsWith('uct.ac.za')) {
          continue;
        }
        current = cell;
        groups.add(LabGroup(name: plain(cell), page: page, rooms: []));
      }
      groups.last.rooms.add((
        who: textLines(row[who]).join('\n'),
        place: textLines(row[place]).join(', '),
      ));
    }
  }
  if (groups.isEmpty) throw const FormatException('No list of labs');
  return groups;
}

@immutable
class Lab {
  const Lab({
    required this.name,
    this.who = '',
    this.computers = '',
    this.place = '',
  });

  final String name;
  final String who;
  final String computers;
  final String place;
}

@immutable
class LabHours {
  const LabHours({required this.labs, required this.hours});

  /// The labs these hours are for, as printed.
  final List<String> labs;
  final List<UsualHours> hours;
}

@immutable
class LabDetails {
  const LabDetails({required this.labs, required this.hours});

  final List<Lab> labs;

  /// Empty when the page prints none that can be read.
  final List<LabHours> hours;
}

/// Reads the page of one [LabGroup].
LabDetails parseLabPage(LiveReply reply) {
  final labs = <Lab>[];
  final hours = <LabHours>[];
  for (final table in uctPage(reply.html()).querySelectorAll('table')) {
    final grid = tableGrid(table);
    if (grid.length < 2) continue;
    if (_column(grid.first, 'who can use') > 0) {
      labs.addAll(_labs(grid));
    } else if (_column(grid.first, 'times') > 0) {
      hours.addAll(_labHours(grid));
    }
  }
  if (labs.isEmpty) throw const FormatException('No labs on this page');
  return LabDetails(labs: labs, hours: hours);
}

Iterable<Lab> _labs(List<List<Element>> grid) sync* {
  final who = _column(grid.first, 'who can use');
  final computers = _column(grid.first, 'number of pc');
  final place = _column(grid.first, 'location');
  for (final row in grid.skip(1)) {
    // A cell across the whole table is a heading inside it.
    if (row.length < grid.first.length || row.toSet().length == 1) continue;
    final name = plain(row.first);
    if (name.isEmpty) continue;
    String cell(int column) => column < 0 ? '' : plain(row[column]);
    yield Lab(
      name: name,
      who: cell(who),
      computers: cell(computers),
      place: cell(place),
    );
  }
}

/// Each column of days, such as "Term time" or "Vacations", is followed by the
/// times that belong to it.
Iterable<LabHours> _labHours(List<List<Element>> grid) sync* {
  final heading = [for (final cell in grid.first) plain(cell)];
  final periods = [
    for (var i = 1; i < heading.length; i++)
      if (heading[i].toLowerCase() == 'times' && heading[i - 1].isNotEmpty)
        i - 1,
  ];

  Element? current;
  var labs = const <String>[];
  var hours = <UsualHours>[];
  for (final row in grid.skip(1)) {
    if (row.isEmpty) continue;
    if (row.first != current) {
      if (hours.isNotEmpty) yield LabHours(labs: labs, hours: hours);
      current = row.first;
      labs = textLines(row.first);
      hours = [];
    }
    // "NOTE: ..." across the whole table.
    if (row.toSet().length == 1) continue;

    for (final column in periods) {
      if (column + 1 >= row.length) continue;
      final days = plain(row[column]), time = plain(row[column + 1]);
      if (days.isEmpty || row[column] == row.first) continue;
      final line = UsualHours(
        period: heading[column],
        days: row[column] == row[column + 1] ? '' : days,
        time: time,
      );
      if (time.isNotEmpty && !hours.contains(line)) hours.add(line);
    }
  }
  if (hours.isNotEmpty) yield LabHours(labs: labs, hours: hours);
}
