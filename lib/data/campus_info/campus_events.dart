import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' show Element;
import 'package:html/parser.dart' as html_parser;

import '../live/live_html.dart';
import '../live/live_source.dart';
import '../portal/student_models.dart' show uctTime;
import 'published_text.dart';

/// Something that is on, from UCT's events calendar or from UCT Libraries.
@immutable
class CampusEvent {
  const CampusEvent({
    required this.title,
    required this.page,
    required this.first,
    required this.last,
    this.start,
    this.end,
    this.place = '',
    this.summary = '',
    this.category = '',
    this.image,
    this.byLibraries = false,
  });

  final String title;

  /// Its own page.
  final Uri page;

  /// The campus dates it begins and ends on.
  final DateTime first;
  final DateTime last;

  /// Campus times. Null when only the days are known, as in the list of UCT's
  /// events calendar.
  final DateTime? start;
  final DateTime? end;
  final String place;
  final String summary;

  /// The series it belongs to, such as "Savvy Researcher Series".
  final String category;
  final Uri? image;

  /// From UCT Libraries, whose list says everything there is to say.
  final bool byLibraries;

  bool get isOneDay => first == last;

  /// What lies between [first] and [last], from the list alone or with
  /// [details] from the event's own page.
  EventSpan span([EventDetails? details]) {
    if (isOneDay || byLibraries) return EventSpan.lasts;

    final sessions = details?.sessions ?? const <EventSession>[];
    for (var i = 1; i < sessions.length; i++) {
      final gap = sessions[i].first.difference(sessions[i - 1].last).inDays;
      // Longer than the weekend within a course.
      if (gap > 4) return EventSpan.repeats;
    }
    final words = [
      title,
      summary,
      for (final section in details?.text ?? const <LiveSection>[])
        section.text,
    ].join('\n');
    if (_again.hasMatch(words)) return EventSpan.repeats;
    if (sessions.any((session) => session.last == last)) return EventSpan.lasts;

    // An exhibition is on for weeks. Between two days that are months apart
    // there is mostly a course or a series, and the page has not said which.
    return last.difference(first).inDays <= 56
        ? EventSpan.lasts
        : EventSpan.unclear;
  }

  /// Whether it is over at the campus time [now].
  bool isOver(DateTime now) =>
      !now.isBefore(end ?? last.add(const Duration(days: 1)));

  /// Whether UCT itself runs the page, so that Ridge may read it.
  bool get readable => page.scheme == 'https' && _isUct(page.host);

  @override
  bool operator ==(Object other) =>
      other is CampusEvent &&
      other.page == page &&
      other.title == title &&
      other.first == first &&
      other.last == last &&
      other.start == start;

  @override
  int get hashCode => Object.hash(page, title, first, last, start);
}

/// What an event does between its first and its last day.
enum EventSpan {
  /// It is on all the time, such as an exhibition or a course of a few days.
  lasts,

  /// It comes again, such as a monthly talk. Its first day is the next time and
  /// its last day the last time.
  repeats,

  /// UCT gives two days months apart, and nothing about the time between.
  unclear,
}

/// "every month", "the first Tuesday of every month", "Weekly seminar".
final _again = RegExp(
  r'\b(every|each) (other |second )?(week|fortnight|month|'
  r'(mon|tues|wednes|thurs|fri|satur|sun)day)\b|'
  r'\b(weekly|fortnightly|monthly) (talk|seminar|forum|meeting|lecture|'
  r'series|session|discussion|webinar|workshop)s?\b',
  caseSensitive: false,
);

bool _isUct(String host) => host == 'uct.ac.za' || host.endsWith('.uct.ac.za');

/// One of the kinds UCT sorts its events into, with the number that its
/// calendar filters by.
@immutable
class EventKind {
  const EventKind(this.id, this.name);

  final int id;
  final String name;

  @override
  bool operator ==(Object other) =>
      other is EventKind && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}

@immutable
class EventList {
  const EventList({
    required this.events,
    this.kinds = const [],
    this.hasMore = false,
  });

  /// Soonest first.
  final List<CampusEvent> events;
  final List<EventKind> kinds;

  /// The calendar has more pages than the one that was read.
  final bool hasMore;
}

/// Reads the list on UCT's events calendar, whole or filtered by kind.
EventList parseEventList(LiveReply reply) {
  // Not reply.html(): the names of the kinds are in a form.
  final document = html_parser.parse(reply.text);
  final view = document.querySelector('.view-uct-events-upcoming');
  if (view == null) throw const FormatException('No list of events');

  final articles = view.querySelectorAll('article.node--type-event');
  final events = <CampusEvent>[];
  for (final article in articles) {
    final link = article.querySelector('.node__title a[href]');
    final page = safeLink(link?.attributes['href'], reply.address);
    final first = dateIn(_text(article, '.date--start'));
    if (link == null || page == null || first == null) continue;

    final last = dateIn(_text(article, '.date--end'));
    events.add(
      CampusEvent(
        title: plain(link),
        page: page,
        first: first,
        last: last == null || last.isBefore(first) ? first : last,
        summary: _text(article, '.field--name-body'),
        image: _image(article, reply.address),
      ),
    );
  }
  if (articles.isNotEmpty && events.isEmpty) {
    throw const FormatException('None of the events could be read');
  }
  events.sort((a, b) => a.first.compareTo(b.first));

  return EventList(
    events: events,
    kinds: [
      for (final option in view.querySelectorAll(
        'select[name="by-event-type"] option',
      ))
        if (int.tryParse(option.attributes['value'] ?? '') case final id?)
          EventKind(id, plain(option)),
    ],
    hasMore: view.querySelector('.pager a[href], .js-pager__items a') != null,
  );
}

String _text(Element within, String selector) {
  final element = within.querySelector(selector);
  return element == null ? '' : plain(element);
}

/// Only pictures that UCT serves itself.
Uri? _image(Element within, Uri base) {
  final image = safeLink(
    within.querySelector('.node__media img[src]')?.attributes['src'],
    base,
  );
  return image != null && image.scheme == 'https' && _isUct(image.host)
      ? image
      : null;
}

/// When an event is on, as its own page lists it.
@immutable
class EventSession {
  const EventSession({
    required this.first,
    required this.last,
    this.hours,
    this.time = '',
  });

  final DateTime first;
  final DateTime last;

  /// Null for all day, or when the time is in words only.
  final HourSpan? hours;

  /// As printed: "09:00 - 12:00", "All day".
  final String time;

  DateTime? get start =>
      hours == null ? null : first.add(Duration(minutes: hours!.from));
  DateTime? get end =>
      hours == null ? null : first.add(Duration(minutes: hours!.to));

  @override
  bool operator ==(Object other) =>
      other is EventSession &&
      other.first == first &&
      other.last == last &&
      other.hours == hours &&
      other.time == time;

  @override
  int get hashCode => Object.hash(first, last, hours, time);
}

/// What the event's own page adds to the list.
@immutable
class EventDetails {
  const EventDetails({
    required this.title,
    this.duration = '',
    this.place = '',
    this.sessions = const [],
    this.text = const [],
    this.practical = const [],
    this.contact = const [],
    this.links = const [],
    this.image,
  });

  final String title;

  /// "18 January 2027 - 29 January 2027", as printed.
  final String duration;
  final String place;
  final List<EventSession> sessions;
  final List<LiveSection> text;

  /// Prices, closing dates and the like, from beside the text.
  final List<LiveSection> practical;
  final List<LiveSection> contact;

  /// Such as "Register here".
  final List<LiveSpan> links;
  final Uri? image;
}

/// Reads the page of one event. Every UCT site prints them the same way.
EventDetails parseEventPage(LiveReply reply) {
  final document = reply.html();
  final article = document.querySelector(
    'article.node--type-event.node--view-mode-full',
  );
  final title = document.querySelector('.node--type-event h1.node__title');
  if (article == null || title == null) {
    throw const FormatException('Not the page of an event');
  }

  List<LiveSection> part(String selector, {bool boldHeadings = false}) => [
    for (final element in article.querySelectorAll(selector))
      ...sections(element, reply.address, boldHeadings: boldHeadings),
  ];
  // Lists of other events on the same page have the same fields.
  for (final other in article.querySelectorAll(
    'article, .views-element-container',
  )) {
    other.remove();
  }

  return EventDetails(
    title: plain(title),
    duration: _text(article, '.event--duration--total-duration'),
    place: _text(article, '.field--name-field-venue-ref'),
    sessions: [
      for (final group in article.querySelectorAll('.date-grouping'))
        ?_session(_text(group, '.event-day'), _text(group, '.event-time')),
    ],
    text: _headed(part('.field--name-body', boldHeadings: true)),
    practical: part('.field--name-field-info'),
    contact: part('.field--name-field-contact-info'),
    links: [
      for (final link in article.querySelectorAll(
        '.field--name-field-url a[href]',
      ))
        if (safeLink(link.attributes['href'], reply.address) case final uri?)
          LiveSpan(plain(link), link: uri),
    ],
    image: _image(
      document.querySelector('.node--type-event.node--view-mode-hero') ??
          article,
      reply.address,
    ),
  );
}

/// A paragraph that begins with a short bold line of its own, such as "How to
/// apply", is a part with that heading. Organisers rarely mark it as one.
List<LiveSection> _headed(List<LiveSection> sections) {
  final headed = <LiveSection>[];
  for (final section in sections) {
    var LiveSection(:heading, :level) = section;
    var blocks = <LiveBlock>[];
    void close() {
      if (heading.isNotEmpty || blocks.isNotEmpty) {
        headed.add(LiveSection(heading: heading, level: level, blocks: blocks));
      }
    }

    for (final block in section.blocks) {
      final (:name, :rest) = _boldLine(block);
      if (name.isEmpty) {
        blocks.add(block);
        continue;
      }
      close();
      heading = name;
      level = section.level + 1;
      blocks = [LiveText(rest)];
    }
    close();
  }
  return headed;
}

({String name, List<LiveSpan> rest}) _boldLine(LiveBlock block) {
  const none = (name: '', rest: <LiveSpan>[]);
  if (block is! LiveText || block.notice || block.spans.length < 2) return none;

  final [first, second, ...others] = block.spans;
  final ends = first.text.endsWith('\n') || second.text.startsWith('\n');
  final name = tidy(first.text).replaceFirst(RegExp(r'\s*:$'), '');
  if (!first.strong ||
      first.link != null ||
      !ends ||
      name.isEmpty ||
      name.length > 80 ||
      first.text.trim().contains('\n')) {
    return none;
  }
  return (
    name: name,
    rest: [
      LiveSpan(
        second.text.trimLeft(),
        link: second.link,
        strong: second.strong,
      ),
      ...others,
    ],
  );
}

final _sessionDay = RegExp(
  r'^([A-Za-z]{3,9}), (\d{1,2}) ([A-Za-z]{3,9}) (\d{2})$',
);

/// "Thu, 4 Feb 27" or "Mon, 18 Jan 27 - Fri, 29 Jan 27". Null when a date does
/// not fall on the weekday printed with it.
EventSession? _session(String days, String time) {
  final dates = <DateTime>[];
  for (final day in days.split(' - ')) {
    final match = _sessionDay.firstMatch(day.trim());
    final month = match == null ? null : monthNumber(match[3]!);
    final date = month == null
        ? null
        : dayOf(2000 + int.parse(match![4]!), month, int.parse(match[2]!));
    if (date == null || date.weekday != weekdayNumber(match![1]!)) return null;
    dates.add(date);
  }
  if (dates.length > 2 || dates.last.isBefore(dates.first)) return null;

  final times = time.split(RegExp(' [-–] '));
  return EventSession(
    first: dates.first,
    last: dates.last,
    hours: times.length == 2 ? hourSpan(times[0], times[1]) : null,
    time: time,
  );
}

/// Reads the libraries' calendar, which is an iCalendar file.
EventList parseLibraryEvents(LiveReply reply) {
  final lines = const LineSplitter().convert(
    // A long line goes on in the next one, after a space or tab.
    reply.text.replaceAll(RegExp(r'\r?\n[ \t]'), ''),
  );
  if (lines.firstOrNull?.trim() != 'BEGIN:VCALENDAR' ||
      !lines.any((line) => line.trim() == 'END:VCALENDAR')) {
    throw const FormatException('Not a whole calendar');
  }

  final events = <CampusEvent>[];
  var written = 0;
  Map<String, String>? fields;
  for (final line in lines) {
    if (line == 'BEGIN:VEVENT') {
      fields = {};
      written++;
    } else if (line == 'END:VEVENT') {
      final event = fields == null ? null : _libraryEvent(fields);
      if (event != null) events.add(event);
      fields = null;
    } else if (fields != null) {
      final colon = _valueAt(line);
      if (colon > 0) {
        fields[line.substring(0, colon)] = line.substring(colon + 1);
      }
    }
  }
  if (written > 0 && events.isEmpty) {
    throw const FormatException('None of the events could be read');
  }
  events.sort((a, b) => a.start!.compareTo(b.start!));
  return EventList(events: events);
}

/// Where the value starts: at the first colon outside quotes.
int _valueAt(String line) {
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    if (line[i] == '"') quoted = !quoted;
    if (line[i] == ':' && !quoted) return i;
  }
  return -1;
}

CampusEvent? _libraryEvent(Map<String, String> fields) {
  String value(String name) => _unescaped(fields[name] ?? '');

  final page = Uri.tryParse(value('URL').trim());
  final title = tidy(value('SUMMARY'));
  final start = _calendarTime(fields, 'DTSTART');
  final end = _calendarTime(fields, 'DTEND');
  if (page == null ||
      page.scheme != 'https' ||
      title.isEmpty ||
      start == null ||
      value('STATUS') == 'CANCELLED') {
    return null;
  }

  DateTime day(DateTime time) => DateTime.utc(time.year, time.month, time.day);
  final ends = end == null || !end.isAfter(start) ? null : end;
  return CampusEvent(
    title: title,
    page: page,
    first: day(start),
    last: ends == null
        ? day(start)
        : day(ends.subtract(const Duration(minutes: 1))),
    start: start,
    end: ends,
    place: tidy(value('LOCATION')),
    summary: clean(value('DESCRIPTION'))
        .split('\n')
        .map((line) => line.trim())
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim(),
    category: tidy(value('CATEGORIES').split(' > ').first),
    byLibraries: true,
  );
}

/// As a campus time. Only UTC and South African times are understood, because
/// a wrong hour is worse than a missing event.
DateTime? _calendarTime(Map<String, String> fields, String name) {
  for (final MapEntry(:key, :value) in fields.entries) {
    final parts = key.split(';');
    if (parts.first != name) continue;

    final match = RegExp(r'^(\d{8})T(\d{4})\d{2}(Z?)$')
        .firstMatch(value.trim());
    if (match == null) return null;
    final date = match[1]!, time = match[2]!;
    final printed = DateTime.utc(
      int.parse(date.substring(0, 4)),
      int.parse(date.substring(4, 6)),
      int.parse(date.substring(6)),
      int.parse(time.substring(0, 2)),
      int.parse(time.substring(2)),
    );
    if (match[3] == 'Z') return uctTime(printed);
    return parts.contains('TZID=Africa/Johannesburg') ? printed : null;
  }
  return null;
}

String _unescaped(String text) => text.replaceAllMapped(
  RegExp(r'\\(.)'),
  (match) => switch (match[1]!) {
    'n' || 'N' => '\n',
    final other => other,
  },
);
