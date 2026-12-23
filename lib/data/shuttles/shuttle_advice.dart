import 'package:flutter/foundation.dart';
import 'package:html/dom.dart';

import '../../api/documents/public_documents.dart';
import '../../core/campus_clock.dart' show campusMonths;
import '../freshness.dart';
import '../live/live_html.dart' show safeLink;
import '../live/live_source.dart';
import '../live/official_pages.dart';
import 'shuttle_timetable.dart';

/// What UCT asks passengers to note. Asked once a day at most: the list also
/// says until when the timetables run, and changes with them.
const jammieAdvice = LiveSource<JammieAdvice>(
  id: 'shuttles.advice',
  page: OfficialPage.shuttleRoutes,
  parse: parseJammieAdvice,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.today,
);

/// One thing UCT asks Jammie passengers to note, in UCT's words.
typedef JammieNote = ({String? about, String text});

/// A timetable that UCT's page links to, with the dates in its heading.
typedef JammieSheet = ({
  String title,
  Set<String> numbers,
  ShuttleServicePeriod dates,
  Uri link,
});

/// A map that UCT's page links to: of one route, or of all of them.
typedef JammieMap = ({String title, Set<String> numbers, Uri link});

/// The "Please note" list on UCT's shuttle page: until when the timetables
/// run, where to board at night, who may ride, and how early to be there.
@immutable
class JammieAdvice {
  const JammieAdvice({
    required this.notes,
    this.early,
    this.sheets = const [],
    this.maps = const [],
  });

  final List<JammieNote> notes;

  /// How long before a departure UCT asks passengers to be at the stop, the
  /// safest end where it gives a range. Null when the page does not say.
  final Duration? early;

  /// The timetables on the page. They can be newer than the ones Ridge reads.
  final List<JammieSheet> sheets;

  /// The maps on the page, the one of all routes first.
  final List<JammieMap> maps;
}

/// Reads the list under "Please note". A page without one was not understood.
JammieAdvice parseJammieAdvice(LiveReply reply) {
  final page = reply.html();
  final notes = <JammieNote>[];
  for (final list in page.querySelectorAll('ul, ol')) {
    final before = list.previousElementSibling;
    if (before == null ||
        !_asks.hasMatch(_words(before.text)) ||
        list.children.every((item) => item.localName != 'li')) {
      continue;
    }
    for (final item in list.children) {
      notes.addAll(_read(item, null));
    }
  }
  if (!notes.any((note) => _shuttle.hasMatch(note.text))) {
    throw const FormatException('No notes for passengers on the shuttle page');
  }

  Duration? early;
  for (final note in notes) {
    final match = _minutes.firstMatch(note.text);
    if (match == null) continue;
    final minutes = int.parse(match[2] ?? match[1]!);
    if (minutes > 0 && minutes <= 60) early = Duration(minutes: minutes);
    break;
  }
  return JammieAdvice(
    notes: List.unmodifiable(notes),
    early: early,
    sheets: List.unmodifiable(_sheets(page, reply.address)),
    maps: List.unmodifiable(_maps(page, reply.address)),
  );
}

/// A heading such as "Route 1: Claremont (21 Dec 2026 – 10 Jan 2027)" and the
/// files after it that are called timetables. Usually there is one. A second
/// one gets its own name on the page behind the title.
Iterable<JammieSheet> _sheets(Document page, Uri address) sync* {
  RegExpMatch? heading;
  final seen = <Uri>{};
  for (final element in page.querySelectorAll('h2, h3, h4, h5, a')) {
    final words = _words(element.text);
    if (element.localName != 'a') {
      heading = _route.firstMatch(words);
      seen.clear();
      continue;
    }
    if (heading == null || !_timetable.hasMatch(words)) continue;

    final link = _uctLink(element, address);
    final dates = ShuttleServicePeriod.parse(heading[3]!);
    if (link == null ||
        dates == null ||
        // The foot of the page leads to other pages about timetables.
        !PublicDocuments.has(link) ||
        !seen.add(link)) {
      continue;
    }
    final title = '${heading[1]}: ${heading[2]}';
    yield (
      title: seen.length == 1 ? title : '$title, $words',
      numbers: jammieNumbers(heading[1]!),
      dates: dates,
      link: link,
    );
  }
}

/// The link called "All route maps", and under each route's heading the one
/// called "Route map". A map does not run out with the dates in the heading.
Iterable<JammieMap> _maps(Document page, Uri address) sync* {
  RegExpMatch? heading;
  final seen = <Uri>{};
  for (final element in page.querySelectorAll('h2, h3, h4, h5, a')) {
    final words = _words(element.text);
    if (element.localName != 'a') {
      heading = _route.firstMatch(words);
      continue;
    }
    if (!_map.hasMatch(words)) continue;

    final all = heading == null;
    if (all && !words.toLowerCase().startsWith('all ')) continue;
    final link = _uctLink(element, address);
    if (link == null || !seen.add(link)) continue;
    yield (
      title: all ? 'All routes' : '${heading[1]}: ${heading[2]}',
      numbers: all ? const {} : jammieNumbers(heading[1]!),
      link: link,
    );
  }
}

Uri? _uctLink(Element element, Uri address) {
  final link = safeLink(element.attributes['href'], address);
  final host = link?.host ?? '';
  return host == 'uct.ac.za' || host.endsWith('.uct.ac.za') ? link : null;
}

final _route = RegExp(r'^(Routes? [^:]*\d[^:]*):\s*(.+?)\s*\(([^()]+)\)$');
final _timetable = RegExp('timetable', caseSensitive: false);
final _map = RegExp(r'^(?:all )?routes? maps?$', caseSensitive: false);

final _asks = RegExp(r'^please note:?$', caseSensitive: false);
final _shuttle = RegExp('shuttle|jammie', caseSensitive: false);
final _minutes = RegExp(
  r'(\d{1,3})(?:\s*(?:[-–—]|to)\s*(\d{1,3}))?\s*min(?:ute)?s?\s+'
  '(?:before|prior to|ahead of)',
  caseSensitive: false,
);

/// An item, or the items under it with its own words as what they are about.
Iterable<JammieNote> _read(Element item, String? about) sync* {
  final nested = item.children.where(
    (child) => child.localName == 'ul' || child.localName == 'ol',
  );
  final own = _words(
    item.nodes
        .where((node) => !nested.contains(node))
        .map((node) => node.nodeType == Node.COMMENT_NODE ? '' : node.text)
        .join(),
  );
  if (nested.isEmpty) {
    if (own.isNotEmpty) yield (about: about, text: own);
    return;
  }
  for (final child in nested.expand((list) => list.children)) {
    yield* _read(child, own.isEmpty ? about : own);
  }
}

String _words(String? text) =>
    (text ?? '').replaceAll(RegExp(r'[\s\u00a0]+'), ' ').trim();

/// The timetable on UCT's page for [route] on [day], if there is one.
JammieSheet? jammieSheetFor(
  List<JammieSheet> sheets,
  ShuttleRoute route,
  DateTime day,
) {
  final numbers = jammieNumbers(route.number.replaceAll(' ', ''));
  return sheets
      .where(
        (sheet) =>
            sheet.dates.contains(day) && sheet.numbers.any(numbers.contains),
      )
      .firstOrNull;
}

/// The map on UCT's page of [route], if there is one.
JammieMap? jammieMapFor(List<JammieMap> maps, ShuttleRoute route) {
  final numbers = jammieNumbers(route.number.replaceAll(' ', ''));
  return maps.where((map) => map.numbers.any(numbers.contains)).firstOrNull;
}

/// Those of [notes] that name [day], or public holidays when it is one, such as
/// "No shuttles on 25 December". They belong next to the times of that day,
/// which come from somewhere else and may not know.
List<String> jammieNotesOn(
  List<JammieNote> notes,
  DateTime day, {
  required bool holiday,
}) {
  final month = campusMonths[day.month - 1];
  final date = RegExp(
    '\\b0?${day.day}(?:st|nd|rd|th)?(?: of)? ${month.substring(0, 3)}'
    '(?:${month.substring(3)})?\\b',
    caseSensitive: false,
  );
  return [
    for (final (:about, :text) in notes)
      if (date.hasMatch(text) && !_until.hasMatch(text) ||
          (ShuttleServicePeriod.parse(text)?.contains(day) ?? false) ||
          holiday && _holidays.hasMatch(text))
        about == null ? text : '$about: $text',
  ];
}

/// "The timetables below remain valid till 10 January" says nothing about that
/// day more than about the others.
final _until = RegExp(
  r'\btimetables?\b.*\bvalid\b.*\b(?:till|until|to)\b',
  caseSensitive: false,
);
final _holidays = RegExp(r'\bpublic holidays?\b', caseSensitive: false);

/// The route numbers in [text]: 13 and 14 for "13 / 14".
Set<String> jammieNumbers(String text) => {
  for (final number in RegExp(r'\d+[A-Z]?').allMatches(text.toUpperCase()))
    number[0]!,
};
