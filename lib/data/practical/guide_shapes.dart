import 'package:flutter/foundation.dart';

import '../live/live.dart';
import 'guide_article.dart';
import 'guide_contacts.dart';

/// What a piece of an official page is, so that Ridge can lay it out as that:
/// steps to follow, cases to choose from, ways to go on, places, prices.
///
/// Nothing is reworded. What fits no shape stays text or a plain list.
@immutable
sealed class GuideShape {
  const GuideShape();
}

/// A smaller heading inside a subject.
final class HeadingShape extends GuideShape {
  const HeadingShape(this.text);

  final String text;
}

final class TextShape extends GuideShape {
  const TextShape(this.spans, {this.introduces = false, this.aside = false});

  final List<LiveSpan> spans;

  /// "The following discs are available:" belongs to what comes next.
  final bool introduces;

  /// A footnote: "* At the beginning of the year ...".
  final bool aside;
}

/// What the page sets apart, or marks with "Note:" or "Important:".
final class NoticeShape extends GuideShape {
  const NoticeShape(this.spans, {this.title = ''});

  final String title;
  final List<LiveSpan> spans;
}

final class StepsShape extends GuideShape {
  const StepsShape(this.list);

  final LiveList list;
}

final class CasesShape extends GuideShape {
  const CasesShape(this.cases);

  final List<GuideCase> cases;
}

/// "Lost cards: You pay for a new one."
@immutable
class GuideCase {
  const GuideCase(
    this.name,
    this.spans, {
    this.ways = const [],
    this.more = const [],
  });

  final String name;
  final List<LiveSpan> spans;

  /// Lines that are nothing but a link.
  final List<GuideWay> ways;

  /// The list that belongs to it.
  final List<GuideShape> more;

  String get text => spans.map((span) => span.text).join();

  /// The one amount it names, or null. [free] says that it costs nothing.
  String? get cost =>
      text.contains(RegExp(r'\bR ?\d')) ? onlyAmount(text) : null;
  bool get free => cost == null && _free.hasMatch(text);

  static final _free = RegExp(
    r'(?<!not )\bfree of charge\b',
    caseSensitive: false,
  );
}

/// Links, numbers and addresses to go on with.
final class WaysShape extends GuideShape {
  const WaysShape(this.ways);

  final List<GuideWay> ways;
}

@immutable
class GuideWay {
  const GuideWay(this.label, this.link, {this.note = '', this.spans});

  final String label;

  /// Null when it names several or none: show [spans] then.
  final Uri? link;

  /// The rest of what the page says with it.
  final String note;
  final List<LiveSpan>? spans;
}

/// "10 on Upper Campus".
final class CountsShape extends GuideShape {
  const CountsShape(this.counts);

  final List<({String count, String what})> counts;
}

/// Rooms by building: "Law Building - 2nd Floor Lab".
final class PlacesShape extends GuideShape {
  const PlacesShape(this.places, {required this.count});

  final List<({String name, List<String> rooms})> places;

  /// How many the page lists.
  final int count;
}

/// A handful of names, short enough to read in one go.
final class NamesShape extends GuideShape {
  const NamesShape(this.names);

  final List<String> names;
}

/// "Password: UCT network password".
final class PairsShape extends GuideShape {
  const PairsShape(this.pairs);

  final List<({String label, List<LiveSpan> value})> pairs;
}

final class PointsShape extends GuideShape {
  const PointsShape(this.items, {this.numbered = false});

  final List<LiveItem> items;
  final bool numbered;
}

final class TableShape extends GuideShape {
  const TableShape(this.rows);

  final List<List<String>> rows;
}

final class PricesShape extends GuideShape {
  const PricesShape(this.boards);

  final List<GuidePrices> boards;
}

/// What each size costs, for one kind of thing.
@immutable
class GuidePrices {
  const GuidePrices(this.name, this.columns, this.rows);

  /// "Black & White". Empty when the prices are all of one kind.
  final String name;

  /// "single sided" and "double sided". Empty with one price a row.
  final List<String> columns;
  final List<({String name, List<String> prices})> rows;
}

/// Reads [blocks] in order.
List<GuideShape> shapesOf(Iterable<LiveBlock> blocks) {
  final all = blocks.toList();
  final legend = _legendOf(all);
  final shapes = _Shapes();
  for (final block in all) {
    switch (block) {
      case LiveText(:final spans, :final notice):
        if (!legend.containsKey(_legendLine.firstMatch(block.text)?[1])) {
          shapes.text(spans, notice: notice);
        }
      case final LiveList list:
        shapes.list(list);
      case LiveTable(:final rows):
        shapes.all.add(_pricesIn(rows, legend) ?? TableShape(rows));
    }
  }
  return shapes.all;
}

/// Puts neighbours of the same kind together.
class _Shapes {
  final all = <GuideShape>[];

  void cases(List<GuideCase> found) {
    if (all.lastOrNull case CasesShape(:final cases)) {
      all.last = CasesShape([...cases, ...found]);
    } else {
      all.add(CasesShape(found));
    }
  }

  void ways(List<GuideWay> found) {
    if (all.lastOrNull case WaysShape(:final ways)) {
      all.last = WaysShape([...ways, ...found]);
    } else {
      all.add(WaysShape(found));
    }
  }

  void notice(NoticeShape notice) {
    if (all.lastOrNull case NoticeShape(:final spans, :final title)
        when notice.title.isEmpty) {
      all.last = NoticeShape([
        ...spans,
        const LiveSpan('\n'),
        ...notice.spans,
      ], title: title);
    } else {
      all.add(notice);
    }
  }

  void list(LiveList list) {
    final shape = shapeOfList(list);
    // "Booklets: in the following centres:" and then the centres.
    if (all.lastOrNull case CasesShape(:final cases)
        when cases.last.more.isEmpty && _introduces.hasMatch(cases.last.text)) {
      final GuideCase(:name, :spans, :ways) = cases.last;
      all.last = CasesShape([
        ...cases.take(cases.length - 1),
        GuideCase(name, spans, ways: ways, more: [shape]),
      ]);
      return;
    }
    if (all.lastOrNull case NoticeShape(:final spans, :final title)
        when _introduces.hasMatch(_textOf(spans))) {
      all.last = NoticeShape([...spans, ...pointSpans(list)], title: title);
      return;
    }
    switch (shape) {
      case CasesShape():
        cases(shape.cases);
      case WaysShape():
        ways(shape.ways);
      default:
        all.add(shape);
    }
  }

  void text(List<LiveSpan> spans, {required bool notice}) {
    final (mark, rest) = _marked(spans);
    if (mark != null) return this.notice(NoticeShape(rest, title: mark));

    final way = _onlyWay(spans);
    // A warning that names a link stays a warning.
    if (way != null && (!notice || spans.every((span) => span.link != null))) {
      return ways([way]);
    }
    if (notice) return this.notice(NoticeShape(spans));
    if (_caseIn(spans) case final found?) return cases([found]);

    final text = _textOf(spans);
    all.add(
      TextShape(
        spans,
        introduces: _introduces.hasMatch(text),
        aside: text.startsWith('*'),
      ),
    );
    // "Email A or B": each of them without aiming at a word in a sentence.
    final people = [
      for (final span in spans)
        if (span.link case final link? when link.scheme == 'mailto')
          GuideWay(tidy(span.text), link, note: link.path),
    ];
    if (people.length > 1) ways(people);
  }
}

/// The items of a list as lines of the sentence before it.
List<LiveSpan> pointSpans(LiveList list) => [
  for (final item in list.items) ...[
    const LiveSpan('\n• '),
    ...item.spans,
    if (item.nested case final nested?) ...pointSpans(nested),
  ],
];

final _introduces = RegExp(r':\s*$');

/// "NOTE:", "Please note:", "IMPORTANT:", "Very Important:".
final _mark = RegExp(
  r'^\s*((?:please\s+)?note|(?:very\s+)?important)\s*:?\s*$',
  caseSensitive: false,
);

/// The mark and the text after it. A null mark when there is none.
(String?, List<LiveSpan>) _marked(List<LiveSpan> spans) {
  final first = spans.firstOrNull;
  final match = first == null || !first.strong || spans.length < 2
      ? null
      : _mark.firstMatch(first.text);
  if (match == null) return (null, spans);
  // Without raising the voice.
  final mark = tidy(match[1]!).toLowerCase();
  return (
    mark[0].toUpperCase() + mark.substring(1),
    _withoutColon(spans.skip(1)),
  );
}

List<LiveSpan> _withoutColon(Iterable<LiveSpan> spans) => [
  for (final (index, span) in spans.indexed)
    if (index > 0)
      span
    else if (span.text.replaceFirst(RegExp(r'^\s*:?\s*'), '') case final text
        when text.isNotEmpty)
      LiveSpan(text, link: span.link, strong: span.strong),
];

/// "**Lost cards:** You pay for a new one."
GuideCase? _caseIn(List<LiveSpan> spans, {LiveList? nested}) {
  final first = spans.firstOrNull;
  if (first == null || !first.strong || first.link != null) return null;
  if (spans.length < 2 && nested == null) return null;

  final next = spans.length < 2 ? '' : spans[1].text;
  if (!_introduces.hasMatch(first.text) && !next.trimLeft().startsWith(':')) {
    return null;
  }
  final name = tidy(first.text).replaceFirst(RegExp(r'\s*:$'), '');
  if (name.isEmpty || name.length > 60) return null;

  final text = <LiveSpan>[];
  final ways = <GuideWay>[];
  for (final line in _cut(_withoutColon(spans.skip(1)), RegExp('\n'))) {
    if (line.every((span) => span.link != null || span.text.trim().isEmpty)) {
      if (_onlyWay(line) case final way?) {
        ways.add(way);
        continue;
      }
    }
    if (text.isNotEmpty) text.add(const LiveSpan('\n'));
    text.addAll(line);
  }
  return GuideCase(
    name,
    text,
    ways: ways,
    more: [if (nested != null) shapeOfList(nested, inside: true)],
  );
}

/// What a list is. Only a list that stands on its own is steps to follow, not
/// one [inside] another.
GuideShape shapeOfList(LiveList list, {bool inside = false}) {
  final items = list.items;
  if (list.numbered && items.length > 1) {
    return inside ? PointsShape(items, numbered: true) : StepsShape(list);
  }

  final cases = [
    for (final item in items) ?_caseIn(item.spans, nested: item.nested),
  ];
  if (items.isNotEmpty && cases.length == items.length) {
    return CasesShape(cases);
  }
  final flat = items.every((item) => item.nested == null);
  if (flat) {
    if (_countsIn(items) case final counts?) return CountsShape(counts);
    if (_placesIn(items) case final places?) {
      return PlacesShape(places, count: items.length);
    }
    if (_pairsIn(items) case final pairs?) return PairsShape(pairs);
  }
  if (_waysIn(items) case final ways?) return WaysShape(ways);

  final names =
      flat &&
      items.length != 2 &&
      items.every(
        (item) =>
            item.text.length <= 50 &&
            item.spans.every((span) => span.link == null),
      );
  return names
      ? NamesShape([
          for (final item in items) item.text.replaceFirst(RegExp(r'\.$'), ''),
        ])
      : PointsShape(items);
}

final _count = RegExp(r'^(\d{1,4}) (?:on|at|in) (?:the )?(.+)$');

List<({String count, String what})>? _countsIn(List<LiveItem> items) {
  final counts = [
    for (final item in items)
      if (_count.firstMatch(item.text) case final match?)
        (count: match[1]!, what: match[2]!),
  ];
  return counts.length > 1 && counts.length == items.length ? counts : null;
}

final _room = RegExp(r'^(.{3,60}?)\s+[-–]\s*(.+)$');

List<({String name, List<String> rooms})>? _placesIn(List<LiveItem> items) {
  if (items.length < 2 ||
      items.any(
        (item) =>
            item.text.length > 90 ||
            item.spans.any((span) => span.link != null),
      )) {
    return null;
  }
  final found = <String, ({String name, List<String> rooms})>{};
  var withRoom = 0;
  for (final item in items) {
    final match = _room.firstMatch(item.text);
    final name = match?[1] ?? item.text;
    final place = found[name.toLowerCase()] ??= (name: name, rooms: []);
    if (match != null) {
      withRoom++;
      place.rooms.add(match[2]!);
    }
  }
  return withRoom * 3 < items.length * 2 ? null : found.values.toList();
}

final _pair = RegExp(r'^([^:.]{2,30}):\s+(?=\S)');
final _pairLabel = RegExp(r'^([^:.]{2,30}):\s*$');

List<({String label, List<LiveSpan> value})>? _pairsIn(List<LiveItem> items) {
  if (items.length < 2) return null;
  final pairs = <({String label, List<LiveSpan> value})>[];
  for (final item in items) {
    final first = item.spans.firstOrNull;
    if (first == null || first.link != null) return null;
    final match =
        _pair.firstMatch(first.text) ??
        // The label ends where a bold value starts.
        (item.spans.length > 1 ? _pairLabel.firstMatch(first.text) : null);
    if (match == null) return null;
    pairs.add((
      label: match[1]!,
      value: [
        if (match.end < first.text.length)
          LiveSpan(first.text.substring(match.end), strong: first.strong),
        ...item.spans.skip(1),
      ],
    ));
  }
  // Numbers and addresses are for tapping, not for reading.
  final reach = pairs.where((pair) => _onlyWay(pair.value) != null).length;
  return reach * 2 >= pairs.length ? null : pairs;
}

/// Lists of links, or of whom to call and where to write. Null when most of
/// the items are something else.
List<GuideWay>? _waysIn(List<LiveItem> items) {
  final ways = <GuideWay>[];
  void read(List<LiveSpan> spans) {
    for (final line in _cut(spans, _sentenceBreak)) {
      ways.add(
        _onlyWay(line, longest: 110) ??
            GuideWay(_textOf(line), null, spans: line),
      );
    }
  }

  for (final item in items) {
    final nested = item.nested;
    if (nested == null) {
      read(item.spans);
      continue;
    }
    final inside = _waysIn(nested.items);
    if (inside == null || inside.any((way) => way.link == null)) return null;
    // "Log calls:" says nothing that the number below it does not.
    final name = _textOf(item.spans);
    if (!_introduces.hasMatch(name) || name.length > 20) read(item.spans);
    ways.addAll(inside);
  }
  final found = ways.where((way) => way.link != null).length;
  return found > 0 && found * 2 >= ways.length ? ways : null;
}

/// "by Friday", "before 26 March", "16:00".
final _date = RegExp(
  r'\b(mon|tues|wednes|thurs|fri|satur|sun)days?\b|'
  r'\b\d{1,2} (january|february|march|april|may|june|july|august|'
  r'september|october|november|december)\b|\d[:h]\d\d|'
  r'\b(before|by|until) (the )?\d',
  caseSensitive: false,
);

/// The way on in [spans] when they name exactly one, and little else.
GuideWay? _onlyWay(List<LiveSpan> spans, {int longest = 64}) {
  final linked = withContactLinks(spans);
  if ({for (final span in linked) ?span.link}.length != 1) return null;

  final first = linked.indexWhere((span) => span.link != null);
  final last = linked.lastIndexWhere((span) => span.link != null);
  final link = linked[first].link!;
  final whole = _textOf(linked);
  final label = _textOf(linked.sublist(first, last + 1));
  final after = _textOf(linked.skip(last + 1));
  if (label.isEmpty) return null;
  if (_textOf(linked.take(first)).isEmpty) {
    return after.length > 140
        ? null
        : GuideWay(_title(label), link, note: _besideLink(after));
  }
  // One sentence that says what the link is for. With more to say, such as
  // until when, it is a sentence with a link in it.
  final only =
      whole.length <= longest &&
      after.length <= 40 &&
      sentencesOf(whole).length == 1 &&
      !_date.hasMatch(whole);
  return only ? GuideWay(_title(whole), link) : null;
}

/// Starts with a capital and has no ">>" or full stop at its end.
String _title(String text) {
  final words = text
      .replaceFirst(RegExp(r'\s*(?:>+|»)\s*$'), '')
      .replaceFirst(RegExp(r'(?<!\.\w)\.$'), '')
      .trim();
  // Addresses stay as they are.
  return words.isEmpty || words.startsWith(RegExp(r'\S*[@/]'))
      ? words
      : words[0].toUpperCase() + words.substring(1);
}

/// What stands beside a link, without brackets around all of it.
String _besideLink(String text) {
  final words = text.replaceFirst(RegExp(r'^[\s.,;:]+'), '').trim();
  return RegExp(r'^\(([^()]*)\)\.?$').firstMatch(words)?[1] ??
      (RegExp(r'^\W*$').hasMatch(words) ? '' : words);
}

String _textOf(Iterable<LiveSpan> spans) =>
    tidy(spans.map((span) => span.text).join());

/// Where a line or a sentence ends.
final _sentenceBreak = RegExp('\\n|${sentenceEnd.pattern}');

List<List<LiveSpan>> _cut(List<LiveSpan> spans, RegExp at) {
  final whole = spans.map((span) => span.text).join();
  final parts = <List<LiveSpan>>[];
  var from = 0;
  for (final cut in [...at.allMatches(whole), null]) {
    final part = _between(spans, from, cut?.start ?? whole.length);
    if (_textOf(part).isNotEmpty) parts.add(part);
    from = cut?.end ?? from;
  }
  return parts;
}

/// The characters of [spans] from [start] to [end].
List<LiveSpan> _between(List<LiveSpan> spans, int start, int end) {
  final result = <LiveSpan>[];
  var at = 0;
  for (final span in spans) {
    final length = span.text.length;
    final from = (start - at).clamp(0, length);
    final to = (end - at).clamp(0, length);
    if (to > from) {
      result.add(
        LiveSpan(
          span.text.substring(from, to),
          link: span.link,
          strong: span.strong,
        ),
      );
    }
    at += length;
  }
  return result;
}

/// The sentences of [spans], each with its links.
List<List<LiveSpan>> sentenceSpans(List<LiveSpan> spans) =>
    _cut(spans, _sentenceBreak);

/// [spans] in two: whole sentences of up to about [length] characters, at
/// least one, and what follows. The second is empty when little would.
(List<LiveSpan>, List<LiveSpan>) beginningOf(
  List<LiveSpan> spans, {
  int length = 150,
  bool Function(String sentence)? always,
}) {
  final whole = spans.map((span) => span.text).join();
  if (whole.length <= length * 1.3) return (spans, const []);

  final cuts = _sentenceBreak.allMatches(whole).toList();
  Match? last;
  var from = 0;
  for (final cut in cuts) {
    final needed = always?.call(whole.substring(from, cut.start)) ?? false;
    if (last == null || cut.start <= length || needed) last = cut;
    from = cut.end;
  }
  if (last == null || (always?.call(whole.substring(from)) ?? false)) {
    return (spans, const []);
  }
  return (
    _between(spans, 0, last.start),
    _between(spans, last.end, whole.length),
  );
}

final _binding = RegExp(
  r"\b(must|not|only|never|needs? to|before|until|deadline|cannot)\b|n[’']t\b|"
  r'\bR ?\d',
  caseSensitive: false,
);

/// Whether somebody who misses [sentence] may pay for it. Such a sentence is
/// never folded away.
bool isBinding(String sentence) => _binding.hasMatch(sentence);

// Prices --------------------------------------------------------------------

final _legendLine = RegExp(r'^\*?\s*(\S{1,6})\s*:\s*([a-z][a-z -]{2,30})$');

/// "* s/s: single sided", when a table uses the short form.
Map<String, String> _legendOf(List<LiveBlock> blocks) {
  final words = {
    for (final block in blocks)
      if (block is LiveTable)
        for (final row in block.rows)
          for (final cell in row) ...cell.split(' '),
  };
  return {
    for (final block in blocks)
      if (block is LiveText)
        if (_legendLine.firstMatch(tidy(block.text)) case final match?
            when words.contains(match[1]))
          match[1]!: match[2]!,
  };
}

final _price = RegExp(r'^R ?\d');

/// A price list: one price a row. Rows that differ only in a short form the
/// page explains, such as "s/s" and "d/s", share a row.
PricesShape? _pricesIn(List<List<String>> rows, Map<String, String> legend) {
  if (rows.length < 2 ||
      rows.any((row) => row.length != 2 || !_price.hasMatch(row[1]))) {
    return null;
  }
  final columns = legend.values.toList();
  final boards = <String, Map<String, List<String>>>{};
  final single = <({String name, List<String> prices})>[];
  for (final row in rows) {
    final words = row[0].split(' ');
    final at = words.indexWhere(legend.containsKey);
    if (at < 1 || at == words.length - 1) {
      single.add((name: row[0], prices: [row[1]]));
      continue;
    }
    final kind = words.skip(at + 1).join(' ');
    final prices = (boards[kind] ??= {})[words.take(at).join(' ')] ??=
        List.filled(columns.length, '');
    prices[columns.indexOf(legend[words[at]]!)] = row[1];
  }
  return PricesShape([
    for (final MapEntry(:key, :value) in boards.entries)
      GuidePrices(_title(key), columns, [
        for (final row in value.entries) (name: row.key, prices: row.value),
      ]),
    if (single.isNotEmpty) GuidePrices('', const [], single),
  ]);
}
