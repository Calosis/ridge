import 'dart:convert';
import 'dart:typed_data';

import 'package:html/dom.dart';

import '../../core/campus_clock.dart' show campusDays;
import '../live/live_html.dart';
import '../live/live_source.dart';
import '../portal/student_models.dart' show uctTime;
import 'status_alert.dart';
import 'status_time.dart';
import 'uct_service.dart';

/// How ICTS, UCT's IT department, says that something is down. Looked at on
/// 28 December 2026, and in copies of its pages from 2023 on:
///
/// - A problem is an article in its news: "Problem affecting eduroam wireless
///   network and UCT VPN". When it is over, the same article is called
///   "Resolved: Problem affecting ...", and the new text stands above the old
///   one. Now and then nobody does that.
/// - "Service status" is a board of notices with a first and a last day. It was
///   empty on days on which the news had a problem, so it is never the only
///   thing to look at.
/// - The Sundays for maintenance are a table for the whole year.

/// Enough to go back a year.
const _newest = 40;

/// The newest articles out of a page that goes back to 2014.
Uint8List cutStatusNews(Uint8List page) {
  final text = utf8.decode(page, allowMalformed: true);
  final view = text.indexOf('view-id-uct_archive');
  final start = view < 0 ? -1 : text.indexOf('archive--item', view);
  if (start < 0) throw const FormatException('No list of ICTS news');

  var end = start;
  for (var i = 0; i < _newest && end >= 0; i++) {
    end = text.indexOf('archive--item', end + 1);
  }
  final cut = end < 0 ? text.indexOf('</main>', start) : end;
  return utf8.encode(
    '<div class="view-id-uct_archive"><div class="'
    '${text.substring(start, cut < 0 ? text.length : cut)}',
  );
}

/// The list of ICTS's news, newest first. Only what is about a service.
List<StatusAlert> parseStatusNews(LiveReply reply) {
  final items = reply.html().querySelectorAll(
    '.view-id-uct_archive .archive--item',
  );
  final alerts = <StatusAlert>[];
  var read = 0;
  for (final item in items) {
    final link = item.querySelector('a[href]');
    final title = link == null ? '' : plain(link);
    final posted = _posted(plain(item));
    if (title.isEmpty || posted == null) continue;

    read++;
    final alert = statusAlert(
      title,
      posted: posted,
      page: _own(safeLink(link!.attributes['href'], reply.address)),
    );
    if (alert != null) alerts.add(alert);
  }
  if (read == 0 || read * 2 < items.length) {
    throw const FormatException('Not the list of ICTS news');
  }
  return alerts;
}

/// The notices on "Service status". An empty board is an answer too.
List<StatusAlert> parseStatusBoard(LiveReply reply) {
  final board = reply.html().querySelector('.view-id-uct_notices');
  if (board == null) throw const FormatException('No board of notices');

  final rows = board.querySelectorAll('tbody tr');
  if (rows.isEmpty) {
    if (board.querySelector('.view-empty') != null) return const [];
    throw const FormatException('Neither notices nor an empty board');
  }
  final alerts = <StatusAlert>[];
  var read = 0;
  for (final row in rows) {
    final heading = row.querySelector('.views-field-title');
    final title = heading == null ? '' : plain(heading);
    final days = [
      for (final time in row.querySelectorAll(
        '.views-field-field-daterange time[datetime]',
      ))
        ?DateTime.tryParse(time.attributes['datetime']!)?.toUtc(),
    ];
    if (title.isEmpty || days.isEmpty) continue;

    read++;
    final body = row.querySelector('.views-field-body');
    final alert = statusAlert(
      title,
      posted: uctTime(days.first),
      page: _own(
        safeLink(
          heading!.querySelector('a[href]')?.attributes['href'],
          reply.address,
        ),
      ),
      text: body == null ? '' : _paragraphs(body, reply.address),
      // Noon stands for a day without a time.
      from: _noon(days.first) ? _date(days.first) : uctTime(days.first),
      until: _noon(days.last) ? _date(days.last) : uctTime(days.last),
      wholeDays: days.every(_noon),
    );
    if (alert != null) alerts.add(alert);
  }
  if (read * 2 < rows.length) {
    throw const FormatException('Not the board of ICTS notices');
  }
  return alerts;
}

/// The page of one article: when it was posted and changed, and all it says.
StatusDetail parseStatusDetail(LiveReply reply) {
  final document = reply.html();
  final page = uctPage(document);
  final body = page.querySelector('.field--name-body') ?? page;
  final text = _paragraphs(body, reply.address);
  if (text.isEmpty) throw const FormatException('An article without text');

  final title = plain(
    page.querySelector('.node__title') ??
        document.querySelector('h1') ??
        Element.tag('h1'),
  );
  final posted = _stamp(document, 'article:published_time');
  final changed = _stamp(document, 'article:modified_time');
  // The newest message stands first, over "Previous message: 09:23".
  final newest = text
      .split(
        RegExp(
          r'^previous (?:message|update)',
          multiLine: true,
          caseSensitive: false,
        ),
      )
      .first;
  final when = periodIn(title, posted) ?? _periodOf(newest, posted);
  return StatusDetail(
    text: text,
    posted: posted,
    changed: changed,
    resolved: _isOver.hasMatch(title) || _says(newest),
    from: when?.from,
    until: when?.until,
    wholeDays: when?.wholeDays ?? false,
    touched: touchedBy(text),
  );
}

/// The Sundays for maintenance in the year that the page is about.
MaintenancePlan parseMaintenancePlan(LiveReply reply) {
  final found = sections(uctPage(reply.html()), reply.address);
  final slots = <StatusAlert>[];
  // What goes and what stays, in one paragraph for all of them.
  final affected = found
      .where((part) => part.heading.toLowerCase().contains('affected'))
      .map((part) => part.text)
      .join('\n');
  final touched = touchedBy(affected);
  var rows = 0;
  for (final part in found) {
    final year = RegExp(r'\b(20\d\d)\b').firstMatch(part.heading)?[1];
    if (year == null) continue;
    for (final table in part.blocks.whereType<LiveTable>()) {
      for (final row in table.rows.skip(1)) {
        rows++;
        final when = periodIn(
          '${row.first} $year',
          DateTime.utc(int.parse(year)),
        );
        final day = RegExp('\\b(${campusDays.join('|')})\\b')
            .firstMatch(row.first)?[1];
        // The day of the week says whether this is the right year.
        if (when == null ||
            when.wholeDays ||
            day != null && campusDays[when.from.weekday - 1] != day) {
          continue;
        }
        slots.add(
          StatusAlert(
            title: row.elementAtOrNull(1) ?? '',
            kind: AlertKind.maintenance,
            page: reply.address,
            from: when.from,
            until: when.until,
            touched: touched,
            text: [
              ?row.elementAtOrNull(2),
              if (affected.isNotEmpty) affected,
            ].join('\n'),
          ),
        );
      }
    }
  }
  if (slots.isEmpty || slots.length * 2 < rows) {
    throw const FormatException('No table of maintenance');
  }
  return MaintenancePlan(slots);
}

final _isOver = RegExp(
  r'^\W*(?:resolved|fixed|restored|completed|update:?\s+resolved)\b',
  caseSensitive: false,
);
final _over = RegExp(
  r'^\W*(?:resolved|fixed|restored|completed|update)\s*[:–-]\s*',
  caseSensitive: false,
);

/// Work that will not happen after all.
final _calledOff = RegExp(
  r'\b(?:postponed|cancell?ed|called off|rescheduled|remain available)\b',
  caseSensitive: false,
);
final _problem = RegExp(
  r'\b(?:problems?|issues?|outages?|unavailab\w+|interrupt\w*|intermittent|'
  r'disrupt\w*|not (?:be )?(?:working|available|accessible)|offline|'
  r'(?:is|are|goes) down|fail(?:ure|ing|ed)|degraded)\b',
  caseSensitive: false,
);

/// One place or one kind of device. "Wi-Fi in a computer lab" is not the Wi-Fi
/// on campus, and "phone calls to the printing office" is not printing.
final _narrow = RegExp(
  r'\b(?:lab(?:orator(?:y|ies))?s?|buildings?|rooms?|doors?|floors?|'
  r'residences?|venues?|(?:tele)?phones?|handsets?|calls?)\b',
  caseSensitive: false,
);

/// One alert out of its headline and what is known beside it. Null when it is
/// not about anything a student could wait for: a competition, a new phone.
StatusAlert? statusAlert(
  String title, {
  required DateTime posted,
  Uri? page,
  String text = '',
  DateTime? from,
  DateTime? until,
  bool wholeDays = false,
}) {
  final over = _isOver.hasMatch(title);
  final name = title.replaceFirst(_over, '');
  final named = periodIn(name, posted);
  final calledOff = _calledOff.hasMatch(name);
  final work = plannedSigns.hasMatch(name);
  final kind = calledOff
      ? AlertKind.news
      // "SAP unavailable from 8 January 12:00" was known before it was so.
      : work || named != null && named.from.isAfter(posted)
      ? work || _problem.hasMatch(name)
            ? AlertKind.maintenance
            : AlertKind.news
      : _problem.hasMatch(name)
      ? AlertKind.problem
      : AlertKind.news;
  final touched = calledOff || _narrow.hasMatch(name)
      ? const Touched()
      : touchedBy(name).explainedBy(touchedBy(text));
  if (kind == AlertKind.news && !calledOff && servicesIn(name).isEmpty) {
    return null;
  }
  final when = kind == AlertKind.news ? null : named;
  return StatusAlert(
    title: _capital(name),
    kind: kind,
    page: page,
    posted: posted,
    resolved: over,
    from: when?.from ?? from,
    until: when == null ? until : when.until,
    wholeDays: when?.wholeDays ?? wholeDays,
    touched: kind == AlertKind.news ? const Touched() : touched,
    text: text,
  );
}

/// Whether maintenance that was planned has been called off by [alert].
bool callsOff(StatusAlert alert) =>
    alert.kind == AlertKind.news &&
    _calledOff.hasMatch(alert.title) &&
    plannedSigns.hasMatch(alert.title);

String _capital(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// "Tue, 07/22/2025 - 10:29", the month first. The day of the week is the
/// check that it still is.
DateTime? _posted(String text) {
  final match = RegExp(
    r'\b(\w{3})\w*,\s+(\d{1,2})/(\d{1,2})/(\d{4})\s*-\s*(\d{1,2}):(\d{2})',
  ).firstMatch(text);
  if (match == null) return null;

  final [a, b, year, hour, minute] = [
    for (var i = 2; i <= 6; i++) int.parse(match[i]!),
  ];
  for (final (month, day) in [(a, b), (b, a)]) {
    final time = DateTime.utc(year, month, day, hour, minute);
    if (time.month == month &&
        time.day == day &&
        campusDays[time.weekday - 1].startsWith(match[1]!)) {
      return time;
    }
  }
  return null;
}

DateTime? _stamp(Document document, String name) {
  final text = document
      .querySelector('meta[property="$name"]')
      ?.attributes['content'];
  if (text == null) return null;

  // "+0200", which Dart wants as "+02:00".
  final time = DateTime.tryParse(
    text.replaceFirstMapped(
      RegExp(r'([+-]\d{2})(\d{2})$'),
      (match) => '${match[1]}:${match[2]}',
    ),
  );
  return time == null ? null : uctTime(time);
}

bool _noon(DateTime time) => time.hour == 12 && time.minute == 0;
DateTime _date(DateTime time) => DateTime.utc(time.year, time.month, time.day);

/// Only pages of UCT are opened as the page of an alert.
Uri? _own(Uri? link) =>
    link != null && link.scheme == 'https' && link.host.endsWith('uct.ac.za')
    ? link
    : null;

/// One paragraph, item or row on a line.
String _paragraphs(Element element, Uri base) => [
  for (final part in sections(element, base)) ...[
    if (part.heading.isNotEmpty) part.heading,
    for (final block in part.blocks) block.text,
  ],
].join('\n').trim();

/// The newest message says itself that it is over. "We will write when it has
/// been resolved" says the opposite.
bool _says(String newest) => newest
    .split(RegExp(r'(?<=[.!?])\s+|\n+'))
    .any((sentence) => _done.hasMatch(sentence) && !_notYet.hasMatch(sentence));

final _done = RegExp(
  r'\b(?:(?:has|have) (?:now )?(?:been )?(?:resolved|restored|fixed)|'
  r'(?:is|are) (?:now )?(?:resolved|restored)|functioning as normal)\b',
  caseSensitive: false,
);
final _notYet = RegExp(
  r'\b(?:when|once|until|till|after|as soon as|if|not|some|partly|partially)\b',
  caseSensitive: false,
);

/// The first paragraph with a time, or the one time in all of it.
StatusTime? _periodOf(String text, DateTime? posted) {
  final whole = periodIn(text, posted);
  if (whole != null && !whole.wholeDays) return whole;
  final found = {
    for (final line in text.split('\n'))
      if (periodIn(line, posted) case final found? when !found.wholeDays) found,
  };
  return found.length == 1 ? found.single : null;
}
